local addonName, ns = ...

local key, name = "TavernStereo", "Tavern Stereo"
local labels = {
    checking = "Checking helper…",
    helper = "Waiting for helper",
    stopped = "No active track",
    setup = "Setup required",
    exhausted = "Reload required",
    update = "Helper update needed",
    unavailable = "Controls unavailable",
}
local api, watchedCard, latest, state, label, labelWidth
local watchTimer, lastDraw
local drawTimeout = 18 -- slightly longer than the bridge's normal 16-second refresh
local equalizerPath = "Interface\\AddOns\\" .. addonName .. "\\Media\\Equalizer.tga"
local transparentPath = "Interface\\AddOns\\" .. addonName .. "\\Media\\InboxSentinel.tga"
local meterWidth, titlePadding = 16, 5
local spacer = ("|T%s:14:%d|t"):format(transparentPath, meterWidth + titlePadding)
local staticGap = ("|T%s:14:%d|t"):format(transparentPath, titlePadding)
local hostKey = "api:" .. key
local overlay, owner, bindQueued, staticBars, showingStaticBars
local bars = {}
local red, green, blue
local phase, level, nextDraw = 0, 0, 0
local drawnWidth, widthReset = nil, ""

local function visible()
    return ns.card and ns.card:IsVisible()
end

-- Card.lua's PAPER and MUTED. A helper from level 2 draws the title image in
-- white, so the markup colours it; older helpers painted these colours in.
local TITLE_INK, ARTIST_INK = "245:237:219", "176:171:188"

local function artwork(height, width, top, bottom, right, ink)
    if not latest or not latest.ready or type(latest.artPath) ~= "string" or latest.artPath == ""
        or type(latest.artWidth) ~= "number" or latest.artWidth < 256
        or type(latest.artHeight) ~= "number" or latest.artHeight < bottom then return end
    return ("|T%s:%d:%d:0:0:%d:%d:0:%d:%d:%d%s|t"):format(latest.artPath, height, width,
        latest.artWidth, latest.artHeight, right or 256, top, bottom, latest.whiteInk and ":" .. ink or "")
end

local function barLabel()
    if not latest or not latest.ready then return labels[state] or labels.checking end
    -- The helper sends title and artist as two rows of the same committed image.
    local right = latest.titleWidth
    if type(right) ~= "number" or not (right >= 1 and right <= 256) then right = 256 end
    right = math.ceil(right)
    local width = math.ceil(right * 16 / 20)
    local title = artwork(16, width, 0, 20, right, TITLE_INK)
    if not title then return "Title unavailable" end
    return latest.playing and title or "Paused · " .. title, width
end

local function setBarColors(_, theme)
    local accent = theme and theme.accent
    local r = accent and accent[1] or 224 / 255
    local g = accent and accent[2] or 199 / 255
    local b = accent and accent[3] or 133 / 255
    if r == red and g == green and b == blue then return end
    red, green, blue = r, g, b
    staticBars = ("|T%s:14:%d:0:1:256:16:240:256:1:15:%d:%d:%d|t"):format(equalizerPath, meterWidth,
        math.floor(red * 255 + 0.5), math.floor(green * 255 + 0.5), math.floor(blue * 255 + 0.5)) .. staticGap
    for _, bar in ipairs(bars) do bar:SetColorTexture(red, green, blue, 1) end
    -- Native textures recolor in place. Only an inline icon changes the label.
    if api and watchTimer and showingStaticBars then api.RefreshInfoBarElement(key) end
end

-- Same check as Card.lua. Kept here so this file loads and is tested by itself.
local function reducedMotion()
    local read = C_CVar and C_CVar.GetCVarBool or GetCVarBool
    if not read then return false end
    local ok, enabled = pcall(read, "reducedUnexpectedMovement")
    return ok and enabled
end

