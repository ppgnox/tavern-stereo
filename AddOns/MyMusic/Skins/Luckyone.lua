local _, ns = ...

local hookedEngine
local function readTheme()
    local engine = ElvUI and ElvUI[1]
    if engine and engine ~= hookedEngine and type(engine.UpdateMedia) == "function" then
        hooksecurefunc(engine, "UpdateMedia", function() ns.RefreshUISkin("luckyone") end)
        hookedEngine = engine
    end

    -- LuckyoneUI's GetActiveLayout recognizes these two profile families.
    local db = engine and engine.data
    local name = db and type(db.GetCurrentProfile) == "function" and db:GetCurrentProfile()
    local media = engine and engine.media
    if media and type(name) == "string" and (name:find("Luckyone Main", 1, true) or name:find("Luckyone Healing", 1, true)) then
        return {
            background = media.backdropfadecolor or media.backdropcolor,
            border = media.bordercolor, accent = media.rgbvaluecolor,
            font = media.normFont, statusbar = media.normTex,
        }
    end

    -- In standalone mode LuckyoneUI registers Expressway with SharedMedia.
    local shared = LibStub and LibStub("LibSharedMedia-3.0", true)
    if shared then
        local font = shared:Fetch("font", "Expressway", true)
        if font then return { font = font } end
    end
end

ns.DefineUISkin("luckyone", "LuckyoneUI", "LuckyoneUI", {
    background = { 0.06, 0.07, 0.065, 0.96 },
    border = { 0.20, 0.25, 0.20 },
    accent = { 0.42, 0.88, 0.28 },
}, readTheme)
