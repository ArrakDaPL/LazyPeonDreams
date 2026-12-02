local _, addon = ...
local config = {
    updateInterval = 0.25,
    runRevisitWindow = 8,
    runRevisitRadius = { world = 2, map = 0.0003 },
    firstLevelCost = 1,
    baseLevelCost = 10,
    levelCostFactor = 1.18,
    growthPerLevel = 0.0001,
    tracks = {
        { id = "run", name = "Run", xpPerSecond = 0.10, stats = {
            { id = "unmounted", name = "Qualifying unmounted movement" },
            { id = "mounted", name = "Qualifying mounted movement" },
        } },
        { id = "combat", name = "Combat", xpPerSecond = 0.15, stats = {
            { id = "inCombat", name = "Total time in combat" },
        } },
        { id = "anvil", name = "Working", xpPerSecond = 1.00, stats = {
            { id = "casts", name = "Profession casts" },
            { id = "channels", name = "Profession channels" },
        } },
        { id = "sleep", name = "Resting", xpPerSecond = 0.30, stats = {
            { id = "rested", name = "Resting with Zs" },
            { id = "taxi", name = "Flight paths" },
        } },
    },
    milestones = {
        { id = "hogger", name = "Hogger", threshold = 2 },
        { id = "vancleef", name = "VanCleef", threshold = 5 },
        { id = "ragnaros", name = "Ragnaros", threshold = 15 },
        { id = "onyxia", name = "Onyxia", threshold = 50 },
        { id = "lich-king", name = "The Lich King", threshold = 200 },
    },
}
addon.config = config

local progression = {}
addon.progression = progression

local function validNumber(value, minimum)
    return type(value) == "number" and value >= minimum and value < math.huge
end

function progression.initialize(state)
    state = type(state) == "table" and state or {}
    state.tracks = type(state.tracks) == "table" and state.tracks or {}
    state.cleared = type(state.cleared) == "table" and state.cleared or {}
    state.stats = type(state.stats) == "table" and state.stats or {}
    for _, definition in ipairs(config.tracks) do
        local track = state.tracks[definition.id]
        if type(track) ~= "table" then
            track = {}
            state.tracks[definition.id] = track
        end
        track.level = validNumber(track.level, 0) and math.floor(track.level) or 0
        track.xp = validNumber(track.xp, 0) and track.xp or 0
        track.multiplier = validNumber(track.multiplier, 1) and track.multiplier or 1
        track.activitySeconds = validNumber(track.activitySeconds, 0) and track.activitySeconds or 0
        for _, stat in ipairs(definition.stats) do
            local value = state.stats[stat.id]
            state.stats[stat.id] = validNumber(value, 0) and value or 0
        end
    end
    return state
end

function progression.levelCost(level)
    if level == 0 then return config.firstLevelCost end
    return config.baseLevelCost * config.levelCostFactor ^ level
end

function progression.growthRate(level)
    return config.growthPerLevel * level
end

function progression.power(state)
    local power = 1
    for _, definition in ipairs(config.tracks) do
        power = power * state.tracks[definition.id].multiplier
    end
    return power
end

function progression.update(state, elapsed, qualifying, onVictory, stats)
    for id, duration in pairs(stats or {}) do
        state.stats[id] = state.stats[id] + duration
    end
    for _, definition in ipairs(config.tracks) do
        local track = state.tracks[definition.id]
        track.multiplier = track.multiplier + progression.growthRate(track.level) * elapsed
        local duration = qualifying[definition.id] or 0
        track.activitySeconds = track.activitySeconds + duration
        track.xp = track.xp + duration * definition.xpPerSecond
        local cost = progression.levelCost(track.level)
        while track.xp >= cost do
            track.xp = track.xp - cost
            track.level = track.level + 1
            cost = progression.levelCost(track.level)
        end
    end
    local power = progression.power(state)
    for _, milestone in ipairs(config.milestones) do
        if not state.cleared[milestone.id] and power >= milestone.threshold then
            state.cleared[milestone.id] = true
            if onVictory then onVictory(milestone) end
        end
    end
end
