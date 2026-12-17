# cv-voice

[Deutsch](#deutsch) · [English](#english)

---

## Deutsch

Positionsabhängige Sprache für FiveM über TeamSpeak 3: Nähe-Stimme mit Richtung und Dämpfung (Wände, Fahrzeuge,
Wasser), Telefon mit Lautsprecher, Funk mit zwei Kanälen und Rauschen, Megafon. Texte im Spiel und im Plugin auf
Deutsch und Englisch.

### Aufbau

| Ordner | Inhalt |
|---|---|
| `plugin/` | TeamSpeak-3-Plugin (C++), Build und Protokoll in [`plugin/README.md`](plugin/README.md) |
| `resource/cv-voice/` | FiveM-Resource (Lua 5.4) |

Die Resource schickt aus der NUI per WebSocket (`ws://127.0.0.1:38110`) Positionen an das Plugin; das Plugin
mischt die Stimmen in TeamSpeak. Ohne verbundenes Spiel lässt das Plugin TeamSpeak unverändert.

### Download

Das Plugin gibt es als `.ts3_plugin` unter **Releases** (Doppelklick installiert es in TeamSpeak). Die DLL ist mit
einem Certum-Open-Source-Zertifikat signiert, damit Windows (intelligente App-Steuerung) sie lädt.

Deinstallieren: TeamSpeak → Extras → Optionen → Add-ons → „Chapter V Voice“ → Entfernen, oder bei beendetem
TeamSpeak `cv_voice_win64.dll` aus `%APPDATA%\TS3Client\plugins` löschen.

### Einrichtung

1. Die `.ts3_plugin` aus den Releases an die Spieler verteilen (oder selbst bauen, siehe `plugin/README.md`).
2. `resource/cv-voice` in den Resource-Ordner kopieren und **nach** dem Framework starten (`ensure cv-voice`).
3. `config.lua`: `Locale` (`de`/`en`), `ServerUid` (TeamSpeak `virtualserver_unique_identifier`) und
   `ServerAddress` setzen.
4. `server/config.lua`: Ingame-Channel und Passwort je Umgebung. Die Umgebung kommt aus dem Convar
   `sv_environment` (Standard `live`). Die Datei wird nur serverseitig geladen.
5. Optional: Item `megaphone` im Inventar anlegen.

GTA V Legacy und Enhanced: die Resource nutzt nur Natives, die es in beiden gibt.

### Bridge (Framework)

Der Kern braucht kein Framework. Über die Bridge kommen nur Charaktername, Item-Prüfung, Fraktion im Dienst,
Meldungen und das Ereignis „Charakter geladen“. `VoiceConfig.Bridge = 'auto'` erkennt:

| Bridge | Erkannt an | Name | Fraktion (Funk, Fahrzeug-Megafon) | Meldungen |
|---|---|---|---|---|
| `qbox` | `qbx_core` | `charinfo` | `job.name` bei `job.onduty` | `qbx_core:Notify` |
| `qbcore` | `qb-core` | `charinfo` | `job.name` bei `job.onduty` | `QBCore:Notify` |
| `esx` | `es_extended` | `getName()` | `job.name`, `job.onDuty` (ältere ESX: immer im Dienst) | `esx:showNotification` |
| `standalone` | sonst | – | nur State-Bag `cvVoiceFaction` | GTA-Feed |

Item-Prüfung: `ox_inventory`, wenn es läuft, sonst das Framework (`VoiceConfig.Inventory`).
`Radio.JobFactions` in `server/config.lua` fasst Jobs zu Fraktionen zusammen (z. B. `lspd`, `bcso` → `police`).

Unabhängig vom Framework:
- `Player(src).state:set('cvVoiceFaction', 'police', true)` setzt die Fraktion (hat Vorrang), `nil` entfernt sie.
- State-Bag `down` (bewusstlos): erste Minute stumm, danach höchstens 3 m Reichweite; kein Funk, kein Megafon.

Eigenes Framework: `bridge/server.lua` und `bridge/client.lua` um einen Zweig ergänzen. Weitere Sprachen:
`locales.lua` um eine Tabelle ergänzen.

### Schnittstellen

Client-Exports: `GetState()`, `SetCallVolume(volume)`, `GetRadio()`, `TuneRadio(slot, id)`,
`SetRadioVolume(slot, volume)`, `RequestRadioChannels()`. Lokale Events für ein HUD: `cv-voice:stateChanged(state)` und `cv-voice:radioChanged`
(danach `GetRadio()` lesen; je Slot `id`, `label`, `volume`, `talking`).

Server-Exports: `AddToCall(src, callId)`, `RemoveFromCall(src)`, `SetCallMuted(src, muted)`,
`SetPhoneSpeaker(src, enabled)`, `SetIntercom(src, targets, enabled)`, `SetIsolated(src, isolated)`.

Mit `lb-phone` erscheint eine Funk-App, solange der Spieler Funkkanäle nutzen darf; die Funkmasten aus
`lb-phone` bestimmen das Rauschen. Ohne `lb-phone` läuft der Funk über die Tasten.

### Tasten

Reichweite `Z` (Numpad `+`/`-`), Funk Kanal 1 `Feststelltaste`, Kanal 2 `N`, Funk lauter/leiser `Bild auf`/`Bild ab`,
Megafon `B` (gedrückt halten). Alles in den FiveM-Tastenbelegungen änderbar.

### Release (Maintainer)

GitHub Actions prüft bei jedem Push nur den Build. Ein Release entsteht lokal, weil das Zertifikat
(Certum SimplySign) eine Anmeldung per Handy braucht:

1. Version in `plugin/CMakeLists.txt` anheben, committen und pushen.
2. SimplySign Desktop anmelden.
3. `pwsh tools/release.ps1 -Thumbprint <SHA1 des Zertifikats> -Publish` baut, signiert, prüft die Signatur,
   packt `dist/cv_voice_<version>.ts3_plugin` und legt das Release `v<version>` an. Ohne `-Publish` nur das Paket.

### Lizenz

MIT, © 2026 Alexander Roll-Juranek (phiomet), siehe [`LICENSE`](LICENSE). Das TeamSpeak-Plugin-SDK lädt der Build herunter; es ist nicht Teil dieses Repos
und steht unter der Lizenz von TeamSpeak.

---

## English

Proximity voice for FiveM via TeamSpeak 3: positional voice with direction and muffling (walls, vehicles, water),
phone calls with speaker mode, a two-channel radio with noise, and a megaphone. In-game and plugin texts in English
and German.

### Layout

| Folder | Contents |
|---|---|
| `plugin/` | TeamSpeak 3 plugin (C++), build and protocol in [`plugin/README.md`](plugin/README.md) |
| `resource/cv-voice/` | FiveM resource (Lua 5.4) |

The resource sends positions from its NUI over a WebSocket (`ws://127.0.0.1:38110`) to the plugin; the plugin mixes
the voices inside TeamSpeak. Without a connected game the plugin leaves TeamSpeak untouched.

### Download

Get the plugin as a `.ts3_plugin` from **Releases** (double-click installs it into TeamSpeak). The DLL is signed with
a Certum Open Source certificate so Windows (Smart App Control) loads it.

Uninstall: TeamSpeak → Tools → Options → Addons → "Chapter V Voice" → Remove, or delete `cv_voice_win64.dll` from
`%APPDATA%\TS3Client\plugins` while TeamSpeak is closed.

### Setup

1. Hand the `.ts3_plugin` from Releases to your players (or build it yourself, see `plugin/README.md`).
2. Copy `resource/cv-voice` into your resources and start it **after** your framework (`ensure cv-voice`).
3. `config.lua`: set `Locale` (`en`/`de`), `ServerUid` (TeamSpeak `virtualserver_unique_identifier`) and
   `ServerAddress`.
4. `server/config.lua`: in-game channel and password per environment. The environment comes from the convar
   `sv_environment` (default `live`). This file is only loaded on the server.
5. Optional: add a `megaphone` item to your inventory.

GTA V Legacy and Enhanced: the resource only uses natives available in both.

### Bridge (framework)

The core needs no framework. The bridge only provides the character name, the item check, the on-duty faction,
notifications and the "character loaded" event. `VoiceConfig.Bridge = 'auto'` detects:

| Bridge | Detected by | Name | Faction (radio, vehicle megaphone) | Notifications |
|---|---|---|---|---|
| `qbox` | `qbx_core` | `charinfo` | `job.name` while `job.onduty` | `qbx_core:Notify` |
| `qbcore` | `qb-core` | `charinfo` | `job.name` while `job.onduty` | `QBCore:Notify` |
| `esx` | `es_extended` | `getName()` | `job.name`, `job.onDuty` (older ESX: always on duty) | `esx:showNotification` |
| `standalone` | otherwise | – | state bag `cvVoiceFaction` only | GTA feed |

Item check: `ox_inventory` when running, otherwise the framework (`VoiceConfig.Inventory`).
`Radio.JobFactions` in `server/config.lua` groups jobs into factions (e.g. `lspd`, `bcso` → `police`).

Independent of the framework:
- `Player(src).state:set('cvVoiceFaction', 'police', true)` sets the faction (takes precedence), `nil` clears it.
- State bag `down` (unconscious): muted for the first minute, then at most 3 m range; no radio, no megaphone.

Other frameworks: add a branch to `bridge/server.lua` and `bridge/client.lua`. More languages: add a table to
`locales.lua`.

### API

Client exports: `GetState()`, `SetCallVolume(volume)`, `GetRadio()`, `TuneRadio(slot, id)`,
`SetRadioVolume(slot, volume)`, `RequestRadioChannels()`. Local events for a HUD: `cv-voice:stateChanged(state)` and `cv-voice:radioChanged`
(then read `GetRadio()`; per slot `id`, `label`, `volume`, `talking`).

Server exports: `AddToCall(src, callId)`, `RemoveFromCall(src)`, `SetCallMuted(src, muted)`,
`SetPhoneSpeaker(src, enabled)`, `SetIntercom(src, targets, enabled)`, `SetIsolated(src, isolated)`.

With `lb-phone` a radio app appears while the player may use radio channels; the cell towers from `lb-phone`
drive the radio noise. Without `lb-phone` the radio works through the keys.

### Keys

Range `Z` (numpad `+`/`-`), radio channel 1 `Caps Lock`, channel 2 `N`, radio volume `Page Up`/`Page Down`,
megaphone `B` (hold). All changeable in the FiveM key bindings.

### Release (maintainer)

GitHub Actions only checks the build on every push. Releases are made locally because the certificate
(Certum SimplySign) needs a phone login:

1. Bump the version in `plugin/CMakeLists.txt`, commit and push.
2. Log in to SimplySign Desktop.
3. `pwsh tools/release.ps1 -Thumbprint <certificate SHA1> -Publish` builds, signs, verifies the signature, packs
   `dist/cv_voice_<version>.ts3_plugin` and creates the release `v<version>`. Without `-Publish` only the package.

### License

MIT, © 2026 Alexander Roll-Juranek (phiomet), see [`LICENSE`](LICENSE). The TeamSpeak plugin SDK is downloaded by the build; it is not part of this
repository and is licensed by TeamSpeak.
