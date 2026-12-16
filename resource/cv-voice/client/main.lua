local RANGES = {
    { label = 'Flüstern', meters = 1.0 },
    { label = 'Leise', meters = 3.0 },
    { label = 'Normal', meters = 8.0 },
    { label = 'Laut', meters = 15.0 },
    { label = 'Rufen', meters = 30.0 },
}
local DEFAULT_RANGE = 3
local DOWN_MUTE_MS = 60 * 1000
local DOWN_RANGE = 3.0
local MEGA_RANGE = 50.0
local SCAN_RADIUS = MEGA_RANGE + 2.0
local INTERCOM_RANGE = 1000.0
local SPEAKER_RANGE = 4.0
local TICK_MS = 150
local HINT_INTERVAL_MS = 5 * 60 * 1000
local CHECK_DELAY_MS = 4000
local SERVER_UID = VoiceConfig.ServerUid or ''
local SERVER_ADDRESS = VoiceConfig.ServerAddress or ''

local pluginConnected = false
local ownTsId = 0
local tonePos = nil
local lastPayload = nil
local talkingPeds = {}
local rangeIndex = DEFAULT_RANGE
local intercom = {}
local talking = false
local lastState = nil
local downSince = nil
local downPhase = nil -- 'muted' | 'limited'
local tsState = {}
local shownProblem = nil
local checkToken = 0
local callPartners = {}
local callVolume = 0.8

function CvVoiceDirty()
    lastPayload = nil
end

local function notify(message, kind, duration)
    VoiceBridge.Notify(message, kind or 'info', duration or 5000)
end

local function effectiveRange()
    if downPhase == 'muted' then
        return 0.0
    elseif downPhase == 'limited' then
        return math.min(DOWN_RANGE, RANGES[rangeIndex].meters)
    end
    return RANGES[rangeIndex].meters
end

local function serverHint()
    return SERVER_ADDRESS ~= '' and SERVER_ADDRESS or 'dem TeamSpeak des Servers'
end

-- Nil, wenn die Sprache funktioniert, sonst der Hinweis an den Spieler
local function voiceProblem()
    if not pluginConnected then
        return 'Sprache aus: TeamSpeak mit dem Chapter-V-Voice-Plugin ist nicht verbunden.'
    end
    if (tsState.clientId or 0) == 0 then
        return ('Sprache aus: Verbinde TeamSpeak mit %s.'):format(serverHint())
    end
    if SERVER_UID ~= '' and tsState.serverUid ~= SERVER_UID then
        return ('Sprache aus: Falscher TeamSpeak-Server. Verbinde dich mit %s.'):format(serverHint())
    end
    if tsState.joinError == 'notFound' or tsState.joinError == 'denied' then
        return 'Sprache aus: Der Wechsel in den Ingame-Channel ist fehlgeschlagen. Verbinde TeamSpeak neu oder melde dich beim Support.'
    end
    if tsState.joined and not tsState.inChannel and not tsState.held then
        return 'Sprache aus: Du bist nicht im Ingame-Channel. Verbinde TeamSpeak neu.'
    end
    return nil
end

