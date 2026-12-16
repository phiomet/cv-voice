local intercomMembers = {}

-- Zuordnung Spieler -> TeamSpeak-Client-ID, für alle sichtbar über den State-Bag des Spielers
RegisterNetEvent('cv-voice:tsId', function(id)
    local src = source
    id = math.tointeger(id)
    if not id or id < 0 or id > 65535 then
        return
    end
    Player(src).state:set('cvVoiceTs', id ~= 0 and id or nil, true)
    TriggerEvent('cv-voice:tsChanged', src)
end)

local CODE_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
local ingameCodes = {}

-- Neuer Zufallscode je Spielbeitritt, damit der TeamSpeak-Name keinen Rückschluss über Sitzungen erlaubt
local function ingameName(src)
    if not ingameCodes[src] then
        local code = {}
        for i = 1, 5 do
            local n = math.random(#CODE_CHARS)
            code[i] = CODE_CHARS:sub(n, n)
        end
        ingameCodes[src] = table.concat(code)
    end
    return ('%d %s'):format(src, ingameCodes[src])
end

local function characterName(src)
    local ok, name = pcall(VoiceBridge.CharacterName, src)
    return ok and type(name) == 'string' and name or ''
end

-- Channel und Passwort der eigenen Umgebung gehen erst zur Laufzeit an den Spieler
RegisterNetEvent('cv-voice:requestChannel', function()
    local src = source
    local channel = VoiceServerConfig.Channels[GetConvar('sv_environment', 'live')]
    if channel and channel.name ~= '' then
        TriggerClientEvent(
            'cv-voice:channel',
            src,
            channel.name,
            channel.password or '',
            ingameName(src),
            characterName(src)
        )
    end
end)

---Schaltet für source die Spieler in targets als Sprechgruppe ohne Entfernungsgrenze zu oder ab.
---@param source number
---@param targets number[]
---@param enabled boolean
local function SetIntercom(source, targets, enabled)
    if type(targets) ~= 'table' or #targets == 0 then
        return
    end
    intercomMembers[source] = intercomMembers[source] or {}
    for _, target in ipairs(targets) do
        intercomMembers[source][target] = enabled and true or nil
    end
    TriggerClientEvent('cv-voice:intercom', source, targets, enabled == true)
end

exports('SetIntercom', SetIntercom)

---Isolierte Spieler hören nur andere Isolierte und werden nur von ihnen gehört (Admin-Modus).
---@param source number
---@param isolated boolean
local function SetIsolated(source, isolated)
    Player(source).state:set('cvVoiceIsolated', isolated == true or nil, true)
end

exports('SetIsolated', SetIsolated)

-- Anrufe (Etappe 2): Teilnehmer je Anruf-ID; jeder bekommt die TeamSpeak-IDs der anderen, nicht stummgeschalteten
---@type table<string, table<number, true>>
local calls = {}
---@type table<number, string>
local callOf = {}
local callMuted = {}
local speakerOn = {}

local function tsIdOf(src)
    return Player(src).state.cvVoiceTs
end

local function syncCall(callId)
    local members = calls[callId]
    if not members then
        return
    end
    for member in pairs(members) do
        local partners = {}
        for other in pairs(members) do
            if other ~= member and not callMuted[other] then
                local tsId = tsIdOf(other)
                if tsId then
                    partners[#partners + 1] = tsId
                end
            end
        end
        TriggerClientEvent('cv-voice:call', member, partners)
        -- Lautsprecher: Umstehende hören die Partner an der Position des Handys
        Player(member).state:set('cvVoicePhone', speakerOn[member] and #partners > 0 and partners or nil, true)
    end
end

local function leaveCall(src)
    local callId = callOf[src]
    if not callId then
        return
    end
    callOf[src] = nil
    callMuted[src] = nil
    calls[callId][src] = nil
    TriggerClientEvent('cv-voice:call', src, {})
    Player(src).state:set('cvVoicePhone', nil, true)
    if next(calls[callId]) then
        syncCall(callId)
    else
        calls[callId] = nil
    end
end

---Nimmt source in den Anruf callId auf (verlässt dabei einen anderen Anruf).
---@param source number
---@param callId string|number
local function AddToCall(source, callId)
    callId = tostring(callId)
    if callOf[source] == callId then
        return
    end
    leaveCall(source)
    calls[callId] = calls[callId] or {}
    calls[callId][source] = true
    callOf[source] = callId
    syncCall(callId)
end

---@param source number
local function RemoveFromCall(source)
    leaveCall(source)
end

---Stummgeschaltet hört man den Anruf weiter, die anderen hören einen nicht.
---@param source number
---@param muted boolean
local function SetCallMuted(source, muted)
    callMuted[source] = muted == true or nil
    if callOf[source] then
        syncCall(callOf[source])
    end
end

---@param source number
---@param enabled boolean
local function SetPhoneSpeaker(source, enabled)
    speakerOn[source] = enabled == true or nil
    if callOf[source] then
        syncCall(callOf[source])
    end
end

exports('AddToCall', AddToCall)
exports('RemoveFromCall', RemoveFromCall)
exports('SetCallMuted', SetCallMuted)
exports('SetPhoneSpeaker', SetPhoneSpeaker)

AddEventHandler('playerDropped', function()
    local src = source
    leaveCall(src)
    speakerOn[src] = nil
    intercomMembers[src] = nil
    ingameCodes[src] = nil
    for owner, members in pairs(intercomMembers) do
        if members[src] then
            members[src] = nil
            TriggerClientEvent('cv-voice:intercom', owner, { src }, false)
        end
    end
end)

AddEventHandler('cv-voice:tsChanged', function(src)
    if callOf[src] then
        syncCall(callOf[src])
    end
end)
