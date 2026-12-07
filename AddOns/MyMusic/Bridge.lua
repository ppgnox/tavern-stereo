local _, ns = ...

local IDLE_SLOT_OFFSET = 1024
local NORMAL_DELAY = 16
local RETRY_DELAY = 0.015
local REQUEST_DELAY = 0.23
local PAUSE_DELAY = 0.22
local SKIP_DELAY = 0.30
local REPEAT_REQUEST_DELAY = 0.15
local TIMEOUT = 36
local PADDING = 6
local CELL_COUNT = 12
local markerLevels = { 0, 1 / 3, 2 / 3, 1 }
local actions = { [1] = true, [2] = true, [3] = true }

local pixels, frame, pending = {}, {}, {}
local session, slot, nextCommandId = 0, 1, 0
local lastPacket, lastSignalAt
local exhausted, bridgeVisible, requesting = false, false, false
local strip, inbox, timer, beginRequest

local function putNumber(index, value, digits)
    for cell = index + digits - 1, index, -1 do
        frame[cell] = value % 64
        value = math.floor(value / 64)
    end
end

local function paint()
    local command = pending[1]
    frame[1], frame[2] = 52, 7
    putNumber(3, session, 4)
    putNumber(7, exhausted and 0 or (requesting and slot or IDLE_SLOT_OFFSET + slot), 2)
    putNumber(9, command and command.id or 0, 2)
    frame[11] = command and command.action or 0

    local sum = 0
    for index = 1, CELL_COUNT - 1 do sum = sum + index * frame[index] end
    frame[CELL_COUNT] = sum % 64
    for index = 1, CELL_COUNT do
        local value = frame[index]
        pixels[index]:SetColorTexture(markerLevels[math.floor(value / 16) + 1],
            markerLevels[math.floor(value / 4) % 4 + 1], markerLevels[value % 4 + 1], 1)
    end
end

local function alignStrip()
    local width, height = GetPhysicalScreenSize()
    if not width or not height or width <= 0 or height <= 0 then return end
    local x = PADDING * UIParent:GetWidth() / width
    local y = PADDING * UIParent:GetHeight() / height
    for index = 1, CELL_COUNT do
        local pixel = pixels[index]
        pixel:ClearAllPoints()
        pixel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x * index, y)
        pixel:SetSize(x, y)
    end
end

local function cancelTimer()
    if timer then timer:Cancel(); timer = nil end
end

local function schedule(delay, callback)
    cancelTimer()
    if not bridgeVisible or exhausted then return end
    timer = C_Timer.NewTimer(delay, function()
        timer = nil
        callback()
    end)
end

local function expireConnection(now)
    if not lastSignalAt or now - lastSignalAt <= TIMEOUT then return end
    lastPacket, lastSignalAt = nil, nil
    wipe(pending)
    ns.card:SetSnapshot({ ready = false }, "Waiting for the Spotify helper")
end

local function consumeSlot()
    requesting = false
    slot = slot + 1
    if slot <= ns.TextureSlotCount then return end
    exhausted = true
    lastPacket, lastSignalAt = nil, nil
    wipe(pending)
    strip:SetShown(false)
    ns.card:SetSnapshot({ ready = false }, "Reload WoW to reconnect Tavern Stereo")
end

local function applyPacket(packet, now)
    local command = pending[1]
    local confirmPause = command and command.action == 2 and packet.ack == command.id
        and lastPacket and packet.ready and lastPacket.playing == packet.playing
    if command and packet.ack == command.id then table.remove(pending, 1) end
    lastPacket, lastSignalAt = packet, now
    local message
    if packet.state == 0 then
        message = "Start a track in Spotify Desktop"
    elseif packet.state == 2 then
        message = "Spotify media controls unavailable"
    end
    ns.card:SetSnapshot(packet, message)
    return confirmPause
end

local function completeRequest(packet)
    if not requesting then return end
    consumeSlot()
    if exhausted or not bridgeVisible then return end

    local now = GetTime()
    local verifyPause
    if packet then
        verifyPause = applyPacket(packet, now)
    else
        expireConnection(now)
    end
    paint()

    local delay = NORMAL_DELAY
    if pending[1] then
        delay = RETRY_DELAY
    elseif verifyPause then
        delay = 0.32
    elseif packet and packet.playing and packet.length > 0 then
        local remaining = packet.length - packet.position
        if remaining > 0 then delay = math.max(0.45, math.min(NORMAL_DELAY, remaining + 0.12)) end
    elseif not lastPacket then
        delay = 3
    end
    schedule(delay, beginRequest)
end

beginRequest = function()
    if exhausted or not bridgeVisible or requesting then return end
    expireConnection(GetTime())
    if not inbox:Available() then
        ns.card:SetStatus("Run Tavern Stereo Setup")
        schedule(NORMAL_DELAY, beginRequest)
        return
    end

    requesting = true
    paint()
    local command = pending[1]
    local delay = REQUEST_DELAY
    if command then
        delay = command.requested and REPEAT_REQUEST_DELAY or (command.action == 2 and PAUSE_DELAY or SKIP_DELAY)
        command.requested = true
    end
    schedule(delay, function()
        inbox:Read(slot, session, completeRequest)
    end)
end

local function cancelRequest()
    cancelTimer()
    if requesting then
        inbox:Cancel()
        consumeSlot()
    end
end

function ns.Request(action)
    if not bridgeVisible or not actions[action] or not lastPacket or not lastPacket.ready or exhausted
        or (action == 1 and not lastPacket.canPrevious) or (action == 2 and not lastPacket.canPlayPause)
        or (action == 3 and not lastPacket.canNext) or #pending >= 6 then return end
    if #pending == 0 then
        -- An idle read may already have been written. Use a fresh slot for the click.
        cancelRequest()
        if exhausted then return end
    end
    nextCommandId = nextCommandId % 4095 + 1
    pending[#pending + 1] = { id = nextCommandId, action = action }
    if #pending == 1 then beginRequest() else paint() end
    return nextCommandId
end

local function setBridgeVisible(visible, delay)
    bridgeVisible = visible
    strip:SetShown(visible and not exhausted)
    if not visible then
        cancelRequest()
        wipe(pending)
        return
    end
    expireConnection(GetTime())
    paint()
    schedule(delay, beginRequest)
end

local function initialize()
    MyMusicDB = type(MyMusicDB) == "table" and MyMusicDB or {}
    session = math.random(1, 16383)
    ns.card = ns.CreateCard()
    ns.card:SetSnapshot({ ready = false }, "Waiting for the Spotify helper")
    inbox = ns.CreateTextureInbox()

    strip = CreateFrame("Frame", nil, UIParent)
    strip:SetAllPoints(UIParent)
    strip:SetFrameStrata("TOOLTIP")
    strip:EnableMouse(false)
    for index = 1, CELL_COUNT do pixels[index] = strip:CreateTexture(nil, "ARTWORK") end
    alignStrip()
    ns.card:HookScript("OnShow", function() setBridgeVisible(true, 0.15) end)
    ns.card:HookScript("OnHide", function() setBridgeVisible(false) end)
    setBridgeVisible(ns.card:IsVisible(), 0.85)
    if ns.CreateSettings then ns.CreateSettings(ns.card, MyMusicDB) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        initialize()
    elseif pixels[1] then
        alignStrip()
    end
end)
