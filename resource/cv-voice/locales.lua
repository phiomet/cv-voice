local LOCALES = {
    de = {
        range_whisper = 'Flüstern',
        range_quiet = 'Leise',
        range_normal = 'Normal',
        range_loud = 'Laut',
        range_shout = 'Rufen',
        server_fallback = 'dem TeamSpeak des Servers',
        problem_plugin = 'Sprache aus: TeamSpeak mit dem Voice-Plugin ist nicht verbunden.',
        problem_connect = 'Sprache aus: Verbinde TeamSpeak mit %s.',
        problem_wrong_server = 'Sprache aus: Falscher TeamSpeak-Server. Verbinde dich mit %s.',
        problem_join = 'Sprache aus: Der Wechsel in den Ingame-Channel ist fehlgeschlagen. Verbinde TeamSpeak neu oder melde dich beim Support.',
        problem_channel = 'Sprache aus: Du bist nicht im Ingame-Channel. Verbinde TeamSpeak neu.',
        connected = 'Sprache verbunden.',
        range_down = 'Sprachreichweite: %s, solange du bewusstlos bist höchstens %d m',
        range_set = 'Sprachreichweite: %s (%d m)',
        key_range = 'Sprachreichweite umschalten',
        key_range_up = 'Sprachreichweite erhöhen',
        key_range_down = 'Sprachreichweite verringern',
        tone_off = 'Voice-Testton aus.',
        tone_on = 'Voice-Testton 6 m vor dir. Dreh dich und lauf herum, /voicetest beendet ihn.',
        tone_no_plugin = 'Plugin ist nicht verbunden, der Ton bleibt stumm.',
        status_console = 'Voice-Status steht in der F8-Konsole.',
        cmd_range = 'Sprachreichweite umschalten (Taste Z)',
        cmd_range_up = 'Sprachreichweite erhöhen (Numpad +)',
        cmd_range_down = 'Sprachreichweite verringern (Numpad -)',
        cmd_test = 'Voice-Testton an fester Stelle vor dir ein- oder ausschalten',
        cmd_status = 'Voice-Plugin und TeamSpeak-Zuordnung in der F8-Konsole anzeigen',
        key_megaphone = 'Megafon (gedrückt halten)',
        megaphone_denied = 'Kein Megafon: Du brauchst ein Megafon oder ein Einsatzfahrzeug im Dienst.',
        radio_slot_1 = 'Kanal 1',
        radio_slot_2 = 'Kanal 2',
        radio_not_tuned = 'Funk %s ist nicht eingestellt.',
        radio_volume = 'Funk %s: Lautstärke %d %%',
        radio_tuned = 'Funk %s: %s',
        radio_off = 'Funk %s: aus',
        radio_frequency = 'Frequenz %s',
        key_radio_1 = 'Funk: Kanal 1 sprechen',
        key_radio_2 = 'Funk: Kanal 2 sprechen',
        key_radio_up = 'Funk: lauter',
        key_radio_down = 'Funk: leiser',
        app_name = 'Funk',
        app_description = 'Funkgerät für Einsatzkräfte im Dienst',
        app_channel = 'Kanal',
        app_off = 'Aus',
        app_free = 'Freie Frequenz …',
        app_frequency = 'Frequenz 1–999',
        app_volume = 'Lautstärke',
        app_hint = 'Sprechen: Feststelltaste für Kanal 1, N für Kanal 2. Bild auf/ab ändert die Lautstärke des zuletzt genutzten Kanals. '
            .. 'Auf welchem Ohr du welchen Kanal hörst, stellst du im TeamSpeak-Plugin ein.',
    },
    en = {
        range_whisper = 'Whisper',
        range_quiet = 'Quiet',
        range_normal = 'Normal',
        range_loud = 'Loud',
        range_shout = 'Shout',
        server_fallback = "the server's TeamSpeak",
        problem_plugin = 'Voice off: TeamSpeak with the voice plugin is not connected.',
        problem_connect = 'Voice off: Connect TeamSpeak to %s.',
        problem_wrong_server = 'Voice off: Wrong TeamSpeak server. Connect to %s.',
        problem_join = 'Voice off: Moving to the in-game channel failed. Reconnect TeamSpeak or contact support.',
        problem_channel = 'Voice off: You are not in the in-game channel. Reconnect TeamSpeak.',
        connected = 'Voice connected.',
        range_down = 'Voice range: %s, at most %d m while unconscious',
        range_set = 'Voice range: %s (%d m)',
        key_range = 'Cycle voice range',
        key_range_up = 'Increase voice range',
        key_range_down = 'Decrease voice range',
        tone_off = 'Voice test tone off.',
        tone_on = 'Voice test tone 6 m in front of you. Turn and walk around, /voicetest ends it.',
        tone_no_plugin = 'Plugin is not connected, the tone stays silent.',
        status_console = 'Voice status is in the F8 console.',
        cmd_range = 'Cycle voice range (key Z)',
        cmd_range_up = 'Increase voice range (numpad +)',
        cmd_range_down = 'Decrease voice range (numpad -)',
        cmd_test = 'Toggle a voice test tone at a fixed spot in front of you',
        cmd_status = 'Show voice plugin and TeamSpeak mapping in the F8 console',
        key_megaphone = 'Megaphone (hold)',
        megaphone_denied = 'No megaphone: you need a megaphone or an emergency vehicle on duty.',
        radio_slot_1 = 'channel 1',
        radio_slot_2 = 'channel 2',
        radio_not_tuned = 'Radio %s is not tuned.',
        radio_volume = 'Radio %s: volume %d %%',
        radio_tuned = 'Radio %s: %s',
        radio_off = 'Radio %s: off',
        radio_frequency = 'Frequency %s',
        key_radio_1 = 'Radio: talk on channel 1',
        key_radio_2 = 'Radio: talk on channel 2',
        key_radio_up = 'Radio: louder',
        key_radio_down = 'Radio: quieter',
        app_name = 'Radio',
        app_description = 'Radio for emergency services on duty',
        app_channel = 'Channel',
        app_off = 'Off',
        app_free = 'Free frequency …',
        app_frequency = 'Frequency 1–999',
        app_volume = 'Volume',
        app_hint = 'Talk: Caps Lock for channel 1, N for channel 2. Page Up/Down changes the volume of the last used channel. '
            .. 'Which ear hears which channel is set in the TeamSpeak plugin.',
    },
}

local texts = LOCALES[VoiceConfig.Locale] or LOCALES.en

---Text in der Sprache aus VoiceConfig.Locale (de oder en), mit string.format-Argumenten.
---@param key string
---@return string
function VoiceText(key, ...)
    local text = texts[key] or LOCALES.en[key] or key
    if select('#', ...) > 0 then
        return text:format(...)
    end
    return text
end

---Alle Texte mit Präfix app_ für die Funk-App.
---@return table<string, string>
function VoiceAppTexts()
    local result = {}
    for key, value in pairs(LOCALES.en) do
        if key:sub(1, 4) == 'app_' then
            result[key:sub(5)] = texts[key] or value
        end
    end
    return result
end
