local _, ns = ...

local hookedWindow, hookedBuilder
local function refresh()
    ns.RefreshUISkin("gw2")
end

local function watchSettings(gw)
    local window = _G.GwSettingsWindow
    if window and type(window.HookScript) == "function" then
        if hookedWindow ~= window then
            window:HookScript("OnHide", refresh)
            hookedWindow = window
        end
    elseif hookedBuilder ~= gw and type(gw.BuildSettingsWindow) == "function" then
        hooksecurefunc(gw, "BuildSettingsWindow", refresh)
        hookedBuilder = gw
    end
end

local function readTheme()
    local gw = _G.GW2_ADDON
    if type(gw) ~= "table" or type(gw.Colors) ~= "table" or not gw.Colors.Accent then return end
    watchSettings(gw)

    local colors = gw.Colors
    local panels = colors.SkinColors or {}
    local theme = {
        accent = colors.Accent,
        brand = colors.AccentLight,
        border = panels.HeaderBorder,
        muted = panels.SubText,
        text = colors.TextColors and colors.TextColors.LightHeader,
    }
    local settings = gw.settings
    if settings and settings.fonts and type(gw.GetFontFamilies) == "function" then
        local normal = gw.GetFontFamilies()
        -- GW2 UI returns an empty font path for the Blizzard font preset.
        theme.font = normal == "" and STANDARD_TEXT_FONT or normal
    end
    local target = settings and settings.unitframes and settings.unitframes.target
    local texture = target and target.healthBarTexture
    local media = gw.Libs and gw.Libs.LSM
    if type(texture) == "string" and texture ~= "" and media and type(media.Fetch) == "function" then
        theme.statusbar = media:Fetch("statusbar", texture, true)
    end
    return theme
end

ns.DefineUISkin("gw2", "GW2 UI", "GW2_UI", {
    background = { 0.12, 0.075, 0.07, 0.95 },
    border = { 0.48, 0.34, 0.24 },
    accent = { 0.86, 0.59, 0.34 },
    text = { 1, 0.94, 0.82 },
    muted = { 0.80, 0.74, 0.68 },
}, readTheme)
