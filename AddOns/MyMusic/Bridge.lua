local _, ns = ...

local IDLE_SLOT_OFFSET = 1024
-- Older helpers accept this idle slot, newer helpers can suspend media reads
-- while continuing to enforce an encounter cap.
local BOSS_ONLY_SLOT = 1536
local NORMAL_DELAY = 16
local RETRY_DELAY = 0.015
local REQUEST_DELAY = 0.23
local COLD_READ_DELAY = 0.75
local PAUSE_DELAY = 0.22
local SKIP_DELAY = 0.30
local VOLUME_DELAY = 0.25
local REPEAT_REQUEST_DELAY = 0.15
local TIMEOUT = 36
local COMMAND_TIMEOUT = 4
local OFFLINE_DELAYS = { 3, 6, 12, 24, 30 }
-- Try promptly at login, then rejoin the outage cadence if startup stays offline.
local STARTUP_RETRY_DELAYS = { 0.35, 2, 5.5, 12 }
-- A packet can sit at the end of its track: whole-second timing gets there up
-- to a second early, and Spotify can report the finished track for a moment.
-- Look again soon, a bounded number of times, then return to the normal pace.
local TRACK_END_DELAYS = { 0.9, 2, 4 }
-- Spotify can reset its timeline a moment before it replaces the title and
-- artist, so the first packet of a track that started by itself can still carry
-- the previous title. Look once more soon after, then return to the normal pace.
-- A skip from the card needs no second look: the helper waits for the new title.
local TRACK_START_DELAY = 2
local TRACK_START_WINDOW = 3
-- Whole-second timing can also run up to a second late. Reading this long after
-- the reported end finds the next track on the first look more often, which saves
-- a texture slot. The older format reports fractions and keeps the short margin.
local WHOLE_SECOND_END_MARGIN = 0.3
local MANUAL_RETRY_SLOTS = 32
-- Helpers before 0.1.16 read a colored strip this addon no longer paints.
-- Setup's marker level 1 means a helper that reads the corner mark; level 3
-- means setup keeps its data in AddOns\TavernStereoData, which this addon reads.
local REQUIRED_HELPER_LEVEL = 3
local MAX_SESSION_ID = 16383
local RECENT_SESSIONS = 32
local LEGACY_CELL_COUNT = 12
local CELL_COUNT = 25
local MARK_WIDTH, MARK_HEIGHT = 10, 8
local REFERENCE_COUNT = 4
local PIXEL_COUNT = REFERENCE_COUNT + CELL_COUNT * 3
local VOLUME_ACTION = 4
local SEEK_ACTION = 5
local ABSOLUTE_SEEK_ACTION = 6
local preciseTimingAvailable
local markerLevels = { 8 / 255, 22 / 255, 36 / 255, 50 / 255 }
local commandDelays = { SKIP_DELAY, PAUSE_DELAY, SKIP_DELAY, VOLUME_DELAY, SKIP_DELAY }

local pixels, frame, painted, pending = {}, {}, {}, {}
local session, slot, nextCommandId = 0, 1, 0
local lastPacket, lastSignalAt
local awaitingFirstPacket = true
local exhausted, requesting, infoBarWatching = false, false, false
local bridgeActive
local strip, inbox, timer, beginRequest, events
local allowInputRetry = false
local hiddenBindings = {}
local bindingDeadline
local setBridgeActive
local bossRefreshAt
local misses, connectionState = 0, "checking"
local trackEndChecks = 0

local function inRetryReserve()
    return not lastPacket and misses >= 2 and slot > ns.TextureSlotCount - MANUAL_RETRY_SLOTS
end

local function putNumber(index, value, digits)
    for cell = index + digits - 1, index, -1 do
        frame[cell] = value % 64
        value = math.floor(value / 64)
    end
end

local function paintDigit(index, digit)
    if painted[index] == digit then return end
    painted[index] = digit
    local shade = markerLevels[digit + 1]
    pixels[index]:SetColorTexture(shade, shade, shade, 1)
