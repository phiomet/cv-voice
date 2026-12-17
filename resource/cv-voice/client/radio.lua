local GOOD_RECEPTION = 250.0
local WORST_RECEPTION = 1500.0
local MAX_NOISE = 0.85
local VOLUME_STEP = 0.1
local SLOT_NAMES = { VoiceText 'radio_slot_1', VoiceText 'radio_slot_2' }

local slots = { { volume = 0.8 }, { volume = 0.8 } }
---@type table<string, table<number, { tsId: number, distance: number }>>
local talkers = {}
local lastSlot = 1
local talkingSlot = nil
local towers = {}

local function notify(message, kind, duration)
    VoiceBridge.Notify(message, kind or 'info', duration or 3000)
end

-- Funkmasten aus lb-phone (echte Masten der Karte); ohne lb-phone gibt es kein Rauschen
CreateThread(function()
    local source = LoadResourceFile('lb-phone', 'config/cellTowers.lua')
    if not source then
        return
    end
    local env = { vector3 = vector3 }
    local chunk = load(source, 'cellTowers', 't', env)
    if chunk and pcall(chunk) and type(env.CellTowers) == 'table' then
        towers = env.CellTowers
    end
end)

local function towerDistance()
    if #towers == 0 then
        return 0.0
    end
    local pos = GetEntityCoords(PlayerPedId())
    local best = math.huge
    for i = 1, #towers do
        local d = #(pos - towers[i])
        if d < best then
            best = d
        end
    end
    return best
end

local function noiseFor(distance)
    local t = (distance - GOOD_RECEPTION) / (WORST_RECEPTION - GOOD_RECEPTION)
    return math.floor(math.max(0.0, math.min(1.0, t)) * MAX_NOISE * 20 + 0.5) / 20
end

local function changed()
    CvVoiceDirty()
end

-- Wird von buildUpdate in main.lua aufgerufen
function CvVoiceRadioSources(add)
    if not next(talkers) then
        return
    end
    local own = towerDistance()
    local seen = {}
    for index, slot in ipairs(slots) do
        local id = slot.id
        if id and not seen[id] and talkers[id] then
            seen[id] = true
            for _, talker in pairs(talkers[id]) do
                add {
                    id = talker.tsId,
                    x = 0,
                    y = 0,
                    z = 0,
                    r = 0,
                    rv = slot.volume,
                    rc = index,
                    rn = noiseFor(math.max(own, talker.distance)),
                }
            end
        end
    end
end

local function playClick(start)
    PlaySoundFrontend(-1, start and 'Start_Squelch' or 'End_Squelch', 'CB_RADIO_SFX', true)
end

local function playAnim(on)
    local ped = PlayerPedId()
    if not on then
        StopAnimTask(ped, 'random@arrests', 'generic_radio_chatter', 2.0)
        return
    end
    if IsPedInAnyVehicle(ped, false) then
        return
    end
    RequestAnimDict 'random@arrests'
    local timeout = GetGameTimer() + 1000
    while not HasAnimDictLoaded 'random@arrests' and GetGameTimer() < timeout do
        Wait(0)
    end
    TaskPlayAnim(ped, 'random@arrests', 'generic_radio_chatter', 8.0, -8.0, -1, 49, 0, false, false, false)
end

local function startTalking(index)
    if talkingSlot then
        return
    end
    local slot = slots[index]
    if not slot.id then
        notify(VoiceText('radio_not_tuned', SLOT_NAMES[index]), 'error')
        return
    end
    if LocalPlayer.state.down then
        return
    end
    talkingSlot = index
    lastSlot = index
    playClick(true)
    playAnim(true)
    TriggerServerEvent('cv-voice:radioTalk', index, true, towerDistance())
    TriggerEvent 'cv-voice:radioChanged'
end

local function stopTalking(index)
    if talkingSlot ~= index then
        return
    end
    talkingSlot = nil
    playClick(false)
    playAnim(false)
    TriggerServerEvent('cv-voice:radioTalk', index, false)
    TriggerEvent 'cv-voice:radioChanged'
end

RegisterCommand('+radioprimary', function()
    startTalking(1)
end, false)
RegisterCommand('-radioprimary', function()
    stopTalking(1)
end, false)
RegisterKeyMapping('+radioprimary', VoiceText 'key_radio_1', 'keyboard', 'CAPITAL')

RegisterCommand('+radiosecondary', function()
    startTalking(2)
end, false)
RegisterCommand('-radiosecondary', function()
    stopTalking(2)
end, false)
RegisterKeyMapping('+radiosecondary', VoiceText 'key_radio_2', 'keyboard', 'N')

local function setVolume(index, volume)
    local slot = slots[index]
    slot.volume = math.floor(math.max(0.0, math.min(1.0, volume)) * 10 + 0.5) / 10
    changed()
    TriggerEvent 'cv-voice:radioChanged'
    return slot.volume
end

local function stepVolume(delta)
    local volume = setVolume(lastSlot, slots[lastSlot].volume + delta)
    notify(VoiceText('radio_volume', SLOT_NAMES[lastSlot], math.floor(volume * 100 + 0.5)), 'info', 1500)
end

RegisterCommand('radiovolup', function()
    stepVolume(VOLUME_STEP)
end, false)
RegisterKeyMapping('radiovolup', VoiceText 'key_radio_up', 'keyboard', 'PAGEUP')

RegisterCommand('radiovoldown', function()
    stepVolume(-VOLUME_STEP)
end, false)
RegisterKeyMapping('radiovoldown', VoiceText 'key_radio_down', 'keyboard', 'PAGEDOWN')

RegisterNetEvent('cv-voice:radioTuned', function(index, id, label)
    local slot = slots[index]
    if not slot then
        return
    end
    if talkingSlot == index then
        stopTalking(index)
    end
    slot.id = id
    slot.label = label
    changed()
    TriggerEvent 'cv-voice:radioChanged'
    if id then
        notify(VoiceText('radio_tuned', SLOT_NAMES[index], label), 'info', 2500)
    else
        notify(VoiceText('radio_off', SLOT_NAMES[index]), 'info', 2500)
    end
end)

RegisterNetEvent('cv-voice:radioTalker', function(id, serverId, on, distance, tsId)
    local listening = false
    for _, slot in ipairs(slots) do
        if slot.id == id then
            listening = true
        end
    end
    if not listening then
        return
    end
    if on then
        talkers[id] = talkers[id] or {}
        talkers[id][serverId] = { tsId = tsId, distance = tonumber(distance) or 0.0 }
    elseif talkers[id] then
        talkers[id][serverId] = nil
        if not next(talkers[id]) then
            talkers[id] = nil
        end
    end
    playClick(on)
    changed()
end)

-- Für die Funk-App
exports('GetRadio', function()
    return {
        { id = slots[1].id, label = slots[1].label, volume = slots[1].volume, talking = talkingSlot == 1 },
        { id = slots[2].id, label = slots[2].label, volume = slots[2].volume, talking = talkingSlot == 2 },
    }
end)

exports('TuneRadio', function(index, id)
    TriggerServerEvent('cv-voice:radioTune', index, id)
end)

exports('SetRadioVolume', setVolume)

exports('RequestRadioChannels', function()
    TriggerServerEvent 'cv-voice:radioList'
end)
