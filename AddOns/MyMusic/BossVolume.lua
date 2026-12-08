local _, ns = ...

local OFF, MANUAL = 101, 102
local encounter, manual
local generation = 0

function ns.BossDirective()
    local db = MyMusicDB
    if not encounter or not db or db.bossVolumeEnabled ~= true then return OFF, generation end
    if manual then return MANUAL, generation end
    local cap = tonumber(db.bossVolume) or 25
    return math.floor(math.max(0, math.min(100, cap)) + 0.5), generation
end

local sentCap, sentGeneration = OFF, 0
local function repaint()
    local cap, currentGeneration = ns.BossDirective()
    if cap == sentCap and (cap == OFF or currentGeneration == sentGeneration) then return end
    sentCap, sentGeneration = cap, currentGeneration
    if ns.RefreshBossStrip then ns.RefreshBossStrip() end
end

function ns.BossSettingsChanged()
    repaint()
end

function ns.ManualVolumeChanged()
    if not encounter or manual or not MyMusicDB or not MyMusicDB.bossVolumeEnabled then return end
    manual = true
    repaint()
end

local function begin(id)
    if encounter == id or (encounter == true and id ~= true) then
        encounter = id
        return
    end
    encounter, manual = id, false
    generation = (generation + 1) % 64
    repaint()
end

local function finish()
    if not encounter then return end
    encounter, manual = nil, false
    repaint()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ENCOUNTER_START")
events:RegisterEvent("ENCOUNTER_END")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:SetScript("OnEvent", function(_, event, id)
    if event == "ENCOUNTER_START" then
        begin(id or true)
    elseif event == "ENCOUNTER_END" then
        if encounter == true or id == encounter or not id then finish() end
    elseif event == "PLAYER_ENTERING_WORLD" and IsEncounterInProgress and IsEncounterInProgress() then
        if not encounter then begin(true) end
    else
        finish()
    end
end)
