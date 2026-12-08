local addonName, ns = ...

local rootPath = "Interface\\AddOns\\" .. addonName .. "\\"
local mediaPath = rootPath .. "Media\\"
local boldFont = rootPath .. "Fonts\\Barlow-Bold.ttf"
local bodyFont = rootPath .. "Fonts\\Barlow-Medium.ttf"

local COMPACT_WIDTH, EXPANDED_WIDTH = 236, 300
local COMPACT_HEIGHT = 54
local CARD_SCALES = { small = 0.85, standard = 1, large = 1.2 }
local METADATA_LEFT, METADATA_RIGHT = 40, 14
local METADATA_PIXELS = 256
local TITLE_HEIGHT, ARTIST_TOP, ARTIST_HEIGHT = 20, 24, 16
local HOVER_SECONDS, CLOSE_DELAY = 0.18, 0.25
local BAR_INTERVAL = 1 / 60
local DETAILS_INSET = 14
local PLAYBACK_CONFIRMATION_SECONDS = 3
local VOLUME_TRACK_WIDTH, VOLUME_KNOB_SIZE = 72, 9
local DEFAULT_RESTORE_VOLUME = 50
local INSET = 14
local PANEL = { 23 / 255, 19 / 255, 33 / 255, 240 / 255 }
local BORDER = { 158 / 255, 133 / 255, 87 / 255, 191 / 255 }
local GOLD = { 224 / 255, 199 / 255, 133 / 255 }
local PAPER = { 245 / 255, 237 / 255, 219 / 255 }
local MUTED = { 176 / 255, 171 / 255, 188 / 255 }
local SPOTIFY = { 120 / 255, 189 / 255, 140 / 255 }
local TAVERN = { background = PANEL, border = BORDER, accent = GOLD, text = PAPER, muted = MUTED, brand = SPOTIFY }
local RESTING_BARS = { 0.72, 0.35, 0.93, 0.48 }
local GLYPHS = { previous = 0, play = 1, pause = 2, next = 3, grip = 4, speaker = 5, muted = 6 }
-- Names the setup to run, so a player picks the download that matches this addon.
local ADDON_VERSION = (function()
    local read = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local ok, version = pcall(read, addonName, "Version")
    return ok and type(version) == "string" and version ~= "" and " " .. version or ""
end)()
local CONNECTION_TEXT = {
    checking = { "Checking helper…", "Waiting for the helper to respond." },
    helper = { "Waiting for helper", "Keep WoW in front, then retry." },
    stopped = { "No active track", "Start a track in Spotify Desktop." },
    setup = { "Setup required", "Run Tavern Stereo Setup, then /reload in WoW." },
    exhausted = { "Reload required", "Type /reload in WoW to reconnect." },
    update = { "Helper update needed", "Run Tavern Stereo Setup" .. ADDON_VERSION .. ", then restart WoW." },
    unavailable = { "Controls unavailable", "Open Spotify Desktop and resume playback." },
}

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function playbackBarHeight(index, phase, level, reduced)
    local i = index - 1
    local bounce = reduced and RESTING_BARS[index]
        or 0.5 + 0.32 * math.sin(phase * (5.1 + i * 1.7) + i * 1.3)
            + 0.22 * math.sin(phase * (8.3 - i * 1.1) + i * 2.1)
    return 3 + 9 * clamp(bounce, 0, 1) * level
end

ns.PlaybackBarHeight = playbackBarHeight
ns.PlaybackBarInterval = BAR_INTERVAL

local function approach(current, target, amount)
    if current < target then
        return math.min(target, current + amount)
    end
    return math.max(target, current - amount)
end

local function literal(text)
    return (tostring(text or ""):gsub("[%c]", " "):gsub("|", "||"))
end

local function styleText(label, font, size, tint, skinFont)
    if not (skinFont and label:SetFont(skinFont, size)) and not label:SetFont(font, size) then
        local gameFont = GameFontNormal:GetFont()
        label:SetFont(gameFont, size)
    end
    label:SetTextColor(unpack(tint))
end

local function makeText(parent, font, size, tint)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    styleText(label, font, size, tint)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    return label
end

local function rectangle(parent, layer, color, first, second, left, top, right, bottom)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(unpack(color))
    texture:SetPoint("TOPLEFT", parent, first, left, top)
    texture:SetPoint("BOTTOMRIGHT", parent, second, right, bottom)
    return texture
end

