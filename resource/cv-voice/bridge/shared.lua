VoiceBridge = {}

local FRAMEWORKS = {
    { name = 'qbox', resource = 'qbx_core' },
    { name = 'qbcore', resource = 'qb-core' },
    { name = 'esx', resource = 'es_extended' },
    { name = 'chapterv', resource = 'cv-migrations' },
}

local function started(resource)
    local state = GetResourceState(resource)
    return state == 'started' or state == 'starting'
end

-- Auto-Erkennung setzt voraus, dass cv-voice nach dem Framework gestartet wird
local function detectFramework()
    local configured = VoiceConfig.Bridge or 'auto'
    if configured ~= 'auto' then
        return configured
    end
    for _, framework in ipairs(FRAMEWORKS) do
        if started(framework.resource) then
            return framework.name
        end
    end
    return 'standalone'
end

local function detectInventory()
    local configured = VoiceConfig.Inventory or 'auto'
    if configured ~= 'auto' then
        return configured
    end
    return started 'ox_inventory' and 'ox_inventory' or 'framework'
end

VoiceBridge.Framework = detectFramework()
VoiceBridge.Inventory = detectInventory()
