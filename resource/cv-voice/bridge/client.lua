local framework = VoiceBridge.Framework

local QB_TYPES = { info = 'primary' }
local QBOX_TYPES = { info = 'inform' }

---@param message string
---@param kind? 'info'|'success'|'error'
---@param duration? number
function VoiceBridge.Notify(message, kind, duration)
    kind = kind or 'info'
    if framework == 'chapterv' then
        TriggerEvent('core:client:notify', message, kind, duration)
    elseif framework == 'esx' then
        TriggerEvent('esx:showNotification', message, kind, duration)
    elseif framework == 'qbcore' then
        TriggerEvent('QBCore:Notify', message, QB_TYPES[kind] or kind, duration)
    elseif framework == 'qbox' then
        exports.qbx_core:Notify(message, QBOX_TYPES[kind] or kind, duration)
    else
        BeginTextCommandThefeedPost 'STRING'
        AddTextComponentSubstringPlayerName(message)
        EndTextCommandThefeedPostTicker(false, false)
    end
end

local LOADED_EVENTS = {
    chapterv = 'core:client:characterLoaded',
    esx = 'esx:playerLoaded',
    qbcore = 'QBCore:Client:OnPlayerLoaded',
    qbox = 'QBCore:Client:OnPlayerLoaded',
}

---@param callback fun()
function VoiceBridge.OnCharacterLoaded(callback)
    local event = LOADED_EVENTS[framework]
    if event then
        RegisterNetEvent(event, function()
            callback()
        end)
    end
end

---Ruft callback auf, sobald sich Job oder Dienst des eigenen Spielers ändern.
---@param callback fun()
function VoiceBridge.OnFactionChange(callback)
    local selfBag = ('player:%d'):format(GetPlayerServerId(PlayerId()))
    local function stateBag(key)
        AddStateBagChangeHandler(key, selfBag, function()
            callback()
        end)
    end
    stateBag 'cvVoiceFaction'
    if framework == 'esx' then
        RegisterNetEvent('esx:setJob', callback)
    elseif framework == 'qbcore' or framework == 'qbox' then
        RegisterNetEvent('QBCore:Client:OnJobUpdate', callback)
        RegisterNetEvent('QBCore:Client:SetDuty', callback)
    elseif framework == 'chapterv' then
        for _, key in ipairs { 'job', 'onDuty', 'medicDuty' } do
            stateBag(key)
        end
    end
end

---Animation beim Megafon-Item; ohne passende Emote-Resource passiert nichts.
---@param start boolean
function VoiceBridge.MegaphoneEmote(start)
    if framework ~= 'chapterv' or GetResourceState 'cv-emotes' ~= 'started' then
        return
    end
    if start then
        exports['cv-emotes']:EmoteCommandStart 'megaphone'
    else
        exports['cv-emotes']:EmoteCancel()
    end
end
