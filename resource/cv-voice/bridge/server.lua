local framework = VoiceBridge.Framework
local inventory = VoiceBridge.Inventory
local jobFactions = VoiceServerConfig.Radio.JobFactions or {}

local ESX, QBCore, ChapterV

local function esx()
    ESX = ESX or exports['es_extended']:getSharedObject()
    return ESX
end

local function qbcore()
    QBCore = QBCore or exports['qb-core']:GetCoreObject()
    return QBCore
end

local function chapterv()
    ChapterV = ChapterV or exports.core:GetCoreObject()
    return ChapterV
end

local function qbPlayer(src)
    if framework == 'qbox' then
        return exports.qbx_core:GetPlayer(src)
    end
    return qbcore().Functions.GetPlayer(src)
end

local function citizenId(src)
    local ok, cid = pcall(chapterv().Character.GetData, src, 'citizenid')
    return ok and type(cid) == 'string' and cid ~= '' and cid or nil
end

local function singleRow(query, params)
    local p = promise.new()
    exports.oxmysql:single(query, params, function(row)
        p:resolve(row or false)
    end)
    return Citizen.Await(p)
end

local function faction(jobName, onDuty)
    if not onDuty or type(jobName) ~= 'string' then
        return nil
    end
    return jobFactions[jobName] or jobName
end

---Name des Charakters für den TeamSpeak-Namen außerhalb des Ingame-Channels; leer lässt den Namen unverändert.
---@param src number
---@return string
function VoiceBridge.CharacterName(src)
    if framework == 'esx' then
        local xPlayer = esx().GetPlayerFromId(src)
        return xPlayer and xPlayer.getName() or ''
    elseif framework == 'qbcore' or framework == 'qbox' then
        local player = qbPlayer(src)
        local info = player and player.PlayerData.charinfo
        return info and ('%s %s'):format(info.firstname or '', info.lastname or ''):gsub('^%s+', ''):gsub('%s+$', '')
            or ''
    elseif framework == 'chapterv' then
        local cid = citizenId(src)
        local row = cid
            and singleRow('SELECT first_name, last_name FROM character_identities WHERE citizenid = ? LIMIT 1', { cid })
        if not row or not row.first_name then
            return ''
        end
        return (('%s %s'):format(row.first_name, row.last_name or '')):gsub('%s+$', '')
    end
    return ''
end

---@param src number
---@param item string
---@return boolean
function VoiceBridge.HasItem(src, item)
    if inventory == 'ox_inventory' then
        return (exports.ox_inventory:GetItemCount(src, item) or 0) >= 1
    elseif framework == 'esx' then
        local xPlayer = esx().GetPlayerFromId(src)
        return xPlayer ~= nil and xPlayer.hasItem(item) and true or false
    elseif framework == 'qbcore' then
        return qbcore().Functions.HasItem(src, item, 1) == true
    elseif framework == 'qbox' then
        local player = qbPlayer(src)
        return player ~= nil and player.Functions.HasItem(item, 1) == true
    elseif framework == 'chapterv' then
        local cid = citizenId(src)
        return cid ~= nil
            and GetResourceState 'cv-inventory' == 'started'
            and exports['cv-inventory']:HasItem(cid, item, 1) == true
    end
    return false
end

---Fraktion im Dienst (für Funkkanäle und Fahrzeug-Megafon) oder nil. Der State-Bag cvVoiceFaction
---hat Vorrang, damit andere Resources die Fraktion unabhängig vom Framework setzen können.
---@param src number
---@return string?
function VoiceBridge.Faction(src)
    local state = Player(src).state
    if state.cvVoiceFaction then
        return state.cvVoiceFaction
    end
    if framework == 'esx' then
        local job = state.job
        -- Ältere ESX-Versionen kennen keinen Dienststatus
        return type(job) == 'table' and faction(job.name, job.onDuty ~= false) or nil
    elseif framework == 'qbcore' or framework == 'qbox' then
        local player = qbPlayer(src)
        local job = player and player.PlayerData.job
        return job and faction(job.name, job.onduty == true) or nil
    elseif framework == 'chapterv' then
        if state.medicDuty == true then
            return 'ambulance'
        end
        return type(state.job) == 'table' and faction(state.job.name, state.onDuty == true) or nil
    end
    return nil
end

---Ruft callback(src) auf, sobald sich Job oder Dienst eines Spielers ändern.
---@param callback fun(src: number)
function VoiceBridge.OnFactionChange(callback)
    -- Neue Werte stehen erst nach dem Handler fest
    local function changed(src)
        src = tonumber(src)
        if src and src > 0 then
            SetTimeout(0, function()
                callback(src)
            end)
        end
    end
    local function stateBag(key)
        AddStateBagChangeHandler(key, nil, function(bagName)
            changed(GetPlayerFromStateBagName(bagName))
        end)
    end
    stateBag 'cvVoiceFaction'
    if framework == 'esx' then
        AddEventHandler('esx:setJob', changed)
        AddEventHandler('esx:jobDataRefreshed', changed)
    elseif framework == 'qbcore' or framework == 'qbox' then
        AddEventHandler('QBCore:Server:OnJobUpdate', changed)
        AddEventHandler('QBCore:Server:SetDuty', changed)
    elseif framework == 'chapterv' then
        for _, key in ipairs { 'job', 'onDuty', 'medicDuty' } do
            stateBag(key)
        end
    end
end
