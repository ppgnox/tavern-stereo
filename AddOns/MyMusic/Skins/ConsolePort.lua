local _, ns = ...

local observedDB
local function colorsChanged()
    ns.RefreshUISkin("consoleport")
end

-- ConsolePort stores its radial-menu colors as eight-digit AARRGGBB strings.
local function radialColor(hex)
    if type(hex) ~= "string" or #hex ~= 8 or not hex:match("^%x+$") then return end
    return {
        tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255,
        tonumber(hex:sub(7, 8), 16) / 255,
        tonumber(hex:sub(1, 2), 16) / 255,
    }
end

local function readTheme()
    if not ConsolePort or type(ConsolePort.GetData) ~= "function" then return end
    local db = ConsolePort:GetData()
    if not db or type(db.RegisterCallbacks) ~= "function" then return end
    if db ~= observedDB then
        db:RegisterCallbacks(colorsChanged, ns, "OnDataLoaded", "Settings/radialNormalColor",
            "Settings/radialAccentColor", "Settings/radialHiliteColor")
        observedDB = db
    end
    local background = radialColor(db("radialNormalColor"))
    local accent = radialColor(db("radialAccentColor"))
    local border = radialColor(db("radialHiliteColor"))
    if background or accent or border then
        return { background = background, accent = accent, border = border }
    end
end

ns.DefineUISkin("consoleport", "ConsolePort", "ConsolePort", {
    background = { 0.065, 0.075, 0.145, 0.95 },
    border = { 0.38, 0.42, 0.58 },
    accent = { 0.71, 0.76, 1 },
}, readTheme)
