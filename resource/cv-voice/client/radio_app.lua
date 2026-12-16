local APP = 'cv-radio'
local registered = false
local appOpen = false
local channels = {}
local freeFrequencies = false

local function push()
    if appOpen then
        exports['lb-phone']:SendCustomAppMessage(APP, {
            channels = channels,
            free = freeFrequencies,
            texts = VoiceAppTexts(),
            slots = exports['cv-voice']:GetRadio(),
        })
    end
end

-- Sichtbar nur, solange der Server Kanäle freigibt (Fraktion im Dienst)
local function setRegistered(visible)
    if GetResourceState 'lb-phone' ~= 'started' or visible == registered then
        return
    end
    registered = visible
    if not visible then
        appOpen = false
        exports['lb-phone']:RemoveCustomApp(APP)
        return
    end
    local resource = GetCurrentResourceName()
    exports['lb-phone']:AddCustomApp {
        identifier = APP,
        name = VoiceText 'app_name',
        description = VoiceText 'app_description',
        developer = 'cv-voice',
        defaultApp = true,
        size = 1200,
        icon = ('https://cfx-nui-%s/nui/radio.svg'):format(resource),
        ui = ('%s/nui/radio.html'):format(resource),
        onOpen = function()
            appOpen = true
            exports['cv-voice']:RequestRadioChannels()
            push()
        end,
        onClose = function()
            appOpen = false
        end,
    }
end

RegisterNetEvent('cv-voice:radioList', function(list, free)
    channels = type(list) == 'table' and list or {}
    freeFrequencies = free == true
    setRegistered(#channels > 0 or freeFrequencies)
    push()
end)

AddEventHandler('cv-voice:radioChanged', push)

local function refresh()
    exports['cv-voice']:RequestRadioChannels()
end

VoiceBridge.OnFactionChange(function()
    SetTimeout(500, refresh)
end)

AddEventHandler('onResourceStart', function(name)
    if name == 'lb-phone' then
        registered = false
        SetTimeout(2000, refresh)
    end
end)

CreateThread(function()
    Wait(3000)
    refresh()
end)

RegisterNUICallback('radioTune', function(data, cb)
    local slot = math.tointeger(data.slot)
    local id = data.id
    if slot == 1 or slot == 2 then
        exports['cv-voice']:TuneRadio(slot, type(id) == 'string' and id ~= '' and id or nil)
    end
    cb {}
end)

RegisterNUICallback('radioVolume', function(data, cb)
    local slot = math.tointeger(data.slot)
    if slot == 1 or slot == 2 then
        exports['cv-voice']:SetRadioVolume(slot, tonumber(data.volume) or 0.8)
    end
    cb {}
end)

RegisterNUICallback('radioRefresh', function(_, cb)
    refresh()
    cb {}
end)
