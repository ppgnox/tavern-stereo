local _, ns = ...

local hookedUI, hookedFont

local function refresh()
    ns.RefreshUISkin("spartanui")
end

local function readTheme()
    local sui = _G.SUI
    local style = sui and sui.UI and sui.UI.Style
    if not (sui and sui.DB and style and type(style.GetAccent) == "function") then return end

    local r, g, b = style:GetAccent()
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return end
    local theme = { accent = { r, g, b } }
    local fonts = sui.Font
    if fonts and type(fonts.GetFont) == "function" then
        theme.font = fonts:GetFont()
        if fonts ~= hookedFont and type(fonts.Refresh) == "function" then
            hookedFont = fonts
            hooksecurefunc(fonts, "Refresh", function(_, module)
                -- An unscoped refresh also visits every module recursively.
                if module == nil then refresh() end
            end)
        end
    end
    local media = sui.Lib and sui.Lib.LSM
    if media and type(media.Fetch) == "function" then
        theme.statusbar = media:Fetch("statusbar", "SpartanUI Default", true)
    end
    local ui = _G.LibAT and _G.LibAT.UI
    if ui and ui ~= hookedUI and type(ui.NotifyAccentChanged) == "function" then
        hookedUI = ui
        hooksecurefunc(ui, "NotifyAccentChanged", refresh)
    end
    return theme
end

ns.DefineUISkin("spartanui", "SpartanUI", "SpartanUI", {
    background = { 0.088, 0.085, 0.095, 0.96 },
    border = { 0.36, 0.34, 0.37 },
    -- Brighten SpartanUI's signature red for the card's small labels.
    accent = { 0.97, 0.32, 0.30 },
}, readTheme)
