local Radio = VoiceServerConfig.Radio
local channelById = {}
for _, channel in ipairs(Radio.Channels) do
    channelById[channel.id] = channel
end

---@type table<number, { [1]: string?, [2]: string? }>
local tuned = {}
---@type table<string, table<number, true>>
local listeners = {}
local transmitting = {}

function VoiceFaction(src)
    local ok, faction = pcall(VoiceBridge.Faction, src)
    return ok and faction or nil
end

local function freeFrequencies(src)
    local f = VoiceFaction(src)
    for _, job in ipairs(Radio.FreeFrequencyJobs) do
        if job == f then
            return true
        end
    end
    return false
end

local function allowed(src, id)
    local channel = channelById[id]
    if channel then
        local f = VoiceFaction(src)
        for _, allowedFaction in ipairs(channel.factions) do
            if allowedFaction == f then
                return true
            end
        end
        return false
    end
    local frequency = tonumber(id:match '^f(%d+)$')
    return frequency ~= nil and frequency >= 1 and frequency <= 999 and freeFrequencies(src)
end

local function label(id)
    local channel = channelById[id]
    return channel and channel.label or VoiceText('radio_frequency', id:sub(2))
end

local function stopTalking(src)
    local id = transmitting[src]
    if not id then
        return
    end
    transmitting[src] = nil
    for member in pairs(listeners[id] or {}) do
        if member ~= src then
            TriggerClientEvent('cv-voice:radioTalker', member, id, src, false)
        end
    end
end

local function setSlot(src, slot, id)
    local slots = tuned[src] or {}
    tuned[src] = slots
    local old = slots[slot]
    if old == id then
        return
    end
    if old then
        if transmitting[src] == old then
            stopTalking(src)
        end
        local other = slots[3 - slot]
        if other ~= old and listeners[old] then
            listeners[old][src] = nil
            if not next(listeners[old]) then
                listeners[old] = nil
            end
        end
    end
    slots[slot] = id
    if id then
        listeners[id] = listeners[id] or {}
        listeners[id][src] = true
    end
    TriggerClientEvent('cv-voice:radioTuned', src, slot, id, id and label(id) or nil)
end

-- Kanäle, die der Spieler gerade nutzen darf (für die Funk-App)
local function available(src)
    local list = {}
    for _, channel in ipairs(Radio.Channels) do
        if allowed(src, channel.id) then
            list[#list + 1] = { id = channel.id, label = channel.label }
        end
    end
    return list, freeFrequencies(src)
end

RegisterNetEvent('cv-voice:radioList', function()
    local src = source
    local list, free = available(src)
    TriggerClientEvent('cv-voice:radioList', src, list, free)
end)

RegisterNetEvent('cv-voice:radioTune', function(slot, id)
    local src = source
    if slot ~= 1 and slot ~= 2 then
        return
    end
    if id ~= nil and (type(id) ~= 'string' or not allowed(src, id)) then
        return
    end
    setSlot(src, slot, id)
end)

RegisterNetEvent('cv-voice:radioTalk', function(slot, on, towerDistance)
    local src = source
    local id = (tuned[src] or {})[slot]
    stopTalking(src)
    if not on or not id or Player(src).state.down then
        return
    end
    local tsId = Player(src).state.cvVoiceTs
    if not tsId then
        return
    end
    transmitting[src] = id
    local distance = tonumber(towerDistance) or 0
    for member in pairs(listeners[id]) do
        if member ~= src then
            TriggerClientEvent('cv-voice:radioTalker', member, id, src, true, distance, tsId)
        end
    end
end)

-- Dienstende oder Fraktionswechsel: nicht mehr erlaubte Kanäle verlassen
local function recheck(src)
    local slots = tuned[src]
    if not slots then
        return
    end
    for slot = 1, 2 do
        if slots[slot] and not allowed(src, slots[slot]) then
            setSlot(src, slot, nil)
        end
    end
end

VoiceBridge.OnFactionChange(recheck)

AddStateBagChangeHandler('down', nil, function(bagName)
    local src = GetPlayerFromStateBagName(bagName)
    if src ~= 0 then
        stopTalking(src)
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    stopTalking(src)
    for slot = 1, 2 do
        local id = (tuned[src] or {})[slot]
        if id and listeners[id] then
            listeners[id][src] = nil
            if not next(listeners[id]) then
                listeners[id] = nil
            end
        end
    end
    tuned[src] = nil
end)
