local _, addon = ...
local progression = addon.progression
local updateInterval = addon.config.updateInterval
local driver = CreateFrame("Frame")

-- Base gathering IDs from GatherMate2 and Questie, plus Disenchantry's profession cast.
-- Additional casts qualify when the client marks the cast as a trade skill.
local professionSpells = {
    [2366] = true,  -- Herb Gathering
    [2575] = true,  -- Mining
    [8613] = true,  -- Skinning
    [13262] = true, -- Disenchant
    [7620] = true,   -- Fishing (Apprentice)
    [7731] = true,   -- Fishing (Journeyman)
    [7732] = true,   -- Fishing (Expert)
    [18248] = true,  -- Fishing (Artisan)
    [131476] = true, -- Alternate Fishing cast
}

local state, updatedAt, sampledAt, cast
local inWorld, onTaxi, fighting, sleeping
local afk
local positionAt, positionSpace, positionID, positionX, positionY, positionZ
local recentPositions = {}
local seconds = { run = 0, combat = 0, sleep = 0, anvil = 0 }
local stats = { mounted = 0, unmounted = 0, inCombat = 0, casts = 0, channels = 0, rested = 0, taxi = 0 }
local wasMounted
local function isSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function playerPosition()
    if UnitPosition then
        local x, y, z, instanceID = UnitPosition("player")
        if not (isSecret(x) or isSecret(y) or isSecret(z) or isSecret(instanceID))
            and x and y and instanceID then
            return "world", instanceID, x, y, z
        end
    end
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
        local mapID = C_Map.GetBestMapForUnit("player")
        if isSecret(mapID) or not mapID then return end
        local point = C_Map.GetPlayerMapPosition(mapID, "player")
        if isSecret(point) or not point then return end
        local x, y = point:GetXY()
        if not (isSecret(x) or isSecret(y)) and x and y then
            return "map", mapID, x, y
        end
    end
end

local function repeatedVisit(now, space, x, y, z)
    local cutoff = now - addon.config.runRevisitWindow
    while recentPositions[1] and recentPositions[1].time < cutoff do
        table.remove(recentPositions, 1)
    end

    local radius = addon.config.runRevisitRadius[space]
    local nearDistance = radius * radius
    local farDistance = 4 * nearDistance
    local visits, nearby = 0, false
    for _, point in ipairs(recentPositions) do
        local dx, dy, dz = x - point.x, y - point.y, (z or 0) - (point.z or 0)
        local distance = dx * dx + dy * dy + dz * dz
        if distance <= nearDistance then
            nearby = true
        elseif nearby and distance >= farDistance then
            -- Require leaving a wider radius to distinguish a return from small position changes.
            visits = visits + 1
            nearby = false
        end
    end
    recentPositions[#recentPositions + 1] = { time = now, x = x, y = y, z = z }
    return visits >= 2
end

local function sampleRun(now, taxi)
    local space, id, x, y, z
    if not taxi then space, id, x, y, z = playerPosition() end
    -- A gap or coordinate-space change requires a fresh baseline.
    if space ~= positionSpace or id ~= positionID then
        recentPositions = {}
        if space then
            recentPositions[1] = { time = now, x = x, y = y, z = z }
        end
    elseif space and (x ~= positionX or y ~= positionY or z ~= positionZ) then
        if not repeatedVisit(now, space, x, y, z) then
            local duration = now - positionAt
            seconds.run = seconds.run + duration
            if wasMounted ~= nil then
                local kind = wasMounted and "mounted" or "unmounted"
                stats[kind] = stats[kind] + duration
            end
        end
    end
    positionAt, positionSpace, positionID = now, space, id
    positionX, positionY, positionZ = x, y, z
    local mounted = IsMounted()
    wasMounted = nil
    if not isSecret(mounted) then wasMounted = not not mounted end
end

local function accrueProfession(duration)
    duration = math.max(0, duration)
    seconds.anvil = seconds.anvil + duration
    local kind = cast.channel and "channels" or "casts"
    stats[kind] = stats[kind] + duration
end

local function accrue(now, taxi)
    local elapsed = now - sampledAt
    if sleeping then
        seconds.sleep = seconds.sleep + elapsed
        local kind = onTaxi and "taxi" or "rested"
        stats[kind] = stats[kind] + elapsed
    end
    -- Err on the side of excluding taxi time if takeoff was only seen by polling.
    if not onTaxi and not taxi then
        if fighting then
            stats.inCombat = stats.inCombat + elapsed
            if not afk then seconds.combat = seconds.combat + elapsed end
        end
        if cast then
            local duration = math.min(now, cast.endsAt) - math.max(sampledAt, cast.startsAt)
            accrueProfession(duration)
        end
    end
    sampledAt = now
end

local function sample(now, event)
    local taxi = UnitOnTaxi("player")
    accrue(now, taxi)
    sampleRun(now, taxi)
    onTaxi = taxi
    local isAFK = UnitIsAFK("player")
    if not isSecret(isAFK) then afk = isAFK end
    if event == "PLAYER_REGEN_DISABLED" then
        fighting = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        fighting = false
    else
        local inCombat = UnitAffectingCombat("player")
        if not isSecret(inCombat) then fighting = inCombat end
    end
    local wasSleeping = sleeping
    sleeping = taxi or IsResting()
    if sleeping and not wasSleeping then
        UIErrorsFrame:AddMessage("Lazy Peon Dreams: Earning Resting XP", 0.65, 0.82, 1)
    end
end

local function isProfessionCast(tradeSkill, spellID)
    if tradeSkill == true or professionSpells[spellID] then return true end
    if spellID and C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo then
        local recipe = C_TradeSkillUI.GetRecipeInfo(spellID)
        return recipe and recipe.learned == true
    end
end

local function readCast(channel, guid, expectedSpell)
    local name, _, startMs, endMs, tradeSkill, castID, spellID
    if channel then
        name, _, _, startMs, endMs, tradeSkill, _, spellID = UnitChannelInfo("player")
    else
        name, _, _, startMs, endMs, tradeSkill, castID, _, spellID = UnitCastingInfo("player")
    end
    if hasanysecretvalues and hasanysecretvalues(name, startMs, endMs, castID, spellID, guid, expectedSpell) then
        return
    end
    if not name or not startMs or not endMs or endMs <= startMs then return end
    if expectedSpell and spellID and expectedSpell ~= spellID then return end
    spellID = spellID or expectedSpell
    if not isProfessionCast(tradeSkill, spellID) then return end
    return { guid = guid or castID, spell = spellID, startsAt = startMs / 1000,
        endsAt = endMs / 1000, channel = channel }
end

local function announce(milestone)
    print("Lazy Peon Dreams: " .. milestone.name .. " defeated!")
end

local function update(now)
    progression.update(state, now - updatedAt, seconds, announce, stats)
    updatedAt = now
    for id in pairs(seconds) do seconds[id] = 0 end
    for id in pairs(stats) do stats[id] = 0 end
    addon.refreshPanel(state)
end

local function matchesCast(guid, spellID)
    if not cast then return false end
    if hasanysecretvalues and hasanysecretvalues(guid, spellID) then return false end
    if type(cast.guid) == "string" and type(guid) == "string" then
        return cast.guid == guid
    end
    return spellID ~= nil and spellID == cast.spell
end

local castEvents = {
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_DELAYED = true,
    UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_FAILED = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_CHANNEL_START = true,
    UNIT_SPELLCAST_CHANNEL_UPDATE = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
}

for event in pairs(castEvents) do
    driver:RegisterUnitEvent(event, "player")
end
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_FLAGS_CHANGED",
    "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING", "PLAYER_MOUNT_DISPLAY_CHANGED",
    "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "UPDATE_SHAPESHIFT_FORM",
    "PLAYER_UPDATE_RESTING",
    "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
}) do
    driver:RegisterEvent(event)
