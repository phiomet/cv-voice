-- Nur serverseitig geladen, damit die Passwörter nicht an die Clients gehen. Spieler bekommen zur Laufzeit nur
-- den Channel ihrer Umgebung (Convar sv_environment, Standard live).
-- Server-only so passwords never reach clients. Players only receive the channel of their environment
-- (convar sv_environment, default live).
VoiceServerConfig = {
    -- Channel-Name wie im TeamSpeak (oberste Ebene); leer schaltet den automatischen Wechsel ab.
    -- Channel name as in TeamSpeak (top level); empty disables the automatic move.
    Channels = {
        live = { name = 'Ingame', password = '' },
        dev = { name = '', password = '' },
        test = { name = '', password = '' },
    },
    -- Funk: Kanäle je Fraktion (Fraktion aus der Bridge) / radio channels per faction (faction from the bridge)
    Radio = {
        Channels = {
            { id = 'pd1', label = 'PD Dispatch', factions = { 'police' } },
            { id = 'pd2', label = 'PD Ops 1', factions = { 'police' } },
            { id = 'pd3', label = 'PD Ops 2', factions = { 'police' } },
            { id = 'md1', label = 'EMS Dispatch', factions = { 'ambulance' } },
            { id = 'md2', label = 'EMS Ops', factions = { 'ambulance' } },
            { id = 'bos', label = 'PD/EMS joint', factions = { 'police', 'ambulance' } },
        },
        -- Job-Name -> Fraktion / job name -> faction (esx, qbcore, qbox, chapterv)
        JobFactions = { lspd = 'police', bcso = 'police', sasp = 'police' },
        -- Fraktionen mit freien Frequenzen 1-999 / factions with free frequencies 1-999
        FreeFrequencyJobs = {},
    },
    -- Megafon: im Einsatzfahrzeug (Klasse 18) für diese Fraktionen, sonst mit dem Item.
    -- Megaphone: in emergency vehicles (class 18) for these factions, otherwise with the item.
    Megaphone = {
        Factions = { 'police', 'ambulance' },
        Item = 'megaphone',
    },
}