end

local alignedFor = {}

local function alignStrip()
    local width, height = GetPhysicalScreenSize()
    if not width or not height or width <= 0 or height <= 0 then return end
    local uiWidth, uiHeight = UIParent:GetWidth(), UIParent:GetHeight()
    alignedFor[1], alignedFor[2], alignedFor[3], alignedFor[4] = width, height, uiWidth, uiHeight
    local x = uiWidth / width
    local y = uiHeight / height
    for index = 1, PIXEL_COUNT do
        local pixel = pixels[index]
        local column = (index - 1) % MARK_WIDTH
        local row = math.floor((index - 1) / MARK_WIDTH)
        pixel:ClearAllPoints()
        pixel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", column * x, (MARK_HEIGHT - 1 - row) * y)
        pixel:SetSize(x, y)
    end
end

-- UI packs can rescale UIParent without UI_SCALE_CHANGED: ElvUI sets its own
-- scale (0.53 at 1440p, under WoW's 0.64 floor) right after WoW's handler runs.
-- A mark sized for the old scale draws at 0.83x and the helper cannot read it,
-- so every paint re-fits the mark when the UI or screen size has moved.
local function keepStripAligned()
    local width, height = GetPhysicalScreenSize()
    if width ~= alignedFor[1] or height ~= alignedFor[2]
        or UIParent:GetWidth() ~= alignedFor[3] or UIParent:GetHeight() ~= alignedFor[4] then
        alignStrip()
    end
end

local function paint()
    keepStripAligned()
    local command = pending[1]
    frame[1], frame[2] = 52, 7
    putNumber(3, session, 4)
    local advertisedSlot = math.min(IDLE_SLOT_OFFSET + slot, BOSS_ONLY_SLOT - 1)
    if not bridgeActive or exhausted or (not requesting and inRetryReserve()) then
        advertisedSlot = BOSS_ONLY_SLOT
    elseif requesting then
        advertisedSlot = slot
    end
    putNumber(7, advertisedSlot, 2)
    putNumber(9, command and command.id or 0, 2)
    frame[11] = command and (command.seekSeconds and ABSOLUTE_SEEK_ACTION or command.action) or 0

    local sum = 0
    for index = 1, LEGACY_CELL_COUNT - 1 do sum = sum + index * frame[index] end
    frame[LEGACY_CELL_COUNT] = sum % 64

    -- These independent checksums protect the optional protocol extensions.
    local argument = command and command.argument or 0
    frame[13], frame[14] = 42 + math.floor(argument / 64), argument % 64
    frame[15] = (37 + frame[12] + 13 * frame[13] + 17 * frame[14]) % 64
    frame[16] = 53
    local cap, generation = 101, 0
    if ns.BossDirective then cap, generation = ns.BossDirective() end
    frame[17], frame[18], frame[19] = generation, 39 + math.floor(cap / 64), cap % 64
    frame[20] = (19 + frame[12] + frame[15] + frame[16] + 3 * frame[17] + 7 * frame[18] + 11 * frame[19]) % 64
    frame[21] = preciseTimingAvailable and 27 or 0
    putNumber(22, command and command.seekSeconds or 0, 3)
    frame[25] = (31 + frame[20] + 3 * frame[21] + 5 * frame[22] + 7 * frame[23] + 11 * frame[24]) % 64
    for index = 1, CELL_COUNT do
        local value = frame[index]
        local first = REFERENCE_COUNT + (index - 1) * 3 + 1
        paintDigit(first, math.floor(value / 16))
        paintDigit(first + 1, math.floor(value / 4) % 4)
        paintDigit(first + 2, value % 4)
    end
end

local function cancelTimer()
    if timer then timer:Cancel(); timer = nil end
end

local function schedule(delay, callback)
    cancelTimer()
    if not bridgeActive or exhausted then return end
    timer = C_Timer.NewTimer(delay, function()
        timer = nil
        callback()
    end)
end

local function armInputRetry()
    if bridgeActive and not exhausted and allowInputRetry and connectionState == "helper" then
        events:RegisterEvent("GLOBAL_MOUSE_DOWN")
    end
end

local function setDisconnected(state, message)
    if connectionState == state and not lastPacket then return end
    connectionState = state
    lastPacket, lastSignalAt = nil, nil
    wipe(pending)
    local shown = state
    -- A helper that has not answered once this session may be too old to read
    -- this addon. A helper that answered is compatible, whatever setup says.
    if state == "helper" and awaitingFirstPacket and inbox and inbox:HelperLevel() < REQUIRED_HELPER_LEVEL then
        shown, message = "update", "Run Tavern Stereo Setup"
    end
    ns.card:SetSnapshot({ ready = false }, message, shown)
    armInputRetry()
end

local function expireConnection(now)
    if not lastSignalAt or now - lastSignalAt <= TIMEOUT then return end
    if misses > 0 then
        setDisconnected("helper", "Waiting for the Spotify helper")
    else
        setDisconnected("checking", "Waiting for the Spotify helper")
    end
end

local function expireCommands(now)
    if pending[1] and now >= pending[1].deadline then
        -- Queued actions may depend on the failed one (e.g. two mute presses).
        wipe(pending)
        wipe(hiddenBindings)
    end
end

local function finishSlots()
    exhausted = true
    lastPacket, lastSignalAt = nil, nil
    wipe(pending)
    wipe(hiddenBindings)
    bindingDeadline = nil
    events:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    ns.RefreshBossStrip()
    ns.card:SetSnapshot({ ready = false }, "Reload WoW to reconnect Tavern Stereo", "exhausted")
end

local function finishIfNoReconnectPaths()
    -- Recovery needs one fresh path for the reply and one for the next update.
    if slot < ns.TextureSlotCount then return false end
    finishSlots()
    return true
end

local function consumeSlot()
    requesting = false
    slot = slot + 1
    if slot > ns.TextureSlotCount then finishSlots() end
end

local function applyPacket(packet, now)
    local command = pending[1]
    local confirmPause = command and command.action == 2 and packet.ack == command.id
        and lastPacket and packet.ready and lastPacket.playing == packet.playing
    if not packet.ready then
        wipe(pending)
    elseif command and packet.ack == command.id then
        table.remove(pending, 1)
    end
    lastPacket, lastSignalAt = packet, now
    awaitingFirstPacket = false
    if misses > 0 then events:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
    misses, allowInputRetry = 0, true
    local message, state
    if packet.state == 0 then
        message, state = "Start a track in Spotify Desktop", "stopped"
    elseif packet.state == 2 then
        message, state = "Spotify media controls unavailable", "unavailable"
    end
    connectionState = state or "connected"
    ns.card:SetSnapshot(packet, message, state)
    return confirmPause
end

local function finishBindingWake()
    bindingDeadline = nil
    wipe(hiddenBindings)
    wipe(pending)
    setBridgeActive(infoBarWatching or ns.card:IsVisible(), 0.15)
end

local function completeRequest(packet)
    if not requesting then return end
    consumeSlot()
    if exhausted or not bridgeActive then return end

    local now = GetTime()
    local verifyPause, trackStarted
    if packet then
        local previous, command = lastPacket, pending[1]
        verifyPause = applyPacket(packet, now)
        if not (packet.playing and packet.length > 0 and packet.position >= packet.length) then
            trackEndChecks = 0
        end
        trackStarted = previous and previous.ready and packet.ready and packet.position < TRACK_START_WINDOW
            and packet.position < previous.position and not (command and packet.ack == command.id)
    else
        misses = math.min(misses + 1, #OFFLINE_DELAYS)
        expireConnection(now)
        if not lastPacket and misses >= 2 then
            if finishIfNoReconnectPaths() then return end
            setDisconnected("helper", "Waiting for the Spotify helper")
        elseif not lastPacket then
            setDisconnected("checking", "Waiting for the Spotify helper")
        end
    end
    expireCommands(now)
    if bindingDeadline then
        if now >= bindingDeadline or (packet and not packet.ready) or (not packet and inRetryReserve()) then
            wipe(hiddenBindings)
        elseif packet and not pending[1] and hiddenBindings[1] then
            -- Wait for the previous command's state before processing another mute.
            ns.card:PlaybackAction(table.remove(hiddenBindings, 1))
            if requesting then return end
        end
        if now >= bindingDeadline or (not hiddenBindings[1] and not pending[1]) then
            finishBindingWake()
            if not bridgeActive then return end
        end
    end
    -- WoW caches the first read of each filename. Keep fresh paths for Retry
    -- now even if the helper stays offline for the rest of the session.
    if inRetryReserve() then
        ns.RefreshBossStrip()
        return
    end
    paint()

    local delay = NORMAL_DELAY
    if pending[1] then
        -- The first retry stays fast for track changes. Give a slow helper
        -- time to answer before spending more single-use texture slots.
        local attempts = pending[1].attempts or 0
        delay = attempts <= 1 and RETRY_DELAY or math.min(0.8, (attempts - 1) * 0.2)
        delay = math.min(delay, pending[1].deadline - now)
    elseif bindingDeadline then
        delay = math.min(0.65, bindingDeadline - now)
    elseif verifyPause then
        delay = 0.32
    elseif packet and packet.playing and packet.length > 0 then
        local remaining = packet.length - packet.position
        if remaining > 0 then
            delay = math.max(0.45, math.min(NORMAL_DELAY,
                remaining + (packet.preciseTiming and WHOLE_SECOND_END_MARGIN or 0.12)))
            if trackStarted then delay = math.min(delay, TRACK_START_DELAY) end
        elseif trackEndChecks < #TRACK_END_DELAYS then
            trackEndChecks = trackEndChecks + 1
            delay = TRACK_END_DELAYS[trackEndChecks]
        end
    elseif not packet then
        delay = (awaitingFirstPacket and STARTUP_RETRY_DELAYS[misses]) or OFFLINE_DELAYS[misses]
    end
    if bossRefreshAt then delay = math.min(delay, math.max(RETRY_DELAY, bossRefreshAt - now)) end
    schedule(delay, beginRequest)
end

beginRequest = function(explicitRetry)
    if exhausted or not bridgeActive or requesting then return end
    local now = GetTime()
    if bossRefreshAt and now >= bossRefreshAt then bossRefreshAt = nil end
    if bindingDeadline and now >= bindingDeadline then
        finishBindingWake()
        if not bridgeActive then return end
        explicitRetry = false
    end
    expireConnection(now)
    expireCommands(now)
    if not inbox:Available() then
        setDisconnected("setup", "Run Tavern Stereo Setup")
        if bindingDeadline then finishBindingWake() end
        schedule(NORMAL_DELAY, beginRequest)
        return
    end
    if inRetryReserve() then
        if finishIfNoReconnectPaths() then return end
        if not explicitRetry then
            setDisconnected("helper", "Waiting for the Spotify helper")
            ns.RefreshBossStrip()
            return
        end
    end

    requesting = true
    if inRetryReserve() then ns.RefreshBossStrip() else paint() end
    local command = pending[1]
    -- A sleeping helper samples every 250 ms. It must confirm the corner
    -- and read Spotify before WoW first opens this single-use path.
    local coldRead = not lastPacket and (awaitingFirstPacket or misses >= 2)
    local delay = coldRead and COLD_READ_DELAY or REQUEST_DELAY
    if command then
        delay = command.attempts and REPEAT_REQUEST_DELAY or commandDelays[command.action]
        command.attempts = (command.attempts or 0) + 1
    end
    local commandId = command and command.id or 0
    schedule(delay, function()
        inbox:Read(slot, session, completeRequest, commandId)
    end)
end

function ns.RetryConnection()
    if exhausted or not bridgeActive then return end
    if connectionState ~= "helper" then
        return connectionState == "checking" and requesting and misses >= 2
    end
    setDisconnected("checking", "Waiting for the Spotify helper")
    if not requesting then
        cancelTimer()
        beginRequest(true)
    end
    return requesting
end

local function cancelRequest()
    cancelTimer()
    if requesting then
        inbox:Cancel()
        consumeSlot()
        if not exhausted and inRetryReserve() and not finishIfNoReconnectPaths() then
            setDisconnected("helper", "Waiting for the Spotify helper")
        end
    end
end

function ns.Request(action, argument, seekSeconds)
    local now = GetTime()
    expireConnection(now)
    expireCommands(now)
    if not bridgeActive or not commandDelays[action] or not lastPacket or not lastPacket.ready or exhausted
        or (action == 1 and not lastPacket.canPrevious) or (action == 2 and not lastPacket.canPlayPause)
        or (action == 3 and not lastPacket.canNext) or #pending >= 6 then return end
    if action == VOLUME_ACTION or action == SEEK_ACTION then
        if action == VOLUME_ACTION and lastPacket.volume == nil then return end
        if action == SEEK_ACTION and (not lastPacket.canSeek or lastPacket.length <= 0) then return end
        local maximum = action == SEEK_ACTION and 511 or 100
        if type(argument) ~= "number" or not (argument >= 0 and argument <= maximum)
            or argument ~= math.floor(argument) then return end
    end
    if seekSeconds ~= nil and (action ~= SEEK_ACTION or not lastPacket.preciseTiming
        or type(seekSeconds) ~= "number" or not (seekSeconds >= 0 and seekSeconds <= lastPacket.length)
        or seekSeconds ~= math.floor(seekSeconds)) then return end
    if #pending == 0 then
        -- An idle read may already have been written. Use a fresh slot for the click.
        cancelRequest()
        if exhausted then return end
    end
    nextCommandId = nextCommandId % 4095 + 1
    pending[#pending + 1] = { id = nextCommandId, action = action, deadline = now + COMMAND_TIMEOUT,
        argument = (action == VOLUME_ACTION or action == SEEK_ACTION) and argument or nil, seekSeconds = seekSeconds }
    if #pending == 1 then beginRequest() end
    return nextCommandId
end

function ns.RequestVolume(percent)
    return ns.Request(VOLUME_ACTION, percent)
end

function ns.RequestSeek(fraction)
    if lastPacket and type(fraction) == "number" and fraction >= 0 and fraction <= 1 then
        local argument = ns.SeekTarget(fraction, lastPacket.length, lastPacket.preciseTiming)
        if lastPacket.preciseTiming then return ns.Request(SEEK_ACTION, 0, argument) end
        return ns.Request(SEEK_ACTION, argument)
    end
end

local previousCap = 101
function ns.RefreshBossStrip()
    if not strip then return end
    local cap = ns.BossDirective and ns.BossDirective() or 101
    local active = cap ~= 101
    local show = (bridgeActive and not exhausted and (requesting or not inRetryReserve())) or active
    if show then paint() end
    strip:SetShown(show)
    if cap ~= previousCap and bridgeActive and lastPacket and misses == 0 and ns.card:IsVisible() and cap ~= 102 then
        -- Allow two screen samples plus the helper's one-second mixer cache.
        -- An outstanding command completes first.
        bossRefreshAt = GetTime() + 2
        if not requesting and not pending[1] then schedule(2, beginRequest) end
    end
    previousCap = cap
end

setBridgeActive = function(active, delay)
    active = not not active
    if bridgeActive == active then return end
    bridgeActive = active
    if not active then
        events:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        bossRefreshAt = nil
        wipe(hiddenBindings)
        bindingDeadline = nil
        cancelRequest()
        wipe(pending)
        ns.RefreshBossStrip()
        return
    end
    expireConnection(GetTime())
    if not exhausted and inRetryReserve() and finishIfNoReconnectPaths() then return end
    armInputRetry()
    ns.RefreshBossStrip()
    if bindingDeadline then
        schedule(delay, function() beginRequest(true) end)
    elseif not inRetryReserve() or connectionState == "setup" then
        schedule(delay, beginRequest)
    end
end

function ns.SetInfoBarWatching(watching)
    if infoBarWatching == watching then return end
    infoBarWatching = watching
    if strip then
        setBridgeActive(watching or ns.card:IsVisible() or bindingDeadline ~= nil, 0.15)
    end
end

function ns.RunBinding(action)
    if not ns.card or exhausted then return end
    if not bindingDeadline and ns.card:IsVisible() then return ns.card:PlaybackAction(action) end
    -- Read current capabilities and mixer level before issuing a hidden
    -- keypress. Join the bar's outstanding read if it already has one.
    if #hiddenBindings + #pending >= 6 then return end
    hiddenBindings[#hiddenBindings + 1] = action
    if bindingDeadline then return end
    bindingDeadline = GetTime() + 4
    if not bridgeActive then
        setBridgeActive(true, 0.25)
    elseif not requesting then
        schedule(0.25, function() beginRequest(true) end)
    end
end

local function newSession(settings)
    -- The helper remembers slots and acknowledged commands across UI reloads.
    -- Start with a fresh random draw so unsaved concurrent clients can diverge.
    local recent = settings.recentSessions
    if type(recent) ~= "table" or #recent > RECENT_SESSIONS then recent = {} end
    local used = {}
    for _, id in ipairs(recent) do
        if type(id) == "number" and id >= 1 and id <= MAX_SESSION_ID then used[id] = true end
    end
    local id = math.random(1, MAX_SESSION_ID)
    while used[id] do id = id % MAX_SESSION_ID + 1 end
    if #recent == RECENT_SESSIONS then table.remove(recent, 1) end
    recent[#recent + 1] = id
    settings.recentSessions = recent
    return id
end

local function initialize()
    MyMusicDB = type(MyMusicDB) == "table" and MyMusicDB or {}
    session = newSession(MyMusicDB)
    ns.card = ns.CreateCard()
    if ns.BindSkinFrame then ns.BindSkinFrame(ns.card) end
    ns.card:SetSnapshot({ ready = false }, "Waiting for the Spotify helper", "checking")
    inbox = ns.CreateTextureInbox()
    preciseTimingAvailable = inbox:SupportsPreciseTiming()

    strip = CreateFrame("Frame", nil, UIParent)
    strip:SetAllPoints(UIParent)
    strip:SetFrameStrata("TOOLTIP")
    strip:EnableMouse(false)
    for index = 1, PIXEL_COUNT do pixels[index] = strip:CreateTexture(nil, "ARTWORK") end
    -- The helper samples these four references alongside the data in each capture.
    for index = 1, REFERENCE_COUNT do paintDigit(index, index - 1) end
    alignStrip()
    ns.card:HookScript("OnShow", function()
        setBridgeActive(true, 0.15)
    end)
    ns.card:HookScript("OnHide", function()
        setBridgeActive(infoBarWatching or bindingDeadline ~= nil, 0.15)
    end)
    setBridgeActive(infoBarWatching or ns.card:IsVisible(), 0.15)
    if ns.CreateSettings then ns.CreateSettings(ns.card, MyMusicDB) end
end

events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        initialize()
    elseif event == "GLOBAL_MOUSE_DOWN" then
        -- The first click back in WoW can also wake parked recovery.
        -- Re-arm only after a real response; ordinary clicks cannot drain slots.
        self:UnregisterEvent(event)
        allowInputRetry = false
        ns.RetryConnection()
    elseif pixels[1] then
        alignStrip()
    end
end)