local function addBackground(parent)
    local radius = 12
    local original = {
        rectangle(parent, "BACKGROUND", PANEL, "TOPLEFT", "BOTTOMRIGHT", radius, -radius, -radius, radius),
        rectangle(parent, "BACKGROUND", PANEL, "TOPLEFT", "TOPRIGHT", radius, -1, -radius, -radius),
        rectangle(parent, "BACKGROUND", PANEL, "BOTTOMLEFT", "BOTTOMRIGHT", radius, radius, -radius, 1),
        rectangle(parent, "BACKGROUND", PANEL, "TOPLEFT", "BOTTOMLEFT", 1, -radius, radius, radius),
        rectangle(parent, "BACKGROUND", PANEL, "TOPRIGHT", "BOTTOMRIGHT", -radius, -radius, -1, radius),
        rectangle(parent, "BACKGROUND", BORDER, "TOPLEFT", "TOPRIGHT", radius, 0, -radius, -1),
        rectangle(parent, "BACKGROUND", BORDER, "BOTTOMLEFT", "BOTTOMRIGHT", radius, 1, -radius, 0),
        rectangle(parent, "BACKGROUND", BORDER, "TOPLEFT", "BOTTOMLEFT", 0, -radius, 1, radius),
        rectangle(parent, "BACKGROUND", BORDER, "TOPRIGHT", "BOTTOMRIGHT", -1, -radius, 0, radius),
    }

    local corners = {
        { "TOPLEFT", 0, 1, 0, 1 }, { "TOPRIGHT", 1, 0, 0, 1 },
        { "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 },
    }
    for _, corner in ipairs(corners) do
        local texture = parent:CreateTexture(nil, "BACKGROUND")
        texture:SetTexture(mediaPath .. "Corner.tga")
        texture:SetSize(radius, radius)
        texture:SetPoint(corner[1])
        texture:SetTexCoord(corner[2], corner[3], corner[4], corner[5])
        original[#original + 1] = texture
    end

    local square
    return function(theme)
        if theme and not square then
            square = {
                rectangle(parent, "BACKGROUND", theme.background, "TOPLEFT", "BOTTOMRIGHT", 1, -1, -1, 1),
                rectangle(parent, "BACKGROUND", theme.border, "TOPLEFT", "TOPRIGHT", 0, 0, 0, -1),
                rectangle(parent, "BACKGROUND", theme.border, "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1, 0, 0),
                rectangle(parent, "BACKGROUND", theme.border, "TOPLEFT", "BOTTOMLEFT", 0, -1, 1, 1),
                rectangle(parent, "BACKGROUND", theme.border, "TOPRIGHT", "BOTTOMRIGHT", -1, -1, 0, 1),
            }
        end
        if square then
            for _, texture in ipairs(original) do texture:SetShown(not theme) end
            for index, texture in ipairs(square) do
                texture:SetShown(theme ~= nil)
                if theme then texture:SetColorTexture(unpack(index == 1 and theme.background or theme.border)) end
            end
        end
    end
end

local function setGlyph(texture, name)
    local index = GLYPHS[name]
    texture:SetTexCoord((32 * index + 0.5) / 256, (32 * index + 31.5) / 256, 0.5 / 32, 31.5 / 32)
end

local function makeGlyph(parent, layer, name, width, height, tint)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetTexture(mediaPath .. "Glyphs.tga")
    texture:SetSize(width, height)
    texture:SetVertexColor(unpack(tint))
    setGlyph(texture, name)
    return texture
end

function ns.CreateMinimapGlyph(button)
    local glyph = makeGlyph(button, "ARTWORK", "play", 23, 23, SPOTIFY)
    glyph:SetPoint("CENTER")
end

local function hideTooltip(owner)
    if GameTooltip:IsOwned(owner) then
        GameTooltip:Hide()
    end
end

local function makeButton(parent, glyphName, tooltip, width)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 36)
    button:RegisterForClicks("LeftButtonUp")
    button.caption = tooltip

    local accent = button:CreateTexture(nil, "HIGHLIGHT")
    accent:SetTexture(mediaPath .. "Highlight.tga")
    accent:SetPoint("CENTER")
    accent:SetSize(math.min(width, 34), math.min(width, 34))
    accent:SetVertexColor(1, 1, 1, 0.09)
    button:SetHighlightTexture(accent)
    button.hoverArt = accent

    button.icon = makeGlyph(button, "ARTWORK", glyphName, 21, 21, PAPER)
    button.icon:SetPoint("CENTER", 0, 0)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.caption)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnHide", hideTooltip)
    return button
end

local function setEnabled(button, enabled)
    if enabled then
        button:Enable()
        button.icon:SetAlpha(1)
    else
        button:Disable()
        button.icon:SetAlpha(0.30)
    end
end

local function styleBar(track, fill, theme)
    if theme then
        local muted = theme.muted
        track:SetColorTexture(muted[1], muted[2], muted[3], 0.25)
    else
        track:SetColorTexture(1, 1, 1, 0.09)
    end
    if theme and theme.statusbar then
        fill:SetTexture(theme.statusbar)
        fill:SetVertexColor(unpack(theme.accent))
    else
        fill:SetColorTexture(unpack(theme and theme.accent or GOLD))
        fill:SetVertexColor(1, 1, 1, 1)
    end
end

local WHITE = { 1, 1, 1 }
-- The helper bakes PAPER and MUTED into the glyphs on a transparent atlas.
-- Tint the two cropped regions independently. A multiplier of one restores
-- the original pixels when returning to Tavern Stereo.
local function tintArtwork(texture, ink, color)
    texture:SetVertexColor(math.min(1, color[1] / ink[1]), math.min(1, color[2] / ink[2]),
        math.min(1, color[3] / ink[3]), color[4] or 1)
end

local function timeText(seconds)
    seconds = math.floor(seconds)
    if seconds >= 3600 then
        return ("%d:%02d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
    end
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function reducedMotion()
    local read = C_CVar and C_CVar.GetCVarBool or GetCVarBool
    if not read then return false end
    local ok, enabled = pcall(read, "reducedUnexpectedMovement")
    return ok and enabled
end

function ns.CardScale(size)
    return CARD_SCALES[size] or 1
end

local function createHeaderArtwork(header)
    local source = makeText(header, boldFont, 10, SPOTIFY)
    source:SetPoint("TOPLEFT", 14, -10)
    source:SetText("TAVERN STEREO")
    local grip = makeGlyph(header, "ARTWORK", "grip", 13, 10, MUTED)
    grip:SetPoint("TOPRIGHT", -14, -10)
    grip:SetAlpha(0.72)
    local bars = {}
    for index = 1, 4 do
        local bar = header:CreateTexture(nil, "ARTWORK")
        bar:SetColorTexture(unpack(GOLD))
        bar:SetSize(3, 3)
        bar:SetPoint("BOTTOMLEFT", header, "TOPLEFT", 14 + (index - 1) * 5, -39)
        bars[index] = bar
    end
    local songTitle = makeText(header, boldFont, 15, PAPER)
    songTitle:SetPoint("TOPLEFT", METADATA_LEFT, -24)
    songTitle:SetPoint("TOPRIGHT", -METADATA_RIGHT, -24)
    local function apply(theme)
        styleText(source, boldFont, 10, theme.brand, theme.font)
        styleText(songTitle, boldFont, 15, theme.text, theme.font)
        grip:SetVertexColor(unpack(theme.muted))
        for _, bar in ipairs(bars) do bar:SetColorTexture(unpack(theme.accent)) end
    end
    return songTitle, bars, apply, grip
end

function ns.CreateSizePreview(parent)
    local preview = CreateFrame("Frame", nil, parent)
    preview:SetSize(COMPACT_WIDTH, COMPACT_HEIGHT)
    local background = addBackground(preview)
    local title, bars, applyHeader = createHeaderArtwork(preview)
    -- After a cold start WoW can leave this title blank: its width comes from
    -- two anchors, and text set before the panel is laid out may not redraw.
    -- Set it again whenever the preview is shown or restyled.
    local function showTitle()
        title:SetText("")
        title:SetText("A Night at the Tavern")
    end
    showTitle()
    preview:SetScript("OnShow", showTitle)
    for index, bar in ipairs(bars) do bar:SetHeight(playbackBarHeight(index, 0, 1, true)) end
    function preview:ApplySkin(theme)
        background(theme)
        applyHeader(theme or TAVERN)
        showTitle()
    end
    return preview
end

function ns.CreateCard()
    MyMusicDB = type(MyMusicDB) == "table" and MyMusicDB or {}
    local position = MyMusicDB
    position.x = clamp(tonumber(position.x) or 1, 0, 1)
    position.y = clamp(tonumber(position.y) or 0, 0, 1)

    local frame = CreateFrame("Frame", "MyMusicCard", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
    frame:EnableMouse(true)
    frame:SetSize(COMPACT_WIDTH, COMPACT_HEIGHT)
    local background = addBackground(frame)

    local function travel()
        -- Work in card units, including the parent inset and saved drag position.
        local ratio = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
        local inset = INSET * ratio
        return math.max(0, UIParent:GetWidth() * ratio - frame:GetWidth() - 2 * inset),
            math.max(0, UIParent:GetHeight() * ratio - frame:GetHeight() - 2 * inset), inset, ratio
    end

    local function place()
        local travelX, travelY, inset = travel()
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
            inset + travelX * position.x, inset + travelY * position.y)
    end

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", 0, 0)
    header:SetHeight(43)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")

    local function finishMove()
        if not frame.moving then return end
        frame:StopMovingOrSizing()
        if frame.SetUserPlaced then frame:SetUserPlaced(false) end
        frame.moving = false
        local travelX, travelY, inset, ratio = travel()
        if frame:GetLeft() and frame:GetBottom() then
            local viewLeft, viewBottom = UIParent:GetLeft() or 0, UIParent:GetBottom() or 0
            position.x = travelX > 0 and clamp((frame:GetLeft() - viewLeft * ratio - inset) / travelX, 0, 1) or position.x
            position.y = travelY > 0 and clamp((frame:GetBottom() - viewBottom * ratio - inset) / travelY, 0, 1) or position.y
        end
        place()
    end

    header:SetScript("OnDragStart", function()
        if position.locked then return end
        hideTooltip(header)
        frame.moving = true
        frame:StartMoving()
    end)
    header:SetScript("OnDragStop", finishMove)
    frame:SetScript("OnHide", finishMove)

    function frame:ResetCardPosition()
        finishMove()
        position.x, position.y = 1, 0
        place()
    end

    function frame:SetCardVisible(visible)
        position.hidden = not visible
        self:SetShown(visible)
    end

    local songTitle, bars, applyHeader, grip = createHeaderArtwork(header)
    local titleArt = header:CreateTexture(nil, "OVERLAY")
    titleArt:SetPoint("TOPLEFT", METADATA_LEFT, -23)
    titleArt:SetHeight(TITLE_HEIGHT)
    titleArt:Hide()

    local details = CreateFrame("Frame", nil, frame)
    details:SetPoint("TOPLEFT", DETAILS_INSET, -42)
    details:SetPoint("TOPRIGHT", -DETAILS_INSET, -42)
    details:SetHeight(90)
    details:Hide()
    if details.SetClipsChildren then details:SetClipsChildren(true) end

    local artist = makeText(details, bodyFont, 12, MUTED)
    artist:SetPoint("TOPLEFT", 26, 0)
    artist:SetPoint("TOPRIGHT", 0, 0)
    local artistArt = details:CreateTexture(nil, "OVERLAY")
    artistArt:SetPoint("TOPLEFT", 26, 0)
    artistArt:SetHeight(ARTIST_HEIGHT)
    artistArt:Hide()

    local timeline = CreateFrame("Frame", "TavernStereoTimeline", details)
    timeline:SetPoint("TOPLEFT", 0, -24)
    timeline:SetPoint("TOPRIGHT", 0, -24)
    timeline:SetHeight(20)
    local track = timeline:CreateTexture(nil, "ARTWORK")
    track:SetPoint("TOPLEFT", 0, 0)
    track:SetPoint("TOPRIGHT", 0, 0)
    track:SetHeight(4)
    track:SetColorTexture(1, 1, 1, 0.09)
    local fill = timeline:CreateTexture(nil, "OVERLAY")
    fill:SetPoint("TOPLEFT", 0, 0)
    fill:SetSize(1, 4)
    fill:SetColorTexture(unpack(GOLD))
    local elapsedText = makeText(timeline, bodyFont, 11, MUTED)
    elapsedText:SetPoint("TOPLEFT", 0, -7)
    local durationText = makeText(timeline, bodyFont, 11, MUTED)
    durationText:SetPoint("TOPRIGHT", 0, -7)

    local controls = CreateFrame("Frame", nil, details)
    controls:SetPoint("TOPLEFT", 0, -45)
    controls:SetPoint("TOPRIGHT", 0, -45)
    controls:SetHeight(36)
    local previous = makeButton(controls, "previous", "Previous track", 30)
    previous:SetPoint("TOPLEFT")
    local playPause = makeButton(controls, "play", "Play", 36)
    playPause:SetPoint("LEFT", previous, "RIGHT", 3, 0)
    local nextTrack = makeButton(controls, "next", "Next track", 30)
    nextTrack:SetPoint("LEFT", playPause, "RIGHT", 3, 0)

    local volumeControls = CreateFrame("Frame", nil, controls)
    volumeControls:SetPoint("RIGHT", 0, 0)
    volumeControls:SetSize(138, 36)
    volumeControls:Hide()
    local speaker = makeButton(volumeControls, "speaker", "Mute Spotify", 28)
    speaker:SetPoint("LEFT", 0, 0)
    local percentage = makeText(volumeControls, bodyFont, 11, MUTED)
    percentage:SetPoint("RIGHT", 0, 0)
    percentage:SetWidth(32)
    percentage:SetJustifyH("RIGHT")

    local slider = CreateFrame("Frame", "TavernStereoVolumeSlider", volumeControls)
    slider:SetPoint("LEFT", volumeControls, "LEFT", 31, 0)
    slider:SetSize(VOLUME_TRACK_WIDTH, 24)
    local volumeTrack = slider:CreateTexture(nil, "ARTWORK")
    volumeTrack:SetPoint("CENTER")
    volumeTrack:SetSize(VOLUME_TRACK_WIDTH, 4)
    volumeTrack:SetColorTexture(1, 1, 1, 0.09)
    local volumeFill = slider:CreateTexture(nil, "ARTWORK", nil, 1)
    volumeFill:SetPoint("LEFT")
    volumeFill:SetSize(1, 4)
    volumeFill:SetColorTexture(unpack(GOLD))
    local volumeKnob = slider:CreateTexture(nil, "OVERLAY")
    volumeKnob:SetTexture(mediaPath .. "Highlight.tga")
    volumeKnob:SetVertexColor(unpack(PAPER))
    volumeKnob:SetSize(VOLUME_KNOB_SIZE, VOLUME_KNOB_SIZE)

    local snapshot = {}
    local status, connectionState = "Waiting for the Spotify helper", "checking"
    local retry = CreateFrame("Button", "TavernStereoRetry", header)
    retry:SetPoint("TOPRIGHT", -32, -4)
    retry:SetSize(61, 20)
    retry:RegisterForClicks("LeftButtonUp")
    local retryLabel = makeText(retry, boldFont, 11, GOLD)
    local palette = TAVERN
    -- Older helpers paint the title image in PAPER and MUTED; level 2 paints it
    -- white. Tinting divides by the ink, so both reach the palette's colours.
    local whiteInk = false
    local function tintTitleArt()
        tintArtwork(titleArt, whiteInk and WHITE or PAPER, palette.text)
        tintArtwork(artistArt, whiteInk and WHITE or MUTED, palette.muted)
    end
    retryLabel:SetPoint("RIGHT", -3, 0)
    retryLabel:SetText("Retry now")
    retry:SetScript("OnEnter", function(self)
        retryLabel:SetTextColor(unpack(palette.text))
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Check for the Tavern Stereo helper now")
        GameTooltip:Show()
    end)
    local function clearRetryHighlight(self)
        retryLabel:SetTextColor(unpack(palette.readableAccent or palette.accent))
        hideTooltip(self)
    end
    retry:SetScript("OnLeave", clearRetryHighlight)
    retry:SetScript("OnHide", clearRetryHighlight)
    retry:SetScript("OnClick", function()
        if connectionState == "helper" or connectionState == "update" then ns.RetryConnection() end
    end)

    function frame:ApplySkin(theme)
        palette = theme or TAVERN
        background(theme)
        applyHeader(palette)
        tintTitleArt()
        styleText(artist, bodyFont, 12, palette.muted, palette.font)
        styleText(elapsedText, bodyFont, 11, palette.muted, palette.font)
        styleText(durationText, bodyFont, 11, palette.muted, palette.font)
        styleText(percentage, bodyFont, 11, palette.muted, palette.font)
        local retryTint = GameTooltip:IsOwned(retry) and palette.text or palette.readableAccent or palette.accent
        styleText(retryLabel, boldFont, 11, retryTint, palette.font)
        styleBar(track, fill, theme)
        styleBar(volumeTrack, volumeFill, theme)
        volumeKnob:SetVertexColor(unpack(palette.text))
        for _, button in ipairs({ previous, playPause, nextTrack, speaker }) do
            button.icon:SetVertexColor(unpack(palette.text))
            if theme then
                local accent = theme.accent
                button.hoverArt:SetVertexColor(accent[1], accent[2], accent[3], 0.18)
            else
                button.hoverArt:SetVertexColor(1, 1, 1, 0.09)
            end
        end
    end
    local pendingPlayback
    local pendingVolume, previewVolume, displayedVolume
    local volumeVisible = false
    local restoreVolume = DEFAULT_RESTORE_VOLUME
    local openness, equalizer, phase = 0, 0, 0
    local nextBarsAt, restingLevel = 0, nil
    local leaveDeadline = 0
    local totalHeight = 97
    local wasHovered = false
    local shownSeconds
    local lastWidth, lastHeight, lastReveal, lastFillWidth
    local artPath, artWidth, artHeight, artClip
    local layoutDirty = true
    local barHeights = { 3, 3, 3, 3 }
    local noMotion = reducedMotion()
    local inCombat = UnitAffectingCombat and UnitAffectingCombat("player") or false
    local seekEnabled, seekHovered, previewSecond
    local meterShown

    function frame:ApplyDisplaySettings()
        finishMove()
        -- A locked card cannot be dragged, so it shows no grip. Retry takes
        -- the grip's place at the header's right margin.
        local locked = position.locked == true
        grip:SetShown(not locked)
        retry:SetPoint("TOPRIGHT", locked and -11 or -32, -4)
        self:SetScale(ns.CardScale(position.cardSize))
        place()
        layoutDirty = true
    end

    local function pointerFraction(control, width)
        local left = control:GetLeft()
        if not left or width <= 0 then return end
        local cursorX = GetCursorPosition()
        return clamp((cursorX / control:GetEffectiveScale() - left) / width, 0, 1)
    end

    local function clearSeekPreview()
        seekHovered, previewSecond = false, nil
        hideTooltip(timeline)
    end

    local function refreshSeekPreview()
        local fraction = pointerFraction(timeline, timeline:GetWidth())
        if not fraction then return end
        local _, second = ns.SeekTarget(fraction, snapshot.length, snapshot.preciseTiming)
        if second == previewSecond then return end
        previewSecond = second
        GameTooltip:SetText("Seek to " .. timeText(second))
        GameTooltip:Show()
    end

    local function updateSeekEnabled()
        local enabled = not not (snapshot.ready and not status and snapshot.canSeek and (snapshot.length or 0) > 0
            and lastReveal and lastReveal >= 0.85 and not (inCombat and position.compactInCombat))
        if enabled == seekEnabled then return end
        seekEnabled = enabled
        timeline:EnableMouse(enabled)
        if not enabled then clearSeekPreview() end
    end

    timeline:SetScript("OnEnter", function()
        if not seekEnabled then return end
        seekHovered = true
        GameTooltip:SetOwner(timeline, "ANCHOR_TOP")
        refreshSeekPreview()
    end)
    timeline:SetScript("OnLeave", clearSeekPreview)
    timeline:SetScript("OnHide", clearSeekPreview)
    timeline:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" or not seekEnabled or not timeline:IsMouseOver() then return end
        local fraction = pointerFraction(timeline, timeline:GetWidth())
        if fraction and ns.RequestSeek then ns.RequestSeek(fraction) end
    end)

    local function mixerVolume()
        local level = snapshot.volume
        if snapshot.ready and not status and type(level) == "number" and level >= 0 and level <= 100
            and level == math.floor(level) then
            return level
        end
    end

    local function updateVolume()
        local actual = mixerVolume()
        local available = actual ~= nil
        if available ~= volumeVisible then
            volumeVisible = available
            volumeControls:SetShown(available)
            if not available then hideTooltip(speaker) end
        end
        if not available then
            pendingVolume, previewVolume = nil, nil
            return
        end

        if not pendingVolume and actual > 0 then restoreVolume = actual end
        local level = previewVolume or pendingVolume and pendingVolume.level or actual
        if level == displayedVolume then return end
        displayedVolume = level
        local offset = VOLUME_TRACK_WIDTH * level / 100
        volumeFill:SetWidth(math.max(0.01, offset))
        volumeFill:SetShown(level > 0)
        local margin = VOLUME_KNOB_SIZE / 2
        volumeKnob:SetPoint("CENTER", slider, "LEFT", clamp(offset, margin, VOLUME_TRACK_WIDTH - margin), 0)
        percentage:SetText(level .. "%")

        local caption = level == 0 and "Unmute Spotify" or "Mute Spotify"
        if speaker.caption ~= caption then
            speaker.caption = caption
            setGlyph(speaker.icon, level == 0 and "muted" or "speaker")
            if GameTooltip:IsOwned(speaker) then
                GameTooltip:SetText(caption)
                GameTooltip:Show()
            end
        end
    end

    local function requestVolume(level, fromSlider)
        local actual = mixerVolume()
        local previousLevel = pendingVolume and pendingVolume.level or actual
        -- Choosing the current level during a boss fight also claims that
        -- volume for after the encounter.
        local keepBossLevel = fromSlider and not pendingVolume and ns.BossDirective and ns.BossDirective() <= 100
        local id
        if actual ~= nil and (level ~= previousLevel or keepBossLevel) then
            id = ns.RequestVolume and ns.RequestVolume(level)
            if type(id) == "number" then
                if level == 0 and previousLevel > 0 then restoreVolume = previousLevel end
                pendingVolume = { id = id, level = level, expires = GetTime() + PLAYBACK_CONFIRMATION_SECONDS }
                if ns.ManualVolumeChanged then ns.ManualVolumeChanged(level) end
            end
        end
        updateVolume()
        return id
    end

    local function readVolumePointer()
        local fraction = pointerFraction(slider, VOLUME_TRACK_WIDTH)
        if fraction then return math.floor(fraction * 100 + 0.5) end
    end

    local function endVolumeDrag()
        if previewVolume == nil then return end
        local level = readVolumePointer() or previewVolume
        previewVolume = nil
        leaveDeadline = GetTime() + CLOSE_DELAY
        requestVolume(level, true)
    end

    slider:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not volumeVisible then return end
        previewVolume = readVolumePointer()
        updateVolume()
    end)
    slider:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then endVolumeDrag() end
    end)
    frame:HookScript("OnHide", function()
        if previewVolume == nil then return end
        previewVolume = nil
        updateVolume()
    end)

    local function cropArtwork(cardWidth)
        if not artPath then return end

        -- Crop the source and the region by the same amount. Resizing the
        -- region with a fixed UV rectangle would squeeze the song on hover.
        local width = math.min(METADATA_PIXELS, artWidth,
            math.floor(cardWidth - METADATA_LEFT - METADATA_RIGHT))
        if artClip == width then return end

        artClip = width
        local right = width / artWidth
        titleArt:SetWidth(width)
        titleArt:SetTexCoord(0, right, 0, TITLE_HEIGHT / artHeight)
        artistArt:SetWidth(width)
        artistArt:SetTexCoord(0, right, ARTIST_TOP / artHeight, (ARTIST_TOP + ARTIST_HEIGHT) / artHeight)
    end

    local function updateArtwork()
        local path, width, height = snapshot.artPath, snapshot.artWidth, snapshot.artHeight
        if not snapshot.ready or status or type(path) ~= "string" or path == "" or
            type(width) ~= "number" or not (width >= 1 and width <= 2048) or
            type(height) ~= "number" or not (height >= ARTIST_TOP + ARTIST_HEIGHT and height <= 2048) then
            path, width, height = nil, nil, nil
        end
        if path == artPath and width == artWidth and height == artHeight then return end

        local wasShown = artPath ~= nil
        if width ~= artWidth or height ~= artHeight then artClip = nil end
        if path ~= artPath then
            titleArt:SetTexture(path)
            artistArt:SetTexture(path)
            if path and (snapshot.whiteInk == true) ~= whiteInk then
                whiteInk = snapshot.whiteInk == true
                tintTitleArt()
            end
        end
        artPath, artWidth, artHeight = path, width, height
        cropArtwork(lastWidth or COMPACT_WIDTH)

        local shown = path ~= nil
        if shown ~= wasShown then
            titleArt:SetShown(shown)
            artistArt:SetShown(shown)
            songTitle:SetShown(not shown)
            artist:SetShown(not shown)
        end
    end

    local function updatePlaybackControl()
        local playing = snapshot.ready and not status and snapshot.playing == true
        if pendingPlayback then playing = pendingPlayback.playing end
        local caption = playing and "Pause" or "Play"
        if playPause.caption == caption then return end

        playPause.caption = caption
        setGlyph(playPause.icon, playing and "pause" or "play")
        if GameTooltip:IsOwned(playPause) then
            GameTooltip:SetText(caption)
            GameTooltip:Show()
        end
    end

    function frame:PlaybackAction(action)
        if not snapshot.ready or status then return end
        if action == "previous" then
            if snapshot.canPrevious and ns.Request then return ns.Request(1) end
            return
        elseif action == "next" then
            if snapshot.canNext and ns.Request then return ns.Request(3) end
            return
        elseif action == "mute" then
            if volumeVisible then return requestVolume(displayedVolume == 0 and restoreVolume or 0) end
            return
        end
        if action ~= "playpause" or not snapshot.canPlayPause then return end
        local command = ns.Request and ns.Request(2)
        if not command then return end

        local playing = snapshot.playing == true
        if pendingPlayback then playing = pendingPlayback.playing end
        pendingPlayback = { id = command, playing = not playing, expires = GetTime() + PLAYBACK_CONFIRMATION_SECONDS }
        updatePlaybackControl()
        return command
    end
    previous:SetScript("OnClick", function() frame:PlaybackAction("previous") end)
    playPause:SetScript("OnClick", function() frame:PlaybackAction("playpause") end)
    nextTrack:SetScript("OnClick", function() frame:PlaybackAction("next") end)
    speaker:SetScript("OnClick", function() frame:PlaybackAction("mute") end)

    local function updateLabels()
        local ready = snapshot.ready and not status
        local hasTimeline = ready and (snapshot.length or 0) > 0
        local title, byline = snapshot.title, snapshot.artist
        if not ready then
            local copy = CONNECTION_TEXT[connectionState]
            title = copy and copy[1] or (status and "Spotify unavailable" or "No active track")
            byline = copy and copy[2] or status or CONNECTION_TEXT.stopped[2]
        end
        songTitle:SetText(literal(title and title ~= "" and title or "Title unavailable"))
        artist:SetText(literal(byline))
        -- The meter stands for a loaded track. Without one, the status lines
        -- start at the card's left margin, under the brand label.
        local loaded = not not ready
        if meterShown ~= loaded then
            meterShown = loaded
            for _, bar in ipairs(bars) do bar:SetShown(loaded) end
            songTitle:SetPoint("TOPLEFT", loaded and METADATA_LEFT or INSET, -24)
            artist:SetPoint("TOPLEFT", loaded and METADATA_LEFT - DETAILS_INSET or 0, 0)
        end

        retry:SetShown(connectionState == "helper" or connectionState == "update")
        timeline:SetShown(hasTimeline)
        controls:SetShown(ready and (lastReveal or 0) >= 0.78)
        controls:SetPoint("TOPLEFT", details, "TOPLEFT", 0, hasTimeline and -45 or -22)
        controls:SetPoint("TOPRIGHT", details, "TOPRIGHT", 0, hasTimeline and -45 or -22)
        local height = hasTimeline and 141 or (ready and 117 or 72)
        if totalHeight ~= height then
            totalHeight = height
            layoutDirty = true
        end
        setEnabled(previous, ready and snapshot.canPrevious)
        setEnabled(playPause, ready and snapshot.canPlayPause)
        setEnabled(nextTrack, ready and snapshot.canNext)
        updatePlaybackControl()
        durationText:SetText(hasTimeline and timeText(snapshot.length) or "")
    end

    function frame:SetSnapshot(value, message, state)
        local nextSnapshot = value or {}
        local nextStatus = message and message ~= "" and message or nil
        local labelsChanged = status ~= nextStatus or connectionState ~= state or snapshot.ready ~= nextSnapshot.ready
            or snapshot.title ~= nextSnapshot.title or snapshot.artist ~= nextSnapshot.artist
            or snapshot.length ~= nextSnapshot.length or snapshot.playing ~= nextSnapshot.playing
            or snapshot.canPrevious ~= nextSnapshot.canPrevious
            or snapshot.canPlayPause ~= nextSnapshot.canPlayPause
            or snapshot.canNext ~= nextSnapshot.canNext
        snapshot, status, connectionState = nextSnapshot, nextStatus, state
        updateSeekEnabled()
        -- Hidden cards get snapshots for keybinds but receive no OnUpdate.
        local now = (pendingPlayback or pendingVolume) and GetTime()
        if pendingPlayback then
            local ack = snapshot.ack or 0
            local confirmed = ack > 0 and (ack - pendingPlayback.id) % 4095 <= 2047
                and snapshot.playing == pendingPlayback.playing
            if not snapshot.ready or not snapshot.canPlayPause or status or confirmed or now >= pendingPlayback.expires then
                pendingPlayback = nil
                updatePlaybackControl()
            end
        end
        if pendingVolume then
            local ack = snapshot.ack or 0
            if now >= pendingVolume.expires or (ack > 0 and (ack - pendingVolume.id) % 4095 <= 2047) then pendingVolume = nil end
        end
        if labelsChanged then updateLabels() end
        updateVolume()
        updateArtwork()
        if ns.UpdateInfoBar then ns.UpdateInfoBar(snapshot, connectionState) end
    end

    function frame:SetStatus(value, state)
        self:SetSnapshot(snapshot, value, state)
    end

    frame:RegisterEvent("CVAR_UPDATE")
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function(_, event, setting)
        if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            inCombat = event == "PLAYER_REGEN_DISABLED"
            if inCombat and position.compactInCombat then
                previewVolume = nil
                updateVolume()
                updateSeekEnabled()
            end
        elseif event ~= "CVAR_UPDATE" then
            layoutDirty = true
        elseif setting and setting:lower() == "reducedunexpectedmovement" then
            noMotion = reducedMotion()
        end
    end)
    if UIParent.HookScript then
        UIParent:HookScript("OnSizeChanged", function() layoutDirty = true end)
    end

    frame:SetScript("OnUpdate", function(self, elapsed)
        local now = GetTime()
        if pendingPlayback and now >= pendingPlayback.expires then
            pendingPlayback = nil
            updatePlaybackControl()
        end
        if pendingVolume and now >= pendingVolume.expires then
            pendingVolume = nil
            updateVolume()
        end
        if previewVolume ~= nil then
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
                endVolumeDrag()
            else
                previewVolume = readVolumePointer() or previewVolume
                updateVolume()
            end
        end
        local combatCompact = inCombat and position.compactInCombat
        local hovered = not combatCompact and not position.alwaysExpanded and self:IsMouseOver()
        if wasHovered and not hovered then leaveDeadline = now + CLOSE_DELAY end
        wasHovered = hovered

        local expand = position.alwaysExpanded or hovered or previewVolume ~= nil or now < leaveDeadline
        local open = expand and not combatCompact and 1 or 0
        if not self.moving and (openness ~= open or layoutDirty) then
            openness = noMotion and open or approach(openness, open, elapsed / HOVER_SECONDS)
            local reveal = openness * openness * (3 - 2 * openness)
            local width = COMPACT_WIDTH + (EXPANDED_WIDTH - COMPACT_WIDTH) * reveal
            local height = COMPACT_HEIGHT + (totalHeight - COMPACT_HEIGHT) * reveal
            if layoutDirty or width ~= lastWidth or height ~= lastHeight then
                self:SetSize(width, height)
                place()
                details:SetHeight(math.max(1, height - 52))
                cropArtwork(width)
                lastWidth, lastHeight = width, height
                layoutDirty = false
            end
            if reveal ~= lastReveal then
                local clickable = reveal >= 0.85
                details:SetAlpha(reveal)
                details:SetShown(reveal > 0)
                controls:SetShown(snapshot.ready and not status and reveal >= 0.78)
                previous:EnableMouse(clickable)
                playPause:EnableMouse(clickable)
                nextTrack:EnableMouse(clickable)
                speaker:EnableMouse(clickable)
                slider:EnableMouse(clickable)
                lastReveal = reveal
                updateSeekEnabled()
            end
        end

        local playing = snapshot.ready and not status and snapshot.playing
        local level = playing and 1 or 0
        local drawBars
        if equalizer > 0 or level > 0 then
            phase = phase + elapsed
            if noMotion then
                drawBars = restingLevel ~= level
                equalizer, restingLevel = level, level
            else
                -- Preserve phase even between drawings on high-refresh displays.
                equalizer = approach(equalizer, level, elapsed / 0.30)
                drawBars = now + 0.000001 >= nextBarsAt or equalizer == 0
                restingLevel = nil
            end
        end
        if drawBars then
            -- Advance the deadline from the previous sample so a 61 Hz
            -- display does not fall to 30 Hz when it narrowly misses a tick.
            if now - nextBarsAt >= BAR_INTERVAL then nextBarsAt = now end
            nextBarsAt = nextBarsAt + BAR_INTERVAL
            for index, bar in ipairs(bars) do
                local height = playbackBarHeight(index, phase, equalizer, noMotion)
                if height ~= barHeights[index] then
                    bar:SetHeight(height)
                    barHeights[index] = height
                end
            end
        end

        if openness > 0 and snapshot.ready and not status and (snapshot.length or 0) > 0 then
            if seekHovered and GameTooltip:IsOwned(timeline) then refreshSeekPreview() end
            local delta = playing and math.max(0, now - (snapshot.receivedAt or now)) or 0
            local seconds = clamp((snapshot.position or 0) + delta, 0, snapshot.length)
            local trackWidth = lastWidth - 2 * DETAILS_INSET
            local width = math.max(0.01, trackWidth * seconds / snapshot.length)
            if width ~= lastFillWidth and (not lastFillWidth or not playing or seconds == snapshot.length
                or math.abs(width - lastFillWidth) >= 0.25) then
                fill:SetWidth(width)
                lastFillWidth = width
            end
            local whole = math.floor(seconds)
            if whole ~= shownSeconds then
                elapsedText:SetText(timeText(seconds))
                shownSeconds = whole
            end
        end
    end)

    updateLabels()
    frame:ApplyDisplaySettings()
    frame:SetShown(not position.hidden)
    SLASH_MYMUSIC1 = "/tavernstereo"
    SLASH_MYMUSIC2 = "/mymusic"
    SlashCmdList.MYMUSIC = function(input)
        if input and input:lower():match("^%s*settings%s*$") and ns.OpenSettings then
            ns.OpenSettings()
        else
            frame:SetCardVisible(not frame:IsShown())
        end
    end
    return frame
end