end

driver:SetScript("OnEvent", function(_, event, unit, guid, spellID)
    local now = GetTime()
    if event == "PLAYER_ENTERING_WORLD" then
        if not state then
            state = progression.initialize(LazyPeonDreamsDB)
            LazyPeonDreamsDB = state
            updatedAt = now
        end
        inWorld = true
        sampledAt = now
        positionSpace = nil
        cast = readCast(false) or readCast(true)
        sample(now)
        update(now)
    elseif event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
        if not state then return end
        if inWorld then
            local taxi = UnitOnTaxi("player")
            accrue(now, taxi)
            sampleRun(now, taxi)
        end
        inWorld, cast = false, nil
        update(now)
    elseif inWorld then
        if castEvents[event] then
            if unit ~= "player" then return end
            if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
                local channel = event == "UNIT_SPELLCAST_CHANNEL_START"
                local nextCast = readCast(channel, guid, spellID)
                if cast and nextCast and cast.startsAt == nextCast.startsAt
                    and cast.spell == nextCast.spell and cast.channel == channel then
                    return
                end
                local startAt = sampledAt
                if cast and nextCast and nextCast.startsAt > cast.startsAt then
                    cast.endsAt = math.min(cast.endsAt, nextCast.startsAt)
                end
                local taxi = UnitOnTaxi("player")
                accrue(now, taxi)
                cast = nextCast
                -- The timing reported by the cast bar can precede event delivery.
                if cast and not onTaxi and not taxi then
                    local duration = math.min(now, cast.endsAt) - math.max(startAt, cast.startsAt)
                    accrueProfession(duration)
                end
            -- A regular cast's delayed stop can follow the start of its channel.
            elseif matchesCast(guid, spellID)
                and (not cast.channel or event ~= "UNIT_SPELLCAST_STOP") then
                if event == "UNIT_SPELLCAST_DELAYED" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
                    local delayed = readCast(cast.channel, guid, spellID)
                    if delayed then cast.endsAt = delayed.endsAt end
                else
                    accrue(now, UnitOnTaxi("player"))
                    cast = nil
                end
            end
        else
            sample(now, event)
        end
    end
end)

-- This frame remains active regardless of the panel's visibility.
driver:SetScript("OnUpdate", function()
    if not inWorld then return end
    local now = GetTime()
    if now - updatedAt < updateInterval then return end
    sample(now)
    if cast then
        local active = readCast(cast.channel)
        if active and active.startsAt == cast.startsAt then
            cast.endsAt = active.endsAt
        else
            cast = nil
        end
    end
    update(now)
end)
