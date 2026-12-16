-- Nur serverseitig geladen, damit die Passwörter aller Umgebungen nicht an die Clients gehen.
-- Der Spieler bekommt zur Laufzeit nur den Channel seiner Umgebung (Convar sv_environment, Standard live).
VoiceServerConfig = {
    -- Channel-Name wie im TeamSpeak (oberste Ebene); leerer Name schaltet den automatischen Wechsel ab
    Channels = {
        live = { name = 'Ingame', password = '' },
        dev = { name = '', password = '' },
        test = { name = '', password = '' },
    },
    -- Funk: benannte Kanäle je Fraktion (Fraktion kommt aus der Bridge, siehe bridge/server.lua)
    Radio = {
        Channels = {
            { id = 'pd1', label = 'PD Leitstelle', factions = { 'police' } },
            { id = 'pd2', label = 'PD Einsatz 1', factions = { 'police' } },
            { id = 'pd3', label = 'PD Einsatz 2', factions = { 'police' } },
            { id = 'md1', label = 'MD Leitstelle', factions = { 'ambulance' } },
            { id = 'md2', label = 'MD Einsatz', factions = { 'ambulance' } },
            { id = 'bos', label = 'PD/MD gemeinsam', factions = { 'police', 'ambulance' } },
        },
        -- Nur Bridge chapterv: Job-Name -> Fraktion
        JobFactions = { lspd = 'police', bcso = 'police', sasp = 'police' },
        -- Fraktionen mit freien Frequenzen 1-999
        FreeFrequencyJobs = {},
    },
    -- Megafon: im Einsatzfahrzeug (Fahrzeugklasse 18) für diese Fraktionen, sonst nur mit dem Item
    Megaphone = {
        Factions = { 'police', 'ambulance' },
        Item = 'megaphone',
    },
}
