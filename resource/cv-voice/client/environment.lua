local WALL = 0.6
local CLOSED_VEHICLE = 0.45
local RECHECK_MOVE = 0.5
local RECHECK_MS = 1000
local VEHICLE_MS = 1000
local MEGA_VEHICLE_CLASS = 18
-- Welt (1) und Objekte (16), damit geschlossene Türen dämpfen; Fahrzeuge zählen nicht als Wand
local RAY_FLAGS = 1 | 16
local OPEN_CLASSES = { [8] = true, [13] = true, [14] = true, [21] = true }
local WINDOW_BONES = { 'window_lf', 'window_rf', 'window_lr', 'window_rr' }

local occlusion = {}
local vehicleCache = {}
local megaHeld = nil

local function vehicleClosed(vehicle)
    local now = GetGameTimer()
    local cached = vehicleCache[vehicle]
    if cached and now - cached.t < VEHICLE_MS then
        return cached.closed
    end
    local closed = not OPEN_CLASSES[GetVehicleClass(vehicle)] and DoesVehicleHaveRoof(vehicle)
    if closed and IsVehicleAConvertible(vehicle, false) and GetConvertibleRoofState(vehicle) ~= 0 then
        closed = false
    end
    if closed then
        for door = 0, 3 do
            if GetIsDoorValid(vehicle, door) and GetVehicleDoorAngleRatio(vehicle, door) > 0.1 then
                closed = false
                break
            end
        end
    end
    if closed then
        for index, bone in ipairs(WINDOW_BONES) do
            if GetEntityBoneIndexByName(vehicle, bone) ~= -1 and not IsVehicleWindowIntact(vehicle, index - 1) then
                closed = false
                break
            end
        end
    end
    vehicleCache[vehicle] = { t = now, closed = closed }
    return closed
end

-- Sichtlinie nur neu prüfen, wenn sich Hörer oder Sprecher bewegt haben oder der Wert alt ist
local function wallBetween(key, ped, from, to)
    local now = GetGameTimer()
    local cached = occlusion[key]
    if
        cached
        and now - cached.t < RECHECK_MS
        and #(cached.from - from) < RECHECK_MOVE
        and #(cached.to - to) < RECHECK_MOVE
    then
        return cached.blocked
    end
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, RAY_FLAGS, ped, 7)
    local _, hit, hitPos = GetShapeTestResult(ray)
    local blocked = hit == 1 and #(hitPos - to) > 0.3
    occlusion[key] = { t = now, from = from, to = to, blocked = blocked }
    return blocked
end

---Dämpfung 0..1 für einen Sprecher in der Nähe; Wände, geschlossene Fahrzeuge (ohne Megafon) und Wasser.
function CvVoiceMuffle(key, ped, listener, otherPed, pos, megaphone)
    if IsPedSwimmingUnderWater(ped) or IsPedSwimmingUnderWater(otherPed) then
        return 1.0
    end
    local level = 0.0
    local ownVehicle = GetVehiclePedIsIn(ped, false)
    local otherVehicle = GetVehiclePedIsIn(otherPed, false)
    if ownVehicle ~= otherVehicle then
        if ownVehicle ~= 0 and vehicleClosed(ownVehicle) then
            level = level + CLOSED_VEHICLE
        end
        if otherVehicle ~= 0 and not megaphone and vehicleClosed(otherVehicle) then
            level = level + CLOSED_VEHICLE
        end
    end
    if ownVehicle == 0 or ownVehicle ~= otherVehicle then
        if wallBetween(key, ped, listener, pos) then
            level = level + WALL
        end
    end
    return math.min(1.0, math.floor(level * 20 + 0.5) / 20)
end

CreateThread(function()
    while true do
        Wait(10000)
        local now = GetGameTimer()
        for key, cached in pairs(occlusion) do
            if now - cached.t > 10000 then
                occlusion[key] = nil
            end
        end
        for vehicle, cached in pairs(vehicleCache) do
            if now - cached.t > 10000 then
                vehicleCache[vehicle] = nil
            end
        end
    end
end)

local function notify(message, kind)
    VoiceBridge.Notify(message, kind or 'info', 4000)
end

local function releaseMegaphone()
    if not megaHeld then
        return
    end
    megaHeld = nil
    TriggerServerEvent('cv-voice:megaphone', false)
end

RegisterCommand('+megaphone', function()
    if megaHeld or LocalPlayer.state.down then
        return
    end
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    local viaVehicle = vehicle ~= 0
        and GetVehicleClass(vehicle) == MEGA_VEHICLE_CLASS
        and (GetPedInVehicleSeat(vehicle, -1) == ped or GetPedInVehicleSeat(vehicle, 0) == ped)
    megaHeld = { vehicle = viaVehicle and vehicle or nil }
    TriggerServerEvent('cv-voice:megaphone', true, viaVehicle)
    if viaVehicle then
        CreateThread(function()
            while megaHeld and megaHeld.vehicle == vehicle do
                if GetVehiclePedIsIn(PlayerPedId(), false) ~= vehicle then
                    releaseMegaphone()
                end
                Wait(500)
            end
        end)
    end
end, false)

RegisterCommand('-megaphone', releaseMegaphone, false)
RegisterKeyMapping('+megaphone', 'Megafon (gedrückt halten)', 'keyboard', 'B')

RegisterNetEvent('cv-voice:megaphoneDenied', function()
    megaHeld = nil
    notify('Kein Megafon: Du brauchst ein Megafon oder ein Einsatzfahrzeug im Dienst.', 'error')
end)

local emoteActive = false
local ownBag = ('player:%d'):format(GetPlayerServerId(PlayerId()))
AddStateBagChangeHandler('cvVoiceMega', ownBag, function(_, _, value)
    if value == 'item' and not IsPedInAnyVehicle(PlayerPedId(), false) then
        emoteActive = true
        VoiceBridge.MegaphoneEmote(true)
    elseif emoteActive then
        emoteActive = false
        VoiceBridge.MegaphoneEmote(false)
    end
    if value == nil then
        megaHeld = nil
    end
end)
