local addonName, ns = ...

local skinAPI, registered

local function refresh()
    ns.RefreshUISkin("ellesmereui")
end

local function readTheme()
    if not registered then
        local eui = _G.EllesmereUI
        if not eui or type(eui.RegisterSkin) ~= "function" then return end
        -- EUI can call back immediately if the player is already logged in.
        registered = true
        eui.RegisterSkin(addonName, function(api)
            skinAPI = api
            api.OnLooksChanged(refresh)
            refresh()
        end)
    end

    if not skinAPI or not skinAPI.IsEnabled() then return end
    return {
        background = { skinAPI.GetPanelColor() },
        accent = { skinAPI.GetAccentColor() },
        font = skinAPI.GetFont(),
    }
end

ns.DefineUISkin("ellesmereui", "EllesmereUI", "EllesmereUIBlizzardSkin", {
    background = { 0.085, 0.078, 0.075, 0.96 },
    border = { 0.32, 0.23, 0.17 },
    accent = { 0.86, 0.65, 0.49 },
}, readTheme)
