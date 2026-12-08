local _, ns = ...

local skins = { tavern = { name = "Tavern Stereo" } }
local frames = {}
local providers, byFolder = {}, {}

function ns.GetSelectedSkin()
    local id = type(MyMusicDB) == "table" and MyMusicDB.skin
    return skins[id] and id or "tavern"
end

function ns.GetSkinOptions()
    local options = {}
    for id, entry in pairs(skins) do
        if id ~= "tavern" then options[#options + 1] = { id = id, name = entry.name } end
    end
    table.sort(options, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    table.insert(options, 1, { id = "tavern", name = skins.tavern.name })
    return options
end

function ns.BindSkinFrame(frame)
    frames[frame] = true
    local theme = skins[ns.GetSelectedSkin()].theme
    if theme then frame:ApplySkin(theme) end
end

local function applySelection()
    local theme = skins[ns.GetSelectedSkin()].theme
    for frame in pairs(frames) do frame:ApplySkin(theme) end
end

function ns.SelectSkin(id)
    if not skins[id] or not MyMusicDB then return false end
    local previous = ns.GetSelectedSkin()
    MyMusicDB.skin = id ~= "tavern" and id or nil
    if previous ~= id then applySelection() end
    if ns.RefreshSkinSettings then ns.RefreshSkinSettings() end
    return true
end

local function copyColor(value)
    if type(value) ~= "table" then return end
    local color = { value.r or value[1], value.g or value[2], value.b or value[3], value.a or value[4] or 1 }
    for i = 1, 4 do
        local n = color[i]
        if type(n) ~= "number" or not (n >= 0 and n <= 1) then return end
    end
    return color
end

local function mediaPath(path)
    if type(path) == "string" and path ~= "" then return path end
end

local function linear(component)
    if component <= 0.04045 then return component / 12.92 end
    return ((component + 0.055) / 1.055) ^ 2.4
end

local function luminance(color)
    return 0.2126 * linear(color[1]) + 0.7152 * linear(color[2]) + 0.0722 * linear(color[3])
end

local themeColors = { "background", "border", "accent", "text", "muted", "brand" }
local function sameTheme(first, second)
    if first.font ~= second.font or first.statusbar ~= second.statusbar then return false end
    for i = 1, #themeColors do
        local a, b = first[themeColors[i]], second[themeColors[i]]
        for channel = 1, 4 do
            if a[channel] ~= b[channel] then return false end
        end
    end
    return true
end

local function register(id, name, style)
    if type(style) ~= "table" then return false end
    local background, border, accent = copyColor(style.background), copyColor(style.border), copyColor(style.accent)
    if not background or not border or not accent then return false end
    local backgroundLight = luminance(background)
    local text = copyColor(style.text) or (backgroundLight > 0.179 and { 0, 0, 0, 1 } or { 1, 1, 1, 1 })
    local muted = copyColor(style.muted)
    if not muted then
        if backgroundLight < 0.07 then muted = { 0.76, 0.76, 0.76, 1 }
        elseif backgroundLight > 0.5 then muted = { 0.25, 0.25, 0.25, 1 }
        else muted = text end
    end
    local accentLight = luminance(accent)
    local contrast = (math.max(backgroundLight, accentLight) + 0.05) / (math.min(backgroundLight, accentLight) + 0.05)
    local readableAccent = contrast >= 4.5 and accent or text
    local theme = {
        background = background, border = border, accent = accent,
        text = text, muted = muted, brand = copyColor(style.brand) or readableAccent, readableAccent = readableAccent,
        font = mediaPath(style.font), statusbar = mediaPath(style.statusbar),
    }
    local old = skins[id]
    local nameChanged = not old or old.name ~= name
    if old and sameTheme(old.theme, theme) then
        old.name = name
    else
        skins[id] = { name = name, theme = theme }
        if ns.GetSelectedSkin() == id then applySelection() end
    end
    if ns.RefreshSkinSettings and nameChanged then ns.RefreshSkinSettings() end
    return true
end

-- Each adapter reads only its own loaded addon. An unavailable interface
-- or an older provider version leaves the player's built-in style usable.
function ns.RefreshUISkin(id)
    local p = providers[id]
    if not p or p.reading or not C_AddOns.IsAddOnLoaded(p.folder) then return end
    p.reading = true
    local ok, current = pcall(p.read)
    p.reading = false
    if ok and type(current) == "table" then
        local style, hasProfile = {}, false
        for _, key in ipairs({ "background", "border", "accent", "text", "muted", "brand", "font", "statusbar" }) do
            local value
            if key == "font" or key == "statusbar" then value = mediaPath(current[key])
            else value = copyColor(current[key]) end
            style[key] = value or p.base[key]
            if value then hasProfile = true end
        end
        if hasProfile then
            register(id, p.name, style)
            return
        end
    end
    if skins[id].name ~= p.styleName then register(id, p.styleName, p.base) end
end

function ns.RefreshUISkins()
    for id in pairs(providers) do ns.RefreshUISkin(id) end
end

function ns.DefineUISkin(id, name, folder, base, read)
    providers[id] = { name = name, styleName = name .. " Style", folder = folder, base = base, read = read }
    byFolder[folder] = id
    register(id, providers[id].styleName, base)
end

-- Skin addons can declare OptionalDeps: MyMusic and register at file load.
TavernStereoSkins = {
    Register = function(id, name, style)
        if type(id) ~= "string" or not id:match("^[%w_%-]+$") or id == "tavern" or id == "elvui" or providers[id]
            or type(name) ~= "string" or not name:match("%S") or name:find("[|%c]") then return false end
        return register(id, name, style)
    end,
}

-- Use the same saved choice with or without a running ElvUI profile.
-- Omitting font and statusbar uses Tavern Stereo's fonts and solid fills.
register("elvui", "ElvUI Style", {
    background = { 0.075, 0.085, 0.10, 0.94 },
    border = { 0.025, 0.030, 0.040 },
    accent = { 0.22, 0.66, 0.90 },
})

local function connectElvUI()
    local engine = ElvUI and ElvUI[1]
    if not engine or type(engine.UpdateMedia) ~= "function" then return false end
    local function readProfile()
        local media = engine.media
        if not media then return end
        register("elvui", "ElvUI", {
            background = media.backdropfadecolor or media.backdropcolor,
            border = media.bordercolor, accent = media.rgbvaluecolor,
            font = media.normFont, statusbar = media.normTex,
        })
    end
    hooksecurefunc(engine, "UpdateMedia", readProfile)
    readProfile()
    return true
end

local elvConnected = connectElvUI()
local listener = CreateFrame("Frame")
listener:RegisterEvent("ADDON_LOADED")
listener:RegisterEvent("PLAYER_ENTERING_WORLD")
listener:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_ENTERING_WORLD" then
        ns.RefreshUISkins()
    elseif name == "ElvUI" and not elvConnected then
        elvConnected = connectElvUI()
    elseif byFolder[name] then
        ns.RefreshUISkin(byFolder[name])
    end
end)
