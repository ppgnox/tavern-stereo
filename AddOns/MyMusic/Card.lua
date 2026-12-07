local addonName, ns = ...

local rootPath = "Interface\\AddOns\\" .. addonName .. "\\"
local mediaPath = rootPath .. "Media\\"
local boldFont = rootPath .. "Fonts\\Barlow-Bold.ttf"
local bodyFont = rootPath .. "Fonts\\Barlow-Medium.ttf"

local COMPACT_WIDTH, EXPANDED_WIDTH = 236, 300
local COMPACT_HEIGHT = 54
local METADATA_LEFT, METADATA_RIGHT = 40, 14
local METADATA_PIXELS = 256
local TITLE_HEIGHT, ARTIST_TOP, ARTIST_HEIGHT = 20, 24, 16
local HOVER_SECONDS, CLOSE_DELAY = 0.18, 0.25
local PLAYBACK_CONFIRMATION_SECONDS = 3
local VOLUME_TRACK_WIDTH, VOLUME_KNOB_SIZE = 72, 9
local DEFAULT_RESTORE_VOLUME = 50
local INSET = 14
local PANEL = { 23 / 255, 19 / 255, 33 / 255, 240 / 255 }
local BORDER = { 158 / 255, 133 / 255, 87 / 255, 191 / 255 }
local GOLD = { 224 / 255, 199 / 255, 133 / 255 }
local PAPER = { 245 / 255, 237 / 255, 219 / 255 }
local MUTED = { 158 / 255, 153 / 255, 171 / 255 }
local SPOTIFY = { 120 / 255, 189 / 255, 140 / 255 }
local RESTING_BARS = { 0.72, 0.35, 0.93, 0.48 }
local GLYPHS = { previous = 0, play = 1, pause = 2, next = 3, grip = 4, speaker = 5, muted = 6 }

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function approach(current, target, amount)
    if current < target then
        return math.min(target, current + amount)
    end
    return math.max(target, current - amount)
end

local function literal(text)
    return (tostring(text or ""):gsub("[%c]", " "):gsub("|", "||"))
end

local function makeText(parent, font, size, tint)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if not label:SetFont(font, size) then
        local gameFont = GameFontNormal:GetFont()
        label:SetFont(gameFont, size)
    end
    label:SetTextColor(unpack(tint))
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
    rectangle(parent, "BACKGROUND", PANEL, "TOPLEFT", "BOTTOMRIGHT", radius, -radius, -radius, radius)
    rectangle(parent, "BACKGROUND", PANEL, "TOPLEFT", "TOPRIGHT", radius, -1, -radius, -radius)
    rectangle(parent, "BACKGROUND", PANEL, "BOTTOMLEFT", "BOTTOMRIGHT", radius, radius, -radius, 1)
    rectangle(parent, "BACKGROUND", PANEL, "TOPLEFT", "BOTTOMLEFT", 1, -radius, radius, radius)
    rectangle(parent, "BACKGROUND", PANEL, "TOPRIGHT", "BOTTOMRIGHT", -radius, -radius, -1, radius)
    rectangle(parent, "BACKGROUND", BORDER, "TOPLEFT", "TOPRIGHT", radius, 0, -radius, -1)
    rectangle(parent, "BACKGROUND", BORDER, "BOTTOMLEFT", "BOTTOMRIGHT", radius, 1, -radius, 0)
    rectangle(parent, "BACKGROUND", BORDER, "TOPLEFT", "BOTTOMLEFT", 0, -radius, 1, radius)
    rectangle(parent, "BACKGROUND", BORDER, "TOPRIGHT", "BOTTOMRIGHT", -1, -radius, 0, radius)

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

local function makeButton(parent, action, glyphName, tooltip, width)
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

    button.icon = makeGlyph(button, "ARTWORK", glyphName, 21, 21, PAPER)
    button.icon:SetPoint("CENTER", 0, 0)
    if action then
        button:SetScript("OnClick", function()
            if ns.Request then ns.Request(action) end
        end)
    end
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.caption)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", hideTooltip)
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

