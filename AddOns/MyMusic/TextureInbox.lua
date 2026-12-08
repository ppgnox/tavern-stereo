local addonName, ns = ...

local root = "Interface\\AddOns\\" .. addonName .. "\\"
local directory = "Interface\\AddOns\\TavernStereoData\\"
local sentinel = root .. "Media\\InboxSentinel.tga"
local SENTINEL_SIZE = 8
-- Setup writes this texture; its size says which helper it installed.
local helperMarker = directory .. "helper.tga"
local HELPER_MARKER_HEIGHT = 23
-- From helper level 2 the title image is drawn in white for the addon to colour.
local WHITE_INK_LEVEL = 2
local LOAD_TIMEOUT = 1
local SHORT_EXACT, LONG_EXACT = 32768, 65536
ns.TextureSlotCount = 512

function ns.SeekTarget(fraction, length, preciseTiming)
    if preciseTiming then
        local second = math.floor(fraction * length)
        return second, second
    end
    local step = math.floor(fraction * 511 + 0.5)
    return step, math.floor(step / 511 * length)
end

local function dimensions(texture)
    local width, height = texture:GetSize()
    return math.floor((width or 0) + 0.5), math.floor((height or 0) + 0.5)
end

local function numberFrom(texture)
    local width, height = dimensions(texture)
    if width < 16 or width > 527 or height < 16 or height > 527 then return end
    return width - 16 + (height - 16) * 512
end

local function packetFrom(stateCode, timeCode, job, longLength)
    local state = stateCode % 4
    local format = 0
    if state == 3 and stateCode >= SHORT_EXACT then
        format = stateCode >= LONG_EXACT and LONG_EXACT or SHORT_EXACT
        stateCode = stateCode - format
    end
    local ack = math.floor(stateCode / 64)
    local volume, canSeek
    if state == 3 then
        volume = math.floor(stateCode / 128)
        canSeek = volume >= 128
        if canSeek then volume = volume - 128 end
        if (canSeek or format ~= 0) and volume == 101 then
            volume = nil
        elseif volume > 100 then
            return
        end
        -- This slot belongs to one request, so the acknowledgement bit
        -- confirms that request's ID without taking space from the percentage.
        ack = ack % 2 == 1 and job.commandId or 0
        state = 1
    end
    local length, position
    if format == LONG_EXACT then
        length, position = longLength, timeCode
        if not length or length <= 511 or position > length then return end
    elseif format == SHORT_EXACT then
        length, position = math.floor(timeCode / 512), timeCode % 512
        if length == 0 or position > length then return end
    else
        local code = math.floor(timeCode / 512)
        length = code <= 420 and code or math.floor(420 * math.exp((code - 420) * 0.06) + 0.5)
        position = length * (timeCode % 512) / 511
    end
    return {
        ready = state == 1,
        state = state,
        ack = ack,
        volume = volume,
        playing = math.floor(stateCode / 4) % 2 == 1,
        canPrevious = math.floor(stateCode / 8) % 2 == 1,
        canPlayPause = math.floor(stateCode / 16) % 2 == 1,
        canNext = math.floor(stateCode / 32) % 2 == 1,
        canSeek = canSeek == true and length > 0,
        length = length,
        position = position,
        preciseTiming = format ~= 0,
        receivedAt = GetTime(),
        artPath = state == 1 and job.path or nil,
        artWidth = job.width,
        artHeight = job.height,
        titleWidth = job.titleWidth,
    }
end

