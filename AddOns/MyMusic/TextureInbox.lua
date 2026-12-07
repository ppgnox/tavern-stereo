local addonName, ns = ...

local root = "Interface\\AddOns\\" .. addonName .. "\\"
local directory = root .. "Live\\"
local sentinel = root .. "Media\\InboxSentinel.tga"
local SENTINEL_SIZE = 8
local LOAD_TIMEOUT = 1
ns.TextureSlotCount = 512

local function dimensions(texture)
    local width, height = texture:GetSize()
    return math.floor((width or 0) + 0.5), math.floor((height or 0) + 0.5)
end

local function numberFrom(texture)
    local width, height = dimensions(texture)
    if width < 16 or width > 527 or height < 16 or height > 527 then return end
    return width - 16 + (height - 16) * 512
end

local function packetFrom(stateCode, timeCode, job)
    local state = stateCode % 4
    local ack = math.floor(stateCode / 64)
    local volume
    if state == 3 then
        volume = math.floor(stateCode / 128)
        if volume > 100 then return end
        -- This slot belongs to one request, so the acknowledgement bit
        -- confirms that request's ID without taking space from the percentage.
        ack = ack % 2 == 1 and job.commandId or 0
        state = 1
    end
    local code = math.floor(timeCode / 512)
    local length = code <= 420 and code or math.floor(420 * math.exp((code - 420) * 0.06) + 0.5)
    return {
        ready = state == 1,
        state = state,
        ack = ack,
        volume = volume,
        playing = math.floor(stateCode / 4) % 2 == 1,
        canPrevious = math.floor(stateCode / 8) % 2 == 1,
        canPlayPause = math.floor(stateCode / 16) % 2 == 1,
        canNext = math.floor(stateCode / 32) % 2 == 1,
        length = length,
        position = length * (timeCode % 512) / 511,
        receivedAt = GetTime(),
        artPath = state == 1 and job.path or nil,
        artWidth = job.width,
        artHeight = job.height,
    }
end

function ns.CreateTextureInbox()
    local host = CreateFrame("Frame", nil, UIParent)
    host:SetPoint("BOTTOMLEFT")
    host:SetSize(1, 1)
    local probes = {}
    for index = 1, 3 do
        local texture = host:CreateTexture(nil, "BACKGROUND")
        texture:SetPoint("BOTTOMLEFT")
        if index == 1 then texture:SetAlpha(0) end
        texture:SetTexture(sentinel)
        probes[index] = texture
    end

    local inbox, job = {}, nil
    function inbox:Available()
        return not (C_UIFileAsset and C_UIFileAsset.IsKnownFile)
            or C_UIFileAsset.IsKnownFile(directory .. "title0001.tga")
    end

    function inbox:Cancel()
        if not job then return end
        job = nil
        host:SetScript("OnUpdate", nil)
        for _, texture in ipairs(probes) do texture:SetTexture(sentinel) end
    end

    local function finish(packet)
        local done = job.done
        inbox:Cancel()
        done(packet)
    end

    local function update()
        if GetTime() >= job.deadline then finish(); return end
        if job.phase == "reset" then
            for _, texture in ipairs(probes) do
                local width, height = dimensions(texture)
                if width ~= SENTINEL_SIZE or height ~= SENTINEL_SIZE then return end
            end
            job.phase = "title"
            probes[1]:SetTexture(job.path)
            return
        end
        if job.phase == "title" then
            local width, height = dimensions(probes[1])
            if width < 1 or height < 1 or (width == SENTINEL_SIZE and height == SENTINEL_SIZE) then return end
            if width < 320 or width > 447 or height < 64 or height > 191
                or width - 320 + (height - 64) * 128 ~= job.nonce then
                finish()
                return
            end
            -- The helper writes these two files first and commits the title last.
            job.width, job.height, job.phase = width, height, "values"
            probes[2]:SetTexture(directory .. "state" .. job.suffix)
            probes[3]:SetTexture(directory .. "time" .. job.suffix)
            return
        end
        local stateCode, timeCode = numberFrom(probes[2]), numberFrom(probes[3])
        if stateCode and timeCode then finish(packetFrom(stateCode, timeCode, job)) end
    end

    function inbox:Read(slot, nonce, done, commandId)
        self:Cancel()
        local suffix = ("%04d.tga"):format(slot)
        job = { nonce = nonce, suffix = suffix, path = directory .. "title" .. suffix, commandId = commandId or 0,
            deadline = GetTime() + LOAD_TIMEOUT, phase = "reset", done = done }
        host:SetScript("OnUpdate", update)
    end
    return inbox
end