local function timeText(seconds)
    seconds = math.floor(seconds)
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function reducedMotion()
    local read = C_CVar and C_CVar.GetCVarBool or GetCVarBool
    if not read then return false end
    local ok, enabled = pcall(read, "reducedUnexpectedMovement")
    return ok and enabled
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
    addBackground(frame)

    local function travel()
        return math.max(0, UIParent:GetWidth() - frame:GetWidth() - 2 * INSET),
            math.max(0, UIParent:GetHeight() - frame:GetHeight() - 2 * INSET)
    end

    local function place()
        local travelX, travelY = travel()
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
            INSET + travelX * position.x, INSET + travelY * position.y)
    end

    place()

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
        local travelX, travelY = travel()
        if frame:GetLeft() and frame:GetBottom() then
            local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
            local viewLeft, viewBottom = UIParent:GetLeft() or 0, UIParent:GetBottom() or 0
            position.x = travelX > 0 and clamp((frame:GetLeft() * ratio - viewLeft - INSET) / travelX, 0, 1) or position.x
            position.y = travelY > 0 and clamp((frame:GetBottom() * ratio - viewBottom - INSET) / travelY, 0, 1) or position.y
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
    local titleArt = header:CreateTexture(nil, "OVERLAY")
    titleArt:SetPoint("TOPLEFT", METADATA_LEFT, -23)
    titleArt:SetHeight(TITLE_HEIGHT)
    titleArt:Hide()

    local details = CreateFrame("Frame", nil, frame)
    details:SetPoint("TOPLEFT", 14, -42)
    details:SetPoint("TOPRIGHT", -14, -42)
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

    local timeline = CreateFrame("Frame", nil, details)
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
    local previous = makeButton(controls, 1, "previous", "Previous track", 30)
    previous:SetPoint("TOPLEFT")
    local playPause = makeButton(controls, 2, "play", "Play", 36)
    playPause:SetPoint("LEFT", previous, "RIGHT", 3, 0)
    local nextTrack = makeButton(controls, 3, "next", "Next track", 30)
    nextTrack:SetPoint("LEFT", playPause, "RIGHT", 3, 0)

    local volumeControls = CreateFrame("Frame", nil, controls)
    volumeControls:SetPoint("RIGHT", 0, 0)
    volumeControls:SetSize(138, 36)
    volumeControls:Hide()
    local speaker = makeButton(volumeControls, nil, "speaker", "Mute Spotify", 28)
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
    local status = "Start the Tavern Stereo helper"
    local pendingPlayback
    local pendingVolume, previewVolume, displayedVolume
    local volumeVisible = false
    local restoreVolume = DEFAULT_RESTORE_VOLUME
    local openness, equalizer, phase = 0, 0, 0
    local leaveDeadline = 0
    local totalHeight = 97
    local wasHovered = false
    local shownSeconds
    local lastWidth, lastHeight, lastReveal, lastFillWidth
    local artPath, artWidth, artHeight, artClip
    local layoutDirty = true
    local barHeights = { 3, 3, 3, 3 }
    local noMotion = reducedMotion()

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

    local function requestVolume(level)
        local actual = mixerVolume()
        local previousLevel = pendingVolume and pendingVolume.level or actual
        if actual ~= nil and level ~= previousLevel then
            local id = ns.RequestVolume and ns.RequestVolume(level)
            if type(id) == "number" then
                if level == 0 and previousLevel > 0 then restoreVolume = previousLevel end
                pendingVolume = { id = id, level = level, expires = GetTime() + PLAYBACK_CONFIRMATION_SECONDS }
            end
        end
        updateVolume()
    end

    local function readVolumePointer()
        local left = slider:GetLeft()
        if not left then return end
        local cursorX = GetCursorPosition()
        local fraction = (cursorX / slider:GetEffectiveScale() - left) / VOLUME_TRACK_WIDTH
        return math.floor(clamp(fraction, 0, 1) * 100 + 0.5)
    end

    local function endVolumeDrag()
        if previewVolume == nil then return end
        local level = readVolumePointer() or previewVolume
        previewVolume = nil
        leaveDeadline = GetTime() + CLOSE_DELAY
        requestVolume(level)
    end

    slider:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not volumeVisible then return end
        previewVolume = readVolumePointer()
        updateVolume()
    end)
    slider:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then endVolumeDrag() end
    end)
    speaker:SetScript("OnClick", function()
        if not volumeVisible then return end
        requestVolume(displayedVolume == 0 and restoreVolume or 0)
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

    playPause:SetScript("OnClick", function()
        local command = ns.Request and ns.Request(2)
        if not command then return end

        local playing = snapshot.playing == true
        if pendingPlayback then playing = pendingPlayback.playing end
        pendingPlayback = { id = command, playing = not playing, expires = GetTime() + PLAYBACK_CONFIRMATION_SECONDS }
        updatePlaybackControl()
    end)

    local function updateLabels()
        local ready = snapshot.ready and not status
        local hasTimeline = ready and (snapshot.length or 0) > 0
        local title = snapshot.title
        if not ready or not title or title == "" then
            title = status and "Spotify Desktop" or "Nothing playing"
        end
        songTitle:SetText(literal(title))
        local byline = status or snapshot.artist
        if not ready and not status then byline = "Start a track in Spotify Desktop" end
        artist:SetText(literal(byline))

        timeline:SetShown(hasTimeline)
        controls:SetPoint("TOPLEFT", details, "TOPLEFT", 0, hasTimeline and -45 or -22)
        controls:SetPoint("TOPRIGHT", details, "TOPRIGHT", 0, hasTimeline and -45 or -22)
        totalHeight = hasTimeline and 141 or 117
        setEnabled(previous, ready and snapshot.canPrevious)
        setEnabled(playPause, ready and snapshot.canPlayPause)
        setEnabled(nextTrack, ready and snapshot.canNext)
        updatePlaybackControl()
        durationText:SetText(hasTimeline and timeText(snapshot.length) or "")
    end

    function frame:SetSnapshot(value, message)
        local nextSnapshot = value or {}
        local nextStatus = message and message ~= "" and message or nil
        local labelsChanged = status ~= nextStatus or snapshot.ready ~= nextSnapshot.ready
            or snapshot.title ~= nextSnapshot.title or snapshot.artist ~= nextSnapshot.artist
            or snapshot.length ~= nextSnapshot.length or snapshot.playing ~= nextSnapshot.playing
            or snapshot.canPrevious ~= nextSnapshot.canPrevious
            or snapshot.canPlayPause ~= nextSnapshot.canPlayPause
            or snapshot.canNext ~= nextSnapshot.canNext
        snapshot, status = nextSnapshot, nextStatus
        if pendingPlayback then
            local ack = snapshot.ack or 0
            local confirmed = ack > 0 and (ack - pendingPlayback.id) % 4095 <= 2047
                and snapshot.playing == pendingPlayback.playing
            if not snapshot.ready or not snapshot.canPlayPause or status or confirmed then
                pendingPlayback = nil
                updatePlaybackControl()
            end
        end
        if pendingVolume then
            local ack = snapshot.ack or 0
            if ack > 0 and (ack - pendingVolume.id) % 4095 <= 2047 then pendingVolume = nil end
        end
        if labelsChanged then updateLabels() end
        updateVolume()
        updateArtwork()
    end

    function frame:SetStatus(value)
        self:SetSnapshot(snapshot, value)
    end

    frame:RegisterEvent("CVAR_UPDATE")
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:SetScript("OnEvent", function(_, event, setting)
        if event ~= "CVAR_UPDATE" then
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
        local hovered = self:IsMouseOver()
        if wasHovered and not hovered then leaveDeadline = now + CLOSE_DELAY end
        wasHovered = hovered

        if not self.moving then
            local open = (hovered or previewVolume ~= nil or now < leaveDeadline) and 1 or 0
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
                controls:SetShown(reveal >= 0.78)
                previous:EnableMouse(clickable)
                playPause:EnableMouse(clickable)
                nextTrack:EnableMouse(clickable)
                speaker:EnableMouse(clickable)
                slider:EnableMouse(clickable)
                lastReveal = reveal
            end
        end

        local playing = snapshot.ready and not status and snapshot.playing
        local level = playing and 1 or 0
        if equalizer > 0 or level > 0 then
            phase = phase + elapsed
            equalizer = noMotion and level or approach(equalizer, level, elapsed / 0.30)
            for index, bar in ipairs(bars) do
                local i = index - 1
                local bounce = noMotion and RESTING_BARS[index]
                    or 0.5 + 0.32 * math.sin(phase * (5.1 + i * 1.7) + i * 1.3)
                        + 0.22 * math.sin(phase * (8.3 - i * 1.1) + i * 2.1)
                local height = 3 + 9 * clamp(bounce, 0, 1) * equalizer
                if height ~= barHeights[index] then
                    bar:SetHeight(height)
                    barHeights[index] = height
                end
            end
        end

        if openness > 0 and timeline:IsShown() then
            local delta = playing and math.max(0, now - (snapshot.receivedAt or now)) or 0
            local seconds = clamp((snapshot.position or 0) + delta, 0, snapshot.length)
            local width = math.max(0.01, timeline:GetWidth() * seconds / snapshot.length)
            if width ~= lastFillWidth then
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
