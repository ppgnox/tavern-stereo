local _, ns = ...

BINDING_HEADER_TAVERNSTEREO = "Tavern Stereo"
BINDING_NAME_TAVERNSTEREO_PLAYPAUSE = "Play / pause Spotify"
BINDING_NAME_TAVERNSTEREO_PREVIOUS = "Previous track"
BINDING_NAME_TAVERNSTEREO_NEXT = "Next track"
BINDING_NAME_TAVERNSTEREO_MUTE = "Mute / unmute Spotify"

function TavernStereo_RunBinding(action)
    if ns.RunBinding then ns.RunBinding(action) end
end

local function createMinimapButton(card, db)
    local minimap = Minimap
    if not minimap then return end

    local saved = db.minimapAngle
    local angle = type(saved) == "number" and saved >= 0 and saved < 360 and saved or 188
    local button = CreateFrame("Button", "TavernStereoMinimapButton", minimap)
    button:SetSize(31, 31)
    button:SetFrameLevel(minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(24, 24)
    background:SetPoint("CENTER")
    ns.CreateMinimapGlyph(button)
    local rim = button:CreateTexture(nil, "OVERLAY")
    rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    rim:SetSize(50, 50)
    rim:SetPoint("TOPLEFT")

    local function place()
        if button:GetParent() ~= minimap then return end
        local direction = math.rad(angle)
        local x, y = math.cos(direction), math.sin(direction)
        if GetMinimapShape and GetMinimapShape() == "SQUARE" then
            local edge = math.max(math.abs(x), math.abs(y))
            x, y = x / edge, y / edge
        end
        button:ClearAllPoints()
        button:SetPoint("CENTER", minimap, "CENTER",
            x * (minimap:GetWidth() / 2 + 6), y * (minimap:GetHeight() / 2 + 6))
    end

    local function hideTooltip()
        if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end

    local dragging
    local function dragToCursor()
        local centerX, centerY = minimap:GetCenter()
        local scale = minimap:GetEffectiveScale()
        if not centerX or not centerY or scale <= 0 then return end
        local cursorX, cursorY = GetCursorPosition()
        angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
        place()
    end

    local function finishDrag()
        if not dragging then return end
        dragging = nil
        db.minimapAngle = angle
        button:SetScript("OnUpdate", nil)
        button:UnlockHighlight()
    end

    button:SetScript("OnClick", function(_, mouseButton)
        hideTooltip()
        if mouseButton == "RightButton" then
            ns.OpenSettings()
        else
            card:SetCardVisible(not card:IsShown())
        end
    end)
    button:SetScript("OnEnter", function(self)
        if dragging or not GameTooltip or GameTooltip:IsForbidden() then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Tavern Stereo")
        GameTooltip:AddLine("Left-click to show or hide the card.", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-click for settings. Drag to move.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnDragStart", function(self)
        if self:GetParent() ~= minimap then return end
        dragging = true
        hideTooltip()
        self:LockHighlight()
        self:SetScript("OnUpdate", dragToCursor)
    end)
    button:SetScript("OnDragStop", function()
        if dragging then dragToCursor() end
        finishDrag()
    end)
    button:SetScript("OnHide", function()
        finishDrag()
        hideTooltip()
    end)
    button:SetScript("OnShow", place)
    minimap:HookScript("OnSizeChanged", place)
    place()
    button:SetShown(db.hideMinimap ~= true)
    return button
end

function ns.CreateSettings(card, db)
    local minimap = createMinimapButton(card, db)
    local panel = CreateFrame("Frame")
    local function label(caption, font, x, y)
        local text = panel:CreateFontString(nil, "ARTWORK", font)
        text:SetPoint("TOPLEFT", x, y)
        text:SetText(caption)
        return text
    end
    label("Tavern Stereo", "GameFontNormalHuge", 16, -14)

    local function checkbox(caption, x, y, apply, radio)
        local template = radio and "UIRadioButtonTemplate" or "UICheckButtonTemplate"
        local box = CreateFrame("CheckButton", nil, panel, template)
        box:SetPoint("TOPLEFT", x, y)
        local text = box:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetPoint("LEFT", box, "RIGHT", 2, 0)
        text:SetText(caption)
        box:SetHitRectInsets(0, -text:GetStringWidth() - 4, 0, 0)
        box:SetScript("OnClick", function(self) apply(self:GetChecked() == true) end)
        return box
    end

    local showCard = checkbox("Show music card", 14, -48, function(checked) card:SetCardVisible(checked) end)
    local showMinimap = checkbox("Show minimap icon", 200, -48, function(checked)
        db.hideMinimap = not checked
        if minimap then minimap:SetShown(checked) end
    end)
    local lock = checkbox("Lock card position", 14, -79, function(checked)
        db.locked = checked
        card:ApplyDisplaySettings()
    end)
    local refresh

    label("Card size", "GameFontNormal", 18, -126)
    local sizeButtons = {}
    for index, caption in ipairs({ "Small", "Standard", "Large" }) do
        local size = caption:lower()
        sizeButtons[size] = checkbox(caption, 100 + (index - 1) * 88, -125, function()
            db.cardSize = size
            card:ApplyDisplaySettings()
            refresh()
        end, true)
    end
    local preview = ns.CreateSizePreview(panel)
    -- Anchor a fixed parent so the scaled preview retains the same origin.
    -- Place it before the skin is applied so its text has a laid-out width.
    local previewAnchor = CreateFrame("Frame", nil, panel)
    previewAnchor:SetSize(1, 1)
    previewAnchor:SetPoint("TOPLEFT", 18, -181)
    preview:SetPoint("TOPLEFT", previewAnchor)
    if ns.BindSkinFrame then ns.BindSkinFrame(preview) end
    if ns.GetSkinOptions then
        label("Card skin", "GameFontNormal", 18, -155)
        local skins = CreateFrame("DropdownButton", "TavernStereoSkinDropdown", panel, "WowStyle1DropdownTemplate")
        skins:SetPoint("TOPLEFT", 100, -148)
        skins:SetWidth(252)
        local function selected(id) return id == ns.GetSelectedSkin() end
        local function choose(id) ns.SelectSkin(id) end
        skins:SetupMenu(function(_, menu)
            for _, option in ipairs(ns.GetSkinOptions()) do
                menu:CreateRadio(option.name, selected, choose, option.id)
            end
        end)
        skins:SetTooltip(function(tooltip)
            GameTooltip_SetTitle(tooltip, "Card skin")
            GameTooltip_AddNormalLine(tooltip, "Styles work on their own. When a supported UI shares its settings, its skin uses those colors or media.", true)
        end)
        function ns.RefreshSkinSettings()
            local active = ns.GetSelectedSkin()
            for _, option in ipairs(ns.GetSkinOptions()) do
                if option.id == active then
                    local name = option.name
                    if db.skin and active ~= db.skin then name = name .. " (saved skin missing)" end
                    skins:OverrideText(name)
                    break
                end
            end
            if skins:IsMenuOpen() then skins:GenerateMenu() end
        end
        ns.RefreshSkinSettings()
    end
    local expanded = checkbox("Keep playback controls open", 14, -252, function(checked)
        db.alwaysExpanded = checked
        card:ApplyDisplaySettings()
    end)
    local combat = checkbox("Hide playback controls in combat", 14, -282, function(checked)
        db.compactInCombat = checked
        card:ApplyDisplaySettings()
    end)

    label("Boss encounters", "GameFontNormal", 18, -322)
    local boss = checkbox("Lower Spotify volume during boss fights", 14, -338, function(checked)
        db.bossVolumeEnabled = checked
        refresh()
        ns.BossSettingsChanged()
    end)
    local levelLabel = label("", "GameFontHighlight", 38, -381)
    local slider = CreateFrame("Slider", nil, panel, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", 161, -377)
    slider:SetSize(195, 20)
    slider:SetMinMaxValues(0, 100)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    -- This label includes the current value and unit.
    if slider.Low then slider.Low:SetText("") end
    if slider.High then slider.High:SetText("") end
    if slider.Text then slider.Text:SetText("") end

    local refreshing, dragging, pendingLevel
    local function finishVolume()
        dragging = false
        local level = pendingLevel
        pendingLevel = nil
        if level ~= nil and level ~= (tonumber(db.bossVolume) or 25) then
            db.bossVolume = level
            ns.BossSettingsChanged()
        end
    end
    slider:SetScript("OnMouseDown", function() dragging = true end)
    slider:SetScript("OnMouseUp", finishVolume)
    panel:SetScript("OnHide", finishVolume)
    slider:SetScript("OnValueChanged", function(_, value)
        local level = math.floor(value + 0.5)
        levelLabel:SetText("Volume cap: " .. level .. "%")
        if refreshing or not db.bossVolumeEnabled then return end
        pendingLevel = level
        if not dragging then finishVolume() end
    end)

    label("Set playback shortcuts in Key Bindings > AddOns > Tavern Stereo.",
        "GameFontHighlightSmall", 18, -414)

    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetPoint("TOPLEFT", 200, -83)
    reset:SetSize(150, 24)
    reset:SetText("Reset Card Position")
    reset:SetScript("OnClick", function() card:ResetCardPosition() end)

    refresh = function()
        showCard:SetChecked(card:IsShown())
        showMinimap:SetChecked(db.hideMinimap ~= true)
        lock:SetChecked(db.locked == true)
        local size = sizeButtons[db.cardSize] and db.cardSize or "standard"
        for name, button in pairs(sizeButtons) do button:SetChecked(name == size) end
        preview:SetScale(ns.CardScale(size))
        expanded:SetChecked(db.alwaysExpanded == true)
        combat:SetChecked(db.compactInCombat == true)
        local enabled = db.bossVolumeEnabled == true
        boss:SetChecked(enabled)
        local level = pendingLevel or tonumber(db.bossVolume) or 25
        level = math.max(0, math.min(100, math.floor(level + 0.5)))
        refreshing = true
        slider:SetValue(level)
        refreshing = false
        slider:SetEnabled(enabled)
        slider:SetAlpha(enabled and 1 or 0.5)
        levelLabel:SetText("Volume cap: " .. level .. "%")
        levelLabel:SetAlpha(enabled and 1 or 0.5)
    end

    panel:SetScript("OnShow", function()
        if ns.RefreshUISkins then ns.RefreshUISkins() end
        refresh()
    end)
    card:HookScript("OnShow", function() showCard:SetChecked(true) end)
    card:HookScript("OnHide", function() showCard:SetChecked(false) end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "Tavern Stereo")
    Settings.RegisterAddOnCategory(category)
    function ns.OpenSettings()
        Settings.OpenToCategory(category:GetID())
    end
end