local function buildState()
    return {
        enabled = voiceProblem() == nil,
        talking = talking and downPhase ~= 'muted',
        muted = downPhase == 'muted',
        limited = downPhase == 'limited',
        rangeIndex = rangeIndex,
        rangeCount = #RANGES,
        rangeLabel = RANGES[rangeIndex].label,
        meters = effectiveRange(),
        maxMeters = RANGES[#RANGES].meters,
        megaphone = LocalPlayer.state.cvVoiceMega ~= nil,
    }
end

-- Für ein HUD: lokales Event bei jeder Änderung, dazu der Export GetState für den Start
local function publishState()
    local state = buildState()
    local encoded = json.encode(state)
    if encoded ~= lastState then
        lastState = encoded
        TriggerEvent('cv-voice:stateChanged', state)
    end
end

exports('GetState', buildState)

-- Die Reichweite des Sprechers bestimmt, wie weit ihn andere hören; bewusstlos wird sie reduziert
local function publishRange()
    LocalPlayer.state:set('cvVoiceRange', effectiveRange(), true)
    publishState()
end

local function round(v)
    return math.floor(v * 5 + 0.5) / 5
end

-- Position relativ zum Hörer: Ursprung am Kopf des eigenen Charakters, Ausrichtung nach der Kamera
local function relative(listener, heading, target)
    local rad = math.rad(heading)
    local dx, dy = target.x - listener.x, target.y - listener.y
    local rightX, rightY = math.cos(rad), math.sin(rad)
    local forwardX, forwardY = -math.sin(rad), math.cos(rad)
    return round(dx * rightX + dy * rightY), round(dx * forwardX + dy * forwardY), round(target.z - listener.z)
end

local function buildUpdate()
    local ped = PlayerPedId()
    local listener = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    local heading = GetGameplayCamRot(2).z
    local sources = {}
    local byId = {}
    local inCall = {}
    for _, partner in ipairs(callPartners) do
        inCall[partner] = true
    end
    local isolated = LocalPlayer.state.cvVoiceIsolated == true

    local function add(entry)
        local existing = byId[entry.id]
        if existing then
            -- Nähe-Stimme schlägt den Handy-Lautsprecher, Anruf kommt zusätzlich dazu
            if entry.p then
                existing.p = entry.p
            elseif entry.rv then
                existing.rv, existing.rc, existing.rn = entry.rv, entry.rc, entry.rn
            elseif not entry.f and existing.f then
                existing.x, existing.y, existing.z, existing.r, existing.f = entry.x, entry.y, entry.z, entry.r, nil
                existing.m, existing.mg = entry.m, entry.mg
            end
            return
        end
        byId[entry.id] = entry
        sources[#sources + 1] = entry
    end

    for _, player in ipairs(GetActivePlayers()) do
        if player ~= PlayerId() then
            local otherPed = GetPlayerPed(player)
            local state = Player(GetPlayerServerId(player)).state
            local tsId = state.cvVoiceTs
            if tsId and (state.cvVoiceIsolated == true) == isolated and DoesEntityExist(otherPed) then
                local pos = GetPedBoneCoords(otherPed, 31086, 0.0, 0.0, 0.0)
                local distance = #(pos - listener)
                local megaphone = state.cvVoiceMega ~= nil or nil
                local range = megaphone and MEGA_RANGE or state.cvVoiceRange or RANGES[DEFAULT_RANGE].meters
                if distance <= SCAN_RADIUS and (distance < range or distance <= SPEAKER_RANGE) then
                    local x, y, z = relative(listener, heading, pos)
                    local muffle = CvVoiceMuffle(player, ped, listener, otherPed, pos, megaphone)
                    muffle = muffle > 0 and muffle or nil
                    add { id = tsId, x = x, y = y, z = z, r = range, m = muffle, mg = megaphone }
                    -- Handy-Lautsprecher eines Umstehenden: dessen Anrufpartner kommen aus seinem Handy
                    local phone = state.cvVoicePhone
                    if type(phone) == 'table' and distance <= SPEAKER_RANGE then
                        for _, partner in ipairs(phone) do
                            if partner ~= ownTsId and not inCall[partner] then
                                add { id = partner, x = x, y = y, z = z, r = SPEAKER_RANGE, f = true, m = muffle }
                            end
                        end
                    end
                end
            end
        end
    end

    for _, partner in ipairs(callPartners) do
        add { id = partner, x = 0, y = 0, z = 0, r = 0, p = callVolume }
    end

    if CvVoiceRadioSources then
        CvVoiceRadioSources(add)
    end

    -- Admin-Gruppe hört sich unabhängig von der Entfernung, mittig und in voller Lautstärke
    for serverId in pairs(intercom) do
        local tsId = Player(serverId).state.cvVoiceTs
        if tsId then
            add { id = tsId, x = 0, y = 0.5, z = 0, r = INTERCOM_RANGE }
        end
    end

    local tone = nil
    if tonePos then
        local x, y, z = relative(listener, heading, tonePos)
        tone = { x = x, y = y, z = z, r = 16.0 }
    end
    -- Eigenes Megafon: das Plugin spielt die eigene Stimme mit Megafonklang zurück
    local megaphone = LocalPlayer.state.cvVoiceMega ~= nil and downPhase ~= 'muted' or nil
    return { t = 'update', s = sources, tone = tone, mg = megaphone }
end

-- Für automatisierte Tests: was das Plugin gerade bekäme (Quellen mit Dämpfung m, Megafon mg, Anruf p, Funk rv/rc/rn),
-- auch ohne verbundenes Plugin
exports('GetUpdate', function()
    return buildUpdate()
end)

CreateThread(function()
    while true do
        if pluginConnected then
            local update = buildUpdate()
            local encoded = json.encode(update)
            if encoded ~= lastPayload then
                lastPayload = encoded
                SendNUIMessage(update)
            end
            Wait(TICK_MS)
        else
            Wait(1000)
        end
    end
end)

CreateThread(function()
    Wait(20000)
    while true do
        local problem = voiceProblem()
        if problem then
            shownProblem = problem
            notify(problem, 'error', 10000)
        end
        Wait(HINT_INTERVAL_MS)
    end
end)

-- Zwischenzustände beim Verbinden und Channelwechsel abwarten, dann nur bei Änderung melden
local function scheduleCheck()
    checkToken = checkToken + 1
    local token = checkToken
    SetTimeout(CHECK_DELAY_MS, function()
        if token ~= checkToken then
            return
        end
        local problem = voiceProblem()
        if problem == shownProblem then
            return
        end
        if problem then
            notify(problem, 'error', 10000)
        elseif shownProblem then
            notify('Sprache verbunden.', 'success')
        end
        shownProblem = problem
    end)
end

local function setOwnTsId(id)
    if id == ownTsId then
        return
    end
    ownTsId = id
    TriggerServerEvent('cv-voice:tsId', id)
    if id ~= 0 then
        TriggerServerEvent 'cv-voice:requestChannel'
    end
end

RegisterNUICallback('plugin', function(data, cb)
    local connected = data.connected == true
    if connected ~= pluginConnected then
        pluginConnected = connected
        lastPayload = nil
        if not connected then
            tsState = {}
            setOwnTsId(0)
        end
        publishState()
        scheduleCheck()
    end
    cb {}
end)

RegisterNUICallback('message', function(data, cb)
    if data.t == 'state' then
        tsState = data
        local id = math.tointeger(data.clientId) or 0
        -- Auf einem fremden TeamSpeak-Server würde die ID einen falschen Client treffen
        if SERVER_UID ~= '' and data.serverUid ~= SERVER_UID then
            id = 0
        end
        setOwnTsId(id)
        publishState()
        scheduleCheck()
    elseif data.t == 'talk' then
        talking = data.on == true
        LocalPlayer.state:set('cvVoiceTalk', talking and downPhase ~= 'muted', true)
        publishState()
    end
    cb {}
end)

local function setLips(ped, active)
    if active then
        PlayFacialAnim(ped, 'mic_chatter', 'mp_facial')
    else
        PlayFacialAnim(ped, 'mood_normal_1', 'facials@gen_male@variations@normal')
    end
end

AddStateBagChangeHandler('cvVoiceTalk', nil, function(bagName, _, value)
    local player = GetPlayerFromStateBagName(bagName)
    if player == 0 then
        return
    end
    local ped = GetPlayerPed(player)
    talkingPeds[player] = value == true or nil
    setLips(ped, value == true)
end)

-- Ohne Wiederholung endet die Lippenbewegung nach wenigen Sekunden, deshalb nur für aktive Sprecher nachlegen
CreateThread(function()
    while true do
        if next(talkingPeds) then
            for player in pairs(talkingPeds) do
                if NetworkIsPlayerActive(player) then
                    setLips(GetPlayerPed(player), true)
                else
                    talkingPeds[player] = nil
                end
            end
            Wait(2500)
        else
            Wait(1000)
        end
    end
end)

RegisterNetEvent('cv-voice:channel', function(channel, password, ingameName, outsideName)
    if pluginConnected and type(channel) == 'string' and channel ~= '' then
        SendNUIMessage {
            t = 'join',
            channel = channel,
            password = password or '',
            ingameName = ingameName or '',
            outsideName = outsideName or '',
        }
    end
end)

VoiceBridge.OnCharacterLoaded(function()
    if ownTsId ~= 0 then
        TriggerServerEvent 'cv-voice:requestChannel'
    end
    publishState()
end)

local function setDownPhase(phase)
    if downPhase ~= phase then
        downPhase = phase
        publishRange()
    end
end

-- Bewusstlos: die erste Minute stumm, danach nur noch auf kurze Distanz hörbar, bis man wieder wach ist
AddStateBagChangeHandler('down', ('player:%d'):format(GetPlayerServerId(PlayerId())), function(_, _, value)
    if value == nil then
        downSince = nil
        setDownPhase(nil)
        return
    end
    if downSince then
        return
    end
    local since = GetGameTimer()
    downSince = since
    setDownPhase 'muted'
    SetTimeout(DOWN_MUTE_MS, function()
        if downSince == since then
            setDownPhase 'limited'
        end
    end)
end)

AddStateBagChangeHandler('cvVoiceMega', ('player:%d'):format(GetPlayerServerId(PlayerId())), function()
    SetTimeout(0, publishState)
end)

RegisterNetEvent('cv-voice:intercom', function(targets, enabled)
    if type(targets) ~= 'table' then
        return
    end
    for _, serverId in ipairs(targets) do
        intercom[serverId] = enabled and true or nil
    end
    lastPayload = nil
end)

RegisterNetEvent('cv-voice:call', function(partners)
    callPartners = type(partners) == 'table' and partners or {}
    lastPayload = nil
end)

---Lautstärke des Anrufs, 0..1 (Einstellung im Handy).
---@param volume number
exports('SetCallVolume', function(volume)
    callVolume = math.max(0.0, math.min(1.0, tonumber(volume) or 0.8))
    lastPayload = nil
end)

local showRangeUntil = 0

local function showRange()
    local alreadyShowing = GetGameTimer() < showRangeUntil
    showRangeUntil = GetGameTimer() + 1500
    if alreadyShowing then
        return
    end
    CreateThread(function()
        while GetGameTimer() < showRangeUntil do
            local pos = GetEntityCoords(PlayerPedId())
            local size = math.max(effectiveRange(), 0.3) * 2.0
            DrawMarker(
                1,
                pos.x,
                pos.y,
                pos.z - 1.0,
                0,
                0,
                0,
                0,
                0,
                0,
                size,
                size,
                0.4,
                80,
                170,
                255,
                90,
                false,
                false,
                2,
                false,
                nil,
                nil,
                false
            )
            Wait(0)
        end
    end)
end

local function setRange(index)
    rangeIndex = math.max(1, math.min(#RANGES, index))
    publishRange()
    local range = RANGES[rangeIndex]
    if downPhase then
        notify(
            ('Sprachreichweite: %s, solange du bewusstlos bist höchstens %d m'):format(
                range.label,
                math.floor(DOWN_RANGE)
            ),
            'info',
            2500
        )
    else
        notify(('Sprachreichweite: %s (%d m)'):format(range.label, math.floor(range.meters)), 'info', 2500)
    end
    showRange()
end

RegisterCommand('voicerange', function()
    setRange(rangeIndex % #RANGES + 1)
end, false)
RegisterKeyMapping('voicerange', 'Sprachreichweite umschalten', 'keyboard', 'Z')

-- Ohne Umlauf: an der größten bzw. kleinsten Stufe bleibt es dort
RegisterCommand('voicerangeup', function()
    setRange(rangeIndex + 1)
end, false)
RegisterKeyMapping('voicerangeup', 'Sprachreichweite erhöhen', 'keyboard', 'ADD')

RegisterCommand('voicerangedown', function()
    setRange(rangeIndex - 1)
end, false)
RegisterKeyMapping('voicerangedown', 'Sprachreichweite verringern', 'keyboard', 'SUBTRACT')

CreateThread(function()
    publishRange()
end)

RegisterCommand('voicetest', function()
    if tonePos then
        tonePos = nil
        notify 'Voice-Testton aus.'
        return
    end
    local ped = PlayerPedId()
    tonePos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 6.0, 0.6)
    notify('Voice-Testton 6 m vor dir. Dreh dich und lauf herum, /voicetest beendet ihn.', 'info', 8000)
    if not pluginConnected then
        notify('Plugin ist nicht verbunden, der Ton bleibt stumm.', 'error')
    end
end, false)

RegisterCommand('voicestatus', function()
    print(('[cv-voice] Plugin verbunden: %s, eigene TeamSpeak-ID: %d'):format(tostring(pluginConnected), ownTsId))
    for _, player in ipairs(GetActivePlayers()) do
        print(
            ('[cv-voice] Spieler %d -> TeamSpeak-ID %s'):format(
                GetPlayerServerId(player),
                tostring(Player(GetPlayerServerId(player)).state.cvVoiceTs)
            )
        )
    end
    notify 'Voice-Status steht in der F8-Konsole.'
end, false)

TriggerEvent('chat:addSuggestion', '/voicerange', 'Sprachreichweite umschalten (Taste Z)')
TriggerEvent('chat:addSuggestion', '/voicerangeup', 'Sprachreichweite erhöhen (Numpad +)')
TriggerEvent('chat:addSuggestion', '/voicerangedown', 'Sprachreichweite verringern (Numpad -)')
TriggerEvent('chat:addSuggestion', '/voicetest', 'Voice-Testton an fester Stelle vor dir ein- oder ausschalten')
TriggerEvent('chat:addSuggestion', '/voicestatus', 'Voice-Plugin und TeamSpeak-Zuordnung in der F8-Konsole anzeigen')
