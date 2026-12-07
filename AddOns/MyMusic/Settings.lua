local _, ns = ...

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
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Tavern Stereo")

    local function checkbox(label, y, apply)
        local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        box:SetPoint("TOPLEFT", 14, y)
        local text = box:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetPoint("LEFT", box, "RIGHT", 2, 0)
        text:SetText(label)
        box:SetHitRectInsets(0, -text:GetStringWidth() - 4, 0, 0)
        box:SetScript("OnClick", function(self) apply(self:GetChecked() == true) end)
        return box
    end

    local showCard = checkbox("Show music card", -54, function(checked) card:SetCardVisible(checked) end)
    local showMinimap = checkbox("Show minimap icon", -86, function(checked)
        db.hideMinimap = not checked
        if minimap then minimap:SetShown(checked) end
    end)
    local lock = checkbox("Lock card position", -118, function(checked) db.locked = checked end)
    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetPoint("TOPLEFT", 16, -162)
    reset:SetSize(150, 24)
    reset:SetText("Reset Card Position")
    reset:SetScript("OnClick", function() card:ResetCardPosition() end)

    local function refresh()
        showCard:SetChecked(card:IsShown())
        showMinimap:SetChecked(db.hideMinimap ~= true)
        lock:SetChecked(db.locked == true)
    end

    panel:SetScript("OnShow", refresh)
    card:HookScript("OnShow", refresh)
    card:HookScript("OnHide", refresh)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "Tavern Stereo")
    Settings.RegisterAddOnCategory(category)
    function ns.OpenSettings()
        Settings.OpenToCategory(category:GetID())
    end
end
