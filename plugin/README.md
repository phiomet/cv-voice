# cv-voice – TeamSpeak 3 plugin

[Deutsch](#deutsch) · [English](#english)

---

## Deutsch

Plugin-Teil von cv-voice. Die Resource (`../resource/cv-voice`) verbindet sich aus der NUI per WebSocket mit
`ws://127.0.0.1:38110`. Das Plugin nimmt nur Verbindungen von `https://cfx-nui-…` bzw. `nui://` an. Texte im Plugin
folgen der Windows-Sprache (Deutsch, sonst Englisch).

### Bauen

Voraussetzungen: Visual Studio 2022 Build Tools (C++) und CMake.

```
cmake -S . -B build -G "Visual Studio 17 2022" -A x64
cmake --build build --config Release
```

Das TeamSpeak-Plugin-SDK (fester Commit) und nlohmann/json lädt CMake selbst herunter; das SDK ist nicht Teil
dieses Repos. Jeder Build erzeugt `build/Release/cv_voice_win64.dll` und das installierbare Paket
`build/cv_voice_<version>.ts3_plugin` (Doppelklick installiert es in TeamSpeak). Die Version steht nur in
`CMakeLists.txt` (`project(... VERSION)`) und landet auch in den Dateieigenschaften der DLL.

### Ohr-Einstellung

Telefon, Funk Kanal 1 und Funk Kanal 2 lassen sich jeweils auf linkes Ohr, rechtes Ohr oder beide legen, nur in
TeamSpeak: Einstellungen → Plugins → Chapter V Voice → Einstellungen, oder im Menü Plugins → Chapter V Voice.
Standard: Telefon und Kanal 2 rechts, Kanal 1 links. Gespeichert in `cv_voice.ini` im TeamSpeak-Konfigurationsordner.

### Protokoll

Spiel → Plugin:
- `{"t":"hello"}` – Plugin antwortet mit `state`.
- `{"t":"update","s":[{"id":<ts-client-id>,"x":..,"y":..,"z":..,"r":<reichweite>}],"tone":{..}|null}` –
  Positionen relativ zum Hörer in Metern (x rechts, y vorne, z oben). Sprecher, die nicht in der Liste stehen,
  sind stumm. `tone` ist ein Testton.
  Optional je Sprecher: `"p":<0..1>` hört ihn als Anrufpartner mittig mit Telefonklang (mit `"r":0` nur über das
  Telefon), `"f":true` gibt auch die Nähe-Stimme mit Telefonklang aus (Handy-Lautsprecher), `"m":<0..1>` Dämpfung,
  `"mg":true` Megafonklang. Funk: `"rv":<0..1>` Lautstärke, `"rc":1|2` Kanal (Ohr laut Einstellung),
  `"rn":<0..1>` Rauschen. Auf oberster Ebene `"mg":true`: eigene Stimme mit Megafonklang mithören.
- `{"t":"join","channel":"<name>","password":"<pw>","ingameName":"..","outsideName":".."}` – eigenen Client in den
  Ingame-Channel verschieben. Im Ingame-Channel heißt der Client `ingameName`, in anderen Channels `outsideName`.
  Beim Trennen des Spiels geht der Client in den vorherigen Channel zurück und bekommt seinen Namen wieder.

Plugin → Spiel:
- `{"t":"state","clientId":<eigene ts-client-id, 0 = nicht verbunden>,"serverUid":"…","joined":bool,"inChannel":bool,"held":bool,"joinError":""|"notFound"|"denied"}`
  – bei Verbindungs- und Channelwechseln. `serverUid` ist die Kennung des TeamSpeak-Servers, `joined` heißt, ein
  Ingame-Channel ist gesetzt, `inChannel`, man ist darin, `held`, jemand anders hat einen herausverschoben. Ohne
  Serververbindung nur `clientId` 0.
- `{"t":"talk","on":true|false}` – eigener Sprechstatus.

Ohne verbundenes Spiel lässt das Plugin TeamSpeak unverändert.

---

## English

Plugin part of cv-voice. The resource (`../resource/cv-voice`) connects from its NUI over a WebSocket to
`ws://127.0.0.1:38110`. The plugin only accepts connections from `https://cfx-nui-…` or `nui://`. Plugin texts follow
the Windows display language (German, otherwise English).

### Build

Requirements: Visual Studio 2022 Build Tools (C++) and CMake.

```
cmake -S . -B build -G "Visual Studio 17 2022" -A x64
cmake --build build --config Release
```

CMake downloads the TeamSpeak plugin SDK (pinned commit) and nlohmann/json; the SDK is not part of this repository.
Every build produces `build/Release/cv_voice_win64.dll` and the installable package
`build/cv_voice_<version>.ts3_plugin` (double-click installs it into TeamSpeak). The version lives only in
`CMakeLists.txt` (`project(... VERSION)`) and is also written into the DLL's file properties.

### Ear settings

Phone, radio channel 1 and radio channel 2 can each go to the left ear, right ear or both, set in TeamSpeak only:
Settings → Plugins → Chapter V Voice → Settings, or the menu Plugins → Chapter V Voice. Default: phone and channel 2
right, channel 1 left. Stored in `cv_voice.ini` in the TeamSpeak config folder.

### Protocol

Game → plugin:
- `{"t":"hello"}` – the plugin answers with `state`.
- `{"t":"update","s":[{"id":<ts-client-id>,"x":..,"y":..,"z":..,"r":<range>}],"tone":{..}|null}` – positions
  relative to the listener in metres (x right, y forward, z up). Speakers not in the list are silent. `tone` is a
  test tone.
  Optional per speaker: `"p":<0..1>` hears them as a call partner, centred with a phone filter (with `"r":0` only
  through the phone), `"f":true` also plays the proximity voice with a phone filter (phone speaker), `"m":<0..1>`
  muffling, `"mg":true` megaphone filter. Radio: `"rv":<0..1>` volume, `"rc":1|2` channel (ear per settings),
  `"rn":<0..1>` noise. Top-level `"mg":true`: hear your own voice with the megaphone filter.
- `{"t":"join","channel":"<name>","password":"<pw>","ingameName":"..","outsideName":".."}` – move your own client
  into the in-game channel. Inside that channel the client is named `ingameName`, elsewhere `outsideName`. When the
  game disconnects the client returns to its previous channel and gets its own name back.

Plugin → game:
- `{"t":"state","clientId":<own ts client id, 0 = not connected>,"serverUid":"…","joined":bool,"inChannel":bool,"held":bool,"joinError":""|"notFound"|"denied"}`
  – on connection and channel changes. `serverUid` is the TeamSpeak server's unique identifier, `joined` means an
  in-game channel is set, `inChannel` that you are in it, `held` that someone else moved you out. Without a server
  connection only `clientId` 0.
- `{"t":"talk","on":true|false}` – own talking state.

Without a connected game the plugin leaves TeamSpeak untouched.
