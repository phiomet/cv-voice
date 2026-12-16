local Megaphone = VoiceServerConfig.Megaphone

local function inFrontSeat(src)
    local ped = GetPlayerPed(src)
    local vehicle = GetVehiclePedIsIn(ped, false)
    return vehicle ~= 0 and (GetPedInVehicleSeat(vehicle, -1) == ped or GetPedInVehicleSeat(vehicle, 0) == ped)
end

local function factionAllowed(src)
    local f = VoiceFaction(src)
    for _, allowed in ipairs(Megaphone.Factions) do
        if allowed == f then
            return true
        end
    end
    return false
end

local function hasItem(src)
    local ok, result = pcall(VoiceBridge.HasItem, src, Megaphone.Item)
    return ok and result == true
end

-- Die Fahrzeugklasse kennt nur der Client; der Server prüft Dienst und Vordersitz
RegisterNetEvent('cv-voice:megaphone', function(on, viaVehicle)
    local src = source
    local state = Player(src).state
    if not on then
        state:set('cvVoiceMega', nil, true)
        return
    end
    if state.down then
        return
    end
    local granted
    if viaVehicle == true and factionAllowed(src) and inFrontSeat(src) then
        granted = 'vehicle'
    elseif hasItem(src) then
        granted = 'item'
    end
    if granted then
        state:set('cvVoiceMega', granted, true)
    else
        TriggerClientEvent('cv-voice:megaphoneDenied', src)
    end
end)

-- Dienstende oder Fraktionswechsel bei gehaltener Taste: das Fahrzeug-Megafon gilt nur im Dienst
VoiceBridge.OnFactionChange(function(src)
    local state = Player(src).state
    if state.cvVoiceMega == 'vehicle' and not factionAllowed(src) then
        state:set('cvVoiceMega', nil, true)
    end
end)

AddStateBagChangeHandler('down', nil, function(bagName, _, value)
    if value == nil then
        return
    end
    local src = GetPlayerFromStateBagName(bagName)
    if src ~= 0 then
        Player(src).state:set('cvVoiceMega', nil, true)
    end
end)