-- OneForAll's public text callback supplies no frame. Its 6.11 layout sets
-- the cell key before that callback, and assigns the FontString just after it.
local function ownedCell(cell, band, drawn)
    if not cell or cell.key ~= hostKey or not cell.GetParent or cell:GetParent() ~= band then return false end
    local region = cell.text
    if type(region) ~= "table" and type(region) ~= "userdata" then return false end
    return region.GetText and region.GetParent and region:GetParent() == cell and cell.IsVisible
        and (not drawn or cell:IsVisible() and (region:GetText() or ""):sub(1, #spacer) == spacer)
end

local function findCell(drawn)
    local band = _G.OneForAllInfoBar
    if not band or not band.GetChildren then return end
    if ownedCell(owner, band, drawn) then return owner end
    for _, cell in ipairs({band:GetChildren()}) do
        if ownedCell(cell, band, drawn) then return cell end
    end
end

local function hideBars()
    if overlay then overlay:Hide() end
end

local function animate(frame, elapsed)
    -- The host recycles buttons when elements move or are removed.
    if not owner or owner.key ~= hostKey then frame:Hide(); return end
    phase = phase + elapsed
    level = math.min(1, level + elapsed / 0.30)
    local now = GetTime()
    if now + 0.000001 < nextDraw then return end
    if now - nextDraw >= ns.PlaybackBarInterval then nextDraw = now end
    nextDraw = nextDraw + ns.PlaybackBarInterval
    for index, bar in ipairs(bars) do
        bar:SetHeight(ns.PlaybackBarHeight(index, phase, level, false))
    end
end

local function createOverlay(cell)
    overlay = CreateFrame("Frame", nil, cell)
    overlay:Hide()
    overlay:EnableMouse(false)
    overlay:SetSize(meterWidth, 14)
    for index = 1, 4 do
        local bar = overlay:CreateTexture(nil, "ARTWORK")
        bar:SetColorTexture(red, green, blue, 1)
        bar:SetSize(2, 3)
        bar:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", (index - 1) * 4, 1)
        bars[index] = bar
    end
    overlay:SetScript("OnUpdate", animate)
    overlay:RegisterEvent("CVAR_UPDATE")
    overlay:SetScript("OnEvent", function(_, _, setting)
        if watchTimer and labelWidth and latest and latest.playing
            and setting and setting:lower() == "reducedunexpectedmovement" then
            if reducedMotion() then hideBars() end
            api.RefreshInfoBarElement(key)
        end
    end)
end

local function bindAfterLayout()
    bindQueued = false
    if not watchTimer or not latest or not latest.playing or not labelWidth or reducedMotion() then return end
    -- A hidden trailing button can keep the old key after an element moves.
    local cell = findCell(true)
    if not cell then
        hideBars()
        return
    end
    if owner ~= cell then
        owner = cell
        overlay:SetParent(cell)
        overlay:ClearAllPoints()
        -- Align the bar bottoms with the painted title's baseline inside its inline texture.
        overlay:SetPoint("LEFT", cell.text, "LEFT", 0, 3)
    end
    if not overlay:IsShown() then
        level, nextDraw = 0, 0
        overlay:Show()
    end
end

local function forgetHiddenTrack()
    if watchTimer or visible() then return end
    latest = nil
    -- The bridge may stay in the same error state without sending another
    -- notification, especially once it reaches its reserve of manual retries.
    if state ~= "exhausted" and state ~= "setup" and state ~= "helper" and state ~= "update" then state = nil end
end

local function checkWatching()
    local remaining = lastDraw + drawTimeout - GetTime()
    if remaining > 0 then
        watchTimer = C_Timer.NewTimer(remaining, checkWatching)
        return
    end
    -- The public API redraws only selected cells on an open bar, after 0.2s.
    -- A quiet or disconnected player still needs this check to notice removal.
    local previousDraw = lastDraw
    watchTimer = C_Timer.NewTimer(1, function()
        if lastDraw ~= previousDraw then
            checkWatching()
        else
            watchTimer, label, labelWidth, showingStaticBars = nil, nil, nil, nil
            hideBars()
            ns.SetInfoBarWatching(false)
            forgetHiddenTrack()
        end
    end)
    api.RefreshInfoBarElement(key)
end

local function barText()
    lastDraw = GetTime()
    if not watchTimer then
        watchTimer = C_Timer.NewTimer(drawTimeout, checkWatching)
        ns.SetInfoBarWatching(true)
    end
    if not label then label, labelWidth = barLabel() end
    -- OneForAll keeps the widest label whose non-digit text stays the same.
    -- A zero-width color reset lets a shorter title reclaim its actual width.
    if drawnWidth and labelWidth and drawnWidth ~= labelWidth then widthReset = widthReset == "" and "|r" or "" end
    drawnWidth = labelWidth
    showingStaticBars = false
    if not labelWidth or not latest.playing then
        hideBars()
        return labelWidth and label .. widthReset or label
    end
    local cell = findCell()
    if cell and not overlay then createOverlay(cell) end
    if not cell or reducedMotion() then
        hideBars()
        showingStaticBars = true
        return staticBars .. label .. widthReset
    end
    if not bindQueued then
        bindQueued = true
        C_Timer.After(0, bindAfterLayout)
    end
    return spacer .. label .. widthReset
end

local function watchCard()
    if not ns.card or watchedCard == ns.card then return end
    watchedCard = ns.card
    -- The card is created at login, after WoW has restored the saved skin.
    if ns.BindSkinFrame then ns.BindSkinFrame({ ApplySkin = setBarColors }) end
    watchedCard:HookScript("OnHide", forgetHiddenTrack)
    forgetHiddenTrack()
end

function ns.UpdateInfoBar(snapshot, connectionState)
    latest, state = snapshot, connectionState
    if not latest or not latest.ready or not latest.playing then hideBars() end
    if api then watchCard() end
    forgetHiddenTrack()
    if not api or not watchTimer then return end
    local text, width = barLabel()
    if label ~= text then
        label, labelWidth = text, width
        api.RefreshInfoBarElement(key)
    end
end

local function toggleCard(_, button)
    if button == "LeftButton" and ns.card then ns.card:SetCardVisible(not ns.card:IsShown()) end
end

local function tooltip(tip)
    tip:AddLine(name, 1, 0.82, 0)
    if latest and latest.ready then
        tip:AddLine(latest.playing and "Playing" or "Paused", 1, 1, 1)
        tip:AddLine(artwork(20, 256, 0, 20, nil, TITLE_INK) or "Title unavailable")
        local artist = artwork(16, 256, 24, 40, nil, ARTIST_INK)
        if artist then tip:AddLine(artist) end
    else
        tip:AddLine(labels[state] or labels.checking, 1, 1, 1)
    end
    tip:AddLine(visible() and "Left-click to hide the player." or "Left-click to show the player.", 0.8, 0.8, 0.8)
    tip:AddLine("Right-click for music controls and settings.", 0.8, 0.8, 0.8)
end

local function menu()
    local result = {}
    local packet = latest and latest.ready and latest or nil
    if state == "helper" or state == "update" then
        result[#result + 1] = { text = "Retry connection", onClick = function() ns.RetryConnection() end }
    end
    local function action(caption, keybind, supported)
        if supported or (not latest and not state and not visible()) then
            result[#result + 1] = { text = caption, onClick = function() ns.RunBinding(keybind) end }
        end
    end
    action(packet and (packet.playing and "Pause" or "Play") or "Play / pause", "playpause", packet and packet.canPlayPause)
    action("Previous track", "previous", packet and packet.canPrevious)
    action("Next track", "next", packet and packet.canNext)
    action("Mute / restore volume", "mute", packet and packet.volume ~= nil)
    result[#result + 1] = { text = "Tavern Stereo settings", onClick = function() ns.OpenSettings() end }
    return result
end

local function register()
    local host = _G.OneForAll_API
    if type(host) ~= "table" or type(host.RegisterInfoBarElement) ~= "function"
        or type(host.RefreshInfoBarElement) ~= "function" then return end
    setBarColors()
    local added = host.RegisterInfoBarElement({
        addon = name, key = key, label = name, text = barText,
        tooltip = tooltip, onClick = toggleCard, menu = menu,
    })
    if added then
        api = host
        ns.InfoBarUsesTitleWidth = true
        watchCard()
    end
    return added
end

if not register() then
    local events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("PLAYER_LOGIN")
    events:SetScript("OnEvent", function(self, event, addon)
        if (event == "PLAYER_LOGIN" or addon == "OneForAll") and register() then
            self:UnregisterAllEvents()
        end
    end)
end
