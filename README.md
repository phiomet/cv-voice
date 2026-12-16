# cv-voice

Positionsabhängige Sprache für FiveM über TeamSpeak 3: Nähe-Stimme mit Richtung und Dämpfung (Wände, Fahrzeuge,
Wasser), Telefon mit Lautsprecher, Funk mit zwei Kanälen und Rauschen, Megafon.

*English: proximity voice for FiveM via TeamSpeak 3 (TS3 plugin + Lua resource). Works standalone or with ESX,
QBCore, Qbox; see the bridge section below. Documentation is in German.*

## Aufbau

| Ordner | Inhalt |
|---|---|
| `plugin/` | TeamSpeak-3-Plugin (C++), Build und Protokoll in [`plugin/README.md`](plugin/README.md) |
| `resource/cv-voice/` | FiveM-Resource (Lua 5.4) |

Die Resource schickt aus der NUI per WebSocket (`ws://127.0.0.1:38110`) Positionen an das Plugin; das Plugin
mischt die Stimmen in TeamSpeak. Ohne verbundenes Spiel lässt das Plugin TeamSpeak unverändert.

## Download

Das Plugin gibt es als `.ts3_plugin` unter **Releases** (Doppelklick installiert es in TeamSpeak). Die DLL ist
mit einem Certum-Open-Source-Zertifikat signiert, damit Windows (intelligente App-Steuerung) sie lädt.

Deinstallieren: TeamSpeak → Extras → Optionen → Add-ons → „Chapter V Voice“ → Entfernen, oder die Datei
`cv_voice_win64.dll` aus `%APPDATA%\TS3Client\plugins` löschen (TeamSpeak vorher beenden).

## Einrichtung

1. Die `.ts3_plugin` aus den Releases an die Spieler verteilen (oder selbst bauen, siehe `plugin/README.md`).
2. `resource/cv-voice` in den Resource-Ordner kopieren und **nach** dem Framework starten (`ensure cv-voice`).
3. `config.lua`: `ServerUid` (TeamSpeak `virtualserver_unique_identifier`) und `ServerAddress` setzen.
4. `server/config.lua`: Ingame-Channel und Passwort je Umgebung. Die Umgebung kommt aus dem Convar
   `sv_environment` (Standard `live`). Die Datei wird nur serverseitig geladen.
5. Optional: Item `megaphone` im Inventar anlegen.

Spielt man auf GTA V Legacy oder Enhanced, ist egal: die Resource nutzt nur Natives, die es in beiden gibt.

## Bridge (Framework)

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

Eigenes Framework: `bridge/server.lua` und `bridge/client.lua` um einen Zweig ergänzen.

## Schnittstellen

Client-Exports: `GetState()`, `SetCallVolume(volume)`, `GetRadio()`, `TuneRadio(slot, id)`,
`SetRadioVolume(slot, volume)`, `RequestRadioChannels()`. Lokales Event `cv-voice:stateChanged(state)` für ein HUD.

Server-Exports: `AddToCall(src, callId)`, `RemoveFromCall(src)`, `SetCallMuted(src, muted)`,
`SetPhoneSpeaker(src, enabled)`, `SetIntercom(src, targets, enabled)`, `SetIsolated(src, isolated)`.

Mit `lb-phone` erscheint eine Funk-App, solange der Spieler Funkkanäle nutzen darf; die Funkmasten aus
`lb-phone` bestimmen das Rauschen. Ohne `lb-phone` läuft der Funk über die Tasten.

## Tasten

Reichweite `Z` (Numpad `+`/`-`), Funk Kanal 1 `Feststelltaste`, Kanal 2 `N`, Funk lauter/leiser `Bild auf`/`Bild ab`,
Megafon `B` (gedrückt halten). Alles in den FiveM-Tastenbelegungen änderbar.

## Release (Maintainer)

GitHub Actions prüft bei jedem Push nur den Build. Ein Release entsteht lokal, weil das Zertifikat
(Certum SimplySign) eine Anmeldung per Handy braucht:

1. Version in `plugin/CMakeLists.txt` anheben, committen und pushen.
2. SimplySign Desktop anmelden.
3. `pwsh tools/release.ps1 -Thumbprint <SHA1 des Zertifikats> -Publish` baut, signiert, prüft die Signatur,
   packt `dist/cv_voice_<version>.ts3_plugin` und legt das Release `v<version>` an. Ohne `-Publish` nur das Paket.

## Lizenz

MIT, siehe [`LICENSE`](LICENSE). Das TeamSpeak-Plugin-SDK lädt der Build herunter; es ist nicht Teil dieses Repos
und steht unter der Lizenz von TeamSpeak.