function ns.CreateTextureInbox()
    local host = CreateFrame("Frame", nil, UIParent)
    host:SetPoint("BOTTOMLEFT")
    host:SetSize(1, 1)
    local probes = {}
    local function makeProbe(index)
        local texture = host:CreateTexture(nil, "BACKGROUND")
        texture:SetPoint("BOTTOMLEFT")
        if index == 1 then texture:SetAlpha(0) end
        texture:SetTexture(sentinel)
        probes[index] = texture
    end
    for index = 1, 3 do makeProbe(index) end
    local helperProbe = host:CreateTexture(nil, "BACKGROUND")
    helperProbe:SetPoint("BOTTOMLEFT")
    helperProbe:SetAlpha(0)
    helperProbe:SetTexture(helperMarker)

    local inbox, job = {}, nil
    local widthProbe, witnessProbe, knowsWidthFiles
    local function prepareWidthProbes()
        if not ns.InfoBarUsesTitleWidth then return end
        if knowsWidthFiles == nil then
            local known = C_UIFileAsset and C_UIFileAsset.IsKnownFile
            knowsWidthFiles = not known or (known(directory .. "width0001.tga") and known(directory .. "witness0001.tga"))
        end
        if not knowsWidthFiles or widthProbe then return end
        widthProbe = host:CreateTexture(nil, "BACKGROUND")
        witnessProbe = host:CreateTexture(nil, "BACKGROUND")
        for _, probe in ipairs({widthProbe, witnessProbe}) do
            probe:SetPoint("BOTTOMLEFT")
            probe:SetAlpha(0)
            probe:SetTexture(sentinel)
        end
    end
    function inbox:Available()
        return not (C_UIFileAsset and C_UIFileAsset.IsKnownFile)
            or C_UIFileAsset.IsKnownFile(directory .. "title0001.tga")
    end
    -- 0 when the marker is missing: setup from before 0.1.19 wrote none.
    function inbox:HelperLevel()
        local width, height = dimensions(helperProbe)
        if height ~= HELPER_MARKER_HEIGHT or width < 17 or width > 527 then return 0 end
        return width - 16
    end
    function inbox:SupportsPreciseTiming()
        return not (C_UIFileAsset and C_UIFileAsset.IsKnownFile)
            or C_UIFileAsset.IsKnownFile(directory .. "length0001.tga")
    end

    function inbox:Cancel()
        if not job then return end
        job = nil
        host:SetScript("OnUpdate", nil)
        for _, texture in ipairs(probes) do texture:SetTexture(sentinel) end
        if widthProbe then
            widthProbe:SetTexture(sentinel)
            witnessProbe:SetTexture(sentinel)
        end
    end

    local function finish(packet)
        local done = job.done
        inbox:Cancel()
        done(packet)
    end

    local function update()
        if GetTime() >= job.deadline and not job.widthDeadline then finish(); return end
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
            -- The helper commits the title after the numeric files.
            job.width, job.height, job.phase = width, height, "values"
            probes[2]:SetTexture(directory .. "state" .. job.suffix)
            probes[3]:SetTexture(directory .. "time" .. job.suffix)
            if ns.InfoBarUsesTitleWidth and widthProbe then
                local w, h = dimensions(widthProbe)
                local sw, sh = dimensions(witnessProbe)
                if w == SENTINEL_SIZE and h == SENTINEL_SIZE and sw == SENTINEL_SIZE and sh == SENTINEL_SIZE then
                    widthProbe:SetTexture(directory .. "width" .. job.suffix)
                    witnessProbe:SetTexture(directory .. "witness" .. job.suffix)
                    job.readWidth = true
                end
            end
            return
        end
        local stateCode, timeCode = numberFrom(probes[2]), numberFrom(probes[3])
        if not stateCode or not timeCode then return end
        local longLength
        if stateCode % 4 == 3 and stateCode >= LONG_EXACT then
            if job.phase == "values" then
                if not probes[4] then makeProbe(4) end
                probes[4]:SetTexture(directory .. "length" .. job.suffix)
                job.phase = "length"
            end
            longLength = numberFrom(probes[4])
            if not longLength then return end
        end
        if job.readWidth and (stateCode % 4 == 1 or stateCode % 4 == 3) then
            local w, h = dimensions(widthProbe)
            local sw, sh = dimensions(witnessProbe)
            if w >= 1 and w <= 256 and h == 16 + job.nonce % 8 and sw == 1 + math.floor(job.nonce / 8) % 64
                and sh == 16 + math.floor(job.nonce / 512) then
                job.titleWidth = w
            elseif (w == 0 or sw == 0 or (w == SENTINEL_SIZE and h == SENTINEL_SIZE)
                or (sw == SENTINEL_SIZE and sh == SENTINEL_SIZE)) then
                -- The two optional textures can finish a frame after the required
                -- data. Never hold a valid playback packet past a short grace.
                job.widthDeadline = job.widthDeadline or math.min(GetTime() + 0.04, job.deadline)
                if GetTime() < job.widthDeadline then return end
            end
        end
        local packet = packetFrom(stateCode, timeCode, job, longLength)
        if packet and packet.artPath then packet.whiteInk = inbox:HelperLevel() >= WHITE_INK_LEVEL end
        finish(packet)
    end

    function inbox:Read(slot, nonce, done, commandId)
        self:Cancel()
        prepareWidthProbes()
        local suffix = ("%04d.tga"):format(slot)
        job = { nonce = nonce, suffix = suffix, path = directory .. "title" .. suffix, commandId = commandId or 0,
            deadline = GetTime() + LOAD_TIMEOUT, phase = "reset", done = done }
        host:SetScript("OnUpdate", update)
    end
    return inbox
end
