# cv-voice – TeamSpeak-3-Plugin

Plugin-Teil von cv-voice. Die Resource (`../resource/cv-voice`) verbindet sich aus der NUI per WebSocket mit
`ws://127.0.0.1:38110`. Das Plugin nimmt nur Verbindungen von `https://cfx-nui-…` bzw. `nui://` an.

## Bauen

Voraussetzungen: Visual Studio 2022 Build Tools (C++) und CMake.

```
cmake -S . -B build -G "Visual Studio 17 2022" -A x64
cmake --build build --config Release
```

Das TeamSpeak-Plugin-SDK und nlohmann/json lädt CMake selbst herunter; das SDK ist nicht Teil dieses Repos.
Jeder Build erzeugt `build/Release/cv_voice_win64.dll` und das installierbare Paket
`build/cv_voice_<version>.ts3_plugin` (Doppelklick installiert es in TeamSpeak). Die Version steht nur in
`CMakeLists.txt` (`project(... VERSION)`).

## Ohr-Einstellung

Telefon, Funk Kanal 1 und Funk Kanal 2 lassen sich jeweils auf linkes Ohr, rechtes Ohr oder beide
legen, nur in TeamSpeak: Einstellungen → Plugins → Chapter V Voice → Einstellungen, oder im Menü
Plugins → Chapter V Voice. Standard: Telefon und Kanal 2
rechts, Kanal 1 links. Gespeichert in `cv_voice.ini` im TeamSpeak-Konfigurationsordner.

## Protokoll

Spiel → Plugin:
- `{"t":"hello"}` – Plugin antwortet mit `state`.
- `{"t":"update","s":[{"id":<ts-client-id>,"x":..,"y":..,"z":..,"r":<reichweite>}],"tone":{..}|null}` –
  Positionen relativ zum Hörer in Metern (x rechts, y vorne, z oben). Sprecher, die nicht in der
  Liste stehen, sind stumm. `tone` ist der Testton des Machbarkeitstests.
  Optional je Sprecher: `"p":<0..1>` hört ihn als Anrufpartner mittig mit Telefonklang (mit `"r":0` nur
  über das Telefon), `"f":true` gibt auch die Nähe-Stimme mit Telefonklang aus (Handy-Lautsprecher).
  Funk: `"rv":<0..1>` Lautstärke, `"rc":1|2` Kanal (Ohr laut Einstellung), `"rn":<0..1>` Rauschen.
- `{"t":"join","channel":"<name>","password":"<pw>","ingameName":"..","outsideName":".."}` – eigenen
  Client in den Ingame-Channel verschieben. Im Ingame-Channel heißt der Client `ingameName`, in
  anderen Channels `outsideName`. Beim Trennen des Spiels geht der Client in den vorherigen Channel
  zurück und bekommt seinen eigenen Namen wieder.

Plugin → Spiel:
- `{"t":"state","clientId":<eigene ts-client-id, 0 = nicht verbunden>,"serverUid":"…","joined":bool,"inChannel":bool,"held":bool,"joinError":""|"notFound"|"denied"}`
  – bei Verbindungs- und Channelwechseln. `serverUid` ist die eindeutige Kennung des TeamSpeak-Servers,
  `joined` heißt, ein Ingame-Channel ist gesetzt, `inChannel`, man ist darin, `held`, jemand anders hat
  einen herausverschoben. Ohne Serververbindung nur `clientId` 0.
- `{"t":"talk","on":true|false}` – eigener Sprechstatus.

Ohne verbundenes Spiel lässt das Plugin TeamSpeak unverändert.
