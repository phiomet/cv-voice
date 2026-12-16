#include <windows.h>

#include <algorithm>
#include <atomic>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <deque>
#include <functional>
#include <mutex>
#include <string>

#include <nlohmann/json.hpp>

#include "teamspeak/public_definitions.h"
#include "teamspeak/public_errors.h"
#include "plugin_definitions.h"
#include "ts3_functions.h"

#include "audio.h"
#include "settings.h"
#include "ws_server.h"

#define PLUGINS_EXPORTDLL extern "C" __declspec(dllexport)

using json = nlohmann::json;

namespace {

constexpr int kApiVersion = 26;
constexpr unsigned short kPort = 38110;

TS3Functions ts3;
WsServer g_ws;
std::atomic<bool> g_gameConnected{false};
uint64 g_previousChannel = 0;

// Namen: im Ingame-Channel anonym (Server-ID + Zufallscode), sonst Charaktername; beim Trennen der eigene
std::mutex g_nameMutex;
uint64 g_ingameChannel = 0;
std::string g_ingamePassword;
// Von anderen verschoben (Admin) oder Beitritt fehlgeschlagen: das Spiel zeigt dann den passenden Hinweis
bool g_heldByOther = false;
std::string g_joinError;
std::string g_ingameName;
std::string g_outsideName;
std::string g_originalName;

void Log(const std::string& text, LogLevel level = LogLevel_INFO) {
    ts3.logMessage(text.c_str(), level, "cv-voice", 0);
}

// Ohr je Ausgabe (-1 links, 0 beide, 1 rechts), nur im Plugin-Menü einstellbar, gespeichert in cv_voice.ini
std::mutex g_earMutex;
int g_ears[3] = {1, -1, 1};  // Telefon, Funk Kanal 1, Funk Kanal 2
std::string g_pluginId;
const char* kOutputs[3] = {"Telefon", "Funk Kanal 1", "Funk Kanal 2"};
const char* kEarKeys[3] = {"phone", "radio1", "radio2"};
const char* kChoices[3] = {"linkes Ohr", "beide Ohren", "rechtes Ohr"};

std::string ConfigFile() {
    char path[512] = {};
    ts3.getConfigPath(path, sizeof(path));
    return std::string(path) + "cv_voice.ini";
}

void ApplyEars() {
    int ears[3];
    {
        std::lock_guard lock(g_earMutex);
        std::copy(g_ears, g_ears + 3, ears);
    }
    g_audio.SetEars(ears[0], ears[1], ears[2]);
    if (!g_pluginId.empty()) {
        for (int o = 0; o < 3; ++o) {
            for (int c = 0; c < 3; ++c) {
                // Die aktive Wahl ist ausgegraut, so sieht man im Menü den Stand
                ts3.setPluginMenuEnabled(g_pluginId.c_str(), o * 3 + c + 1, ears[o] != c - 1);
            }
        }
    }
}

void LoadEars() {
    std::ifstream in(ConfigFile());
    std::string line;
    std::lock_guard lock(g_earMutex);
    while (std::getline(in, line)) {
        for (int o = 0; o < 3; ++o) {
            std::string key = std::string(kEarKeys[o]) + "=";
            if (line.rfind(key, 0) == 0) {
                g_ears[o] = std::clamp(std::atoi(line.c_str() + key.size()), -1, 1);
            }
        }
    }
}

void SaveEars() {
    std::ofstream out(ConfigFile(), std::ios::trunc);
    std::lock_guard lock(g_earMutex);
    for (int o = 0; o < 3; ++o) {
        out << kEarKeys[o] << "=" << g_ears[o] << "\n";
    }
}

// Client-Funktionen, die Channel oder eigene Variablen ändern, stürzen aus Fremd-Threads im Client ab
// (Nullzeiger in ts3client). Sie laufen deshalb über ein Nachrichtenfenster im GUI-Thread.
constexpr UINT kRunQueued = WM_APP + 1;
HWND g_mainWindow = nullptr;
std::mutex g_queueMutex;
std::deque<std::function<void()>> g_queue;

LRESULT CALLBACK MainWindowProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    if (msg != kRunQueued) {
        return DefWindowProcW(hwnd, msg, wp, lp);
    }
    std::deque<std::function<void()>> work;
    {
        std::lock_guard lock(g_queueMutex);
        work.swap(g_queue);
    }
    for (auto& task : work) {
        task();
    }
    return 0;
}

void RunOnMainThread(std::function<void()> task) {
    {
        std::lock_guard lock(g_queueMutex);
        g_queue.push_back(std::move(task));
    }
    if (g_mainWindow) {
        PostMessageW(g_mainWindow, kRunQueued, 0, 0);
    }
}

bool CreateMainWindow() {
    WNDCLASSW wc{};
    wc.lpfnWndProc = MainWindowProc;
    wc.hInstance = GetModuleHandleW(nullptr);
    wc.lpszClassName = L"CvVoiceMainThread";
    RegisterClassW(&wc);
    g_mainWindow = CreateWindowExW(0, wc.lpszClassName, L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, wc.hInstance, nullptr);
    return g_mainWindow != nullptr;
}

void DestroyMainWindow() {
    if (g_mainWindow) {
        DestroyWindow(g_mainWindow);
        g_mainWindow = nullptr;
    }
    UnregisterClassW(L"CvVoiceMainThread", GetModuleHandleW(nullptr));
    std::lock_guard lock(g_queueMutex);
    g_queue.clear();
}

uint64 Connection() {
    return ts3.getCurrentServerConnectionHandlerID();
}

anyID OwnClientId() {
    anyID id = 0;
    if (Connection() == 0 || ts3.getClientID(Connection(), &id) != ERROR_ok) {
        return 0;
    }
    return id;
}

void SetNickname(uint64 schid, const std::string& name) {
    if (schid == 0 || name.empty()) {
        return;
    }
    char* current = nullptr;
    if (ts3.getClientSelfVariableAsString(schid, CLIENT_NICKNAME, &current) == ERROR_ok && current) {
        bool same = name == current;
        if (g_originalName.empty()) {
            g_originalName = current;
        }
        ts3.freeMemory(current);
        if (same) {
            return;
        }
    }
    ts3.setClientSelfVariableAsString(schid, CLIENT_NICKNAME, name.c_str());
    ts3.flushClientSelfUpdates(schid, nullptr);
}

void ApplyName(uint64 channel) {
    std::lock_guard lock(g_nameMutex);
    if (g_ingameChannel == 0) {
        return;
    }
    SetNickname(Connection(), channel == g_ingameChannel ? g_ingameName : g_outsideName);
}

void RestoreName() {
    std::lock_guard lock(g_nameMutex);
    if (!g_originalName.empty()) {
        std::string original = g_originalName;
        SetNickname(Connection(), original);
    }
    g_originalName.clear();
    g_ingameChannel = 0;
    g_ingamePassword.clear();
    g_heldByOther = false;
    g_joinError.clear();
    g_ingameName.clear();
    g_outsideName.clear();
}

constexpr const char* kJoinReturnCode = "cvvoice-join";

void SendState() {
    uint64 schid = Connection();
    anyID self = OwnClientId();
    json state{{"t", "state"}, {"clientId", self}};
    if (self != 0) {
        char* uid = nullptr;
        if (ts3.getServerVariableAsString(schid, VIRTUALSERVER_UNIQUE_IDENTIFIER, &uid) == ERROR_ok && uid) {
            state["serverUid"] = uid;
            ts3.freeMemory(uid);
        }
        uint64 current = 0;
        ts3.getChannelOfClient(schid, self, &current);
        std::lock_guard lock(g_nameMutex);
        state["joined"] = g_ingameChannel != 0;
        state["inChannel"] = g_ingameChannel != 0 && current == g_ingameChannel;
        state["held"] = g_heldByOther;
        state["joinError"] = g_joinError;
    }
    g_ws.Send(state.dump());
}

// Verschiebt den eigenen Client in den Ingame-Channel und merkt sich den vorherigen für die Rückkehr
void JoinChannel(const std::string& name, const std::string& password, const std::string& ingameName,
                 const std::string& outsideName) {
    uint64 schid = Connection();
    anyID self = OwnClientId();
    if (schid == 0 || self == 0 || name.empty()) {
        return;
    }
    std::string path = name;
    char terminator[] = "";
    // Die SDK erwartet einen leeren String als Ende der Pfadliste, kein nullptr
    char* names[] = {path.data(), terminator};
    uint64 target = 0;
    if (ts3.getChannelIDFromChannelNames(schid, names, &target) != ERROR_ok || target == 0) {
        Log("Channel nicht gefunden: " + name, LogLevel_WARNING);
        {
            std::lock_guard lock(g_nameMutex);
            g_joinError = "notFound";
        }
        SendState();
        return;
    }
    uint64 current = 0;
    ts3.getChannelOfClient(schid, self, &current);
    {
        std::lock_guard lock(g_nameMutex);
        g_ingameChannel = target;
        g_ingamePassword = password;
        g_heldByOther = false;
        g_joinError.clear();
        g_ingameName = ingameName.substr(0, 30);
        g_outsideName = outsideName.substr(0, 30);
    }
    ApplyName(current);
    if (current != target) {
        g_previousChannel = current;
        ts3.requestClientMove(schid, self, target, password.c_str(), kJoinReturnCode);
    }
    SendState();
}

void LeaveChannel() {
    uint64 schid = Connection();
    anyID self = OwnClientId();
    if (g_previousChannel != 0 && schid != 0 && self != 0) {
        ts3.requestClientMove(schid, self, g_previousChannel, "", nullptr);
    }
    g_previousChannel = 0;
    RestoreName();
}

Source ReadSource(const json& j) {
    Source s;
    s.x = j.value("x", 0.0f);
    s.y = j.value("y", 0.0f);
    s.z = j.value("z", 0.0f);
    s.range = j.value("r", 8.0f);
    s.phone = j.value("p", 0.0f);
    s.filtered = j.value("f", false);
    s.radio = j.value("rv", 0.0f);
    s.channel = j.value("rc", 1);
    s.noise = j.value("rn", 0.0f);
    s.muffle = j.value("m", 0.0f);
    s.megaphone = j.value("mg", false);
    return s;
}

void OnMessage(const std::string& text) {
    json msg = json::parse(text, nullptr, false);
    if (msg.is_discarded() || !msg.is_object()) {
        return;
    }
    std::string type = msg.value("t", "");
    if (type == "hello") {
        RunOnMainThread(SendState);
    } else if (type == "join") {
        RunOnMainThread([channel = msg.value("channel", ""), password = msg.value("password", ""),
                         ingameName = msg.value("ingameName", ""), outsideName = msg.value("outsideName", "")] {
            JoinChannel(channel, password, ingameName, outsideName);
        });
    } else if (type == "update") {
        std::unordered_map<uint16_t, Source> sources;
        if (msg.contains("s") && msg["s"].is_array()) {
            for (const auto& entry : msg["s"]) {
                if (entry.is_object() && entry.contains("id")) {
                    sources[entry["id"].get<uint16_t>()] = ReadSource(entry);
                }
            }
        }
        g_audio.SetSources(std::move(sources));
        g_audio.SetSelfMegaphone(msg.value("mg", false));
        if (msg.contains("tone") && msg["tone"].is_object()) {
            g_audio.SetTone(true, ReadSource(msg["tone"]));
        } else {
            g_audio.SetTone(false, {});
        }
    }
}

void OnWsState(bool connected) {
    g_gameConnected = connected;
    g_audio.SetActive(connected);
    RunOnMainThread([connected] {
        Log(connected ? "Spiel verbunden" : "Spiel getrennt");
        connected ? SendState() : LeaveChannel();
    });
}

}  // namespace

PLUGINS_EXPORTDLL const char* ts3plugin_name() { return "Chapter V Voice"; }
PLUGINS_EXPORTDLL const char* ts3plugin_version() { return CV_VOICE_VERSION; }
PLUGINS_EXPORTDLL int ts3plugin_apiVersion() { return kApiVersion; }
PLUGINS_EXPORTDLL const char* ts3plugin_author() { return "phiomet"; }
PLUGINS_EXPORTDLL const char* ts3plugin_description() {
    return "Positionsabhängige Sprache für den Rollenspielserver.";
}
PLUGINS_EXPORTDLL void ts3plugin_setFunctionPointers(const struct TS3Functions funcs) { ts3 = funcs; }

PLUGINS_EXPORTDLL void ts3plugin_registerPluginID(const char* id) { g_pluginId = id; }

PLUGINS_EXPORTDLL void ts3plugin_freeMemory(void* data) { free(data); }

// Version für andere sichtbar über CLIENT_META_DATA; das Feld teilen sich alle Plugins, daher nur der eigene Abschnitt
namespace {
constexpr const char* kMetaOpen = "<cv_voice>";
constexpr const char* kMetaClose = "</cv_voice>";

std::string MetaVersion(const std::string& meta) {
    size_t start = meta.find(kMetaOpen);
    if (start == std::string::npos) {
        return {};
    }
    start += strlen(kMetaOpen);
    size_t end = meta.find(kMetaClose, start);
    return end == std::string::npos ? std::string{} : meta.substr(start, end - start);
}

std::string ClientMeta(uint64 schid, anyID clientId) {
    char* meta = nullptr;
    if (ts3.getClientVariableAsString(schid, clientId, CLIENT_META_DATA, &meta) != ERROR_ok || !meta) {
        return {};
    }
    std::string result = meta;
    ts3.freeMemory(meta);
    return result;
}

void PublishVersion(uint64 schid) {
    anyID self = 0;
    if (ts3.getClientID(schid, &self) != ERROR_ok) {
        return;
    }
    std::string meta = ClientMeta(schid, self);
    if (MetaVersion(meta) == CV_VOICE_VERSION) {
        return;
    }
    size_t start = meta.find(kMetaOpen);
    if (start != std::string::npos) {
        size_t end = meta.find(kMetaClose, start);
        meta.erase(start, end == std::string::npos ? std::string::npos : end + strlen(kMetaClose) - start);
    }
    meta += std::string(kMetaOpen) + CV_VOICE_VERSION + kMetaClose;
    ts3.setClientSelfVariableAsString(schid, CLIENT_META_DATA, meta.c_str());
    ts3.flushClientSelfUpdates(schid, nullptr);
}
}

PLUGINS_EXPORTDLL const char* ts3plugin_infoTitle() { return "Chapter V Voice"; }

PLUGINS_EXPORTDLL void ts3plugin_infoData(uint64 schid, uint64 id, enum PluginItemType type, char** data) {
    *data = nullptr;
    if (type != PLUGIN_CLIENT) {
        return;
    }
    std::string version = MetaVersion(ClientMeta(schid, static_cast<anyID>(id)));
    std::string text = "Version: " + (version.empty() ? std::string("nicht aktiv") : version);
    *data = static_cast<char*>(malloc(text.size() + 1));
    if (*data) {
        memcpy(*data, text.c_str(), text.size() + 1);
    }
}

PLUGINS_EXPORTDLL void ts3plugin_onUpdateClientEvent(uint64 schid, anyID clientId, anyID, const char*, const char*) {
    ts3.requestInfoUpdate(schid, PLUGIN_CLIENT, clientId);
}

PLUGINS_EXPORTDLL int ts3plugin_offersConfigure() { return PLUGIN_OFFERS_CONFIGURE_NEW_THREAD; }

PLUGINS_EXPORTDLL void ts3plugin_configure(void*, void*) {
    int ears[3];
    {
        std::lock_guard lock(g_earMutex);
        std::copy(g_ears, g_ears + 3, ears);
    }
    if (!EditEars(ears)) {
        return;
    }
    {
        std::lock_guard lock(g_earMutex);
        std::copy(ears, ears + 3, g_ears);
    }
    RunOnMainThread([] {
        SaveEars();
        ApplyEars();
    });
}

PLUGINS_EXPORTDLL void ts3plugin_initMenus(struct PluginMenuItem*** menuItems, char** menuIcon) {
    constexpr int kCount = 9;
    *menuItems = (struct PluginMenuItem**)malloc(sizeof(struct PluginMenuItem*) * (kCount + 1));
    for (int i = 0; i < kCount; ++i) {
        auto* item = (struct PluginMenuItem*)malloc(sizeof(struct PluginMenuItem));
        item->type = PLUGIN_MENU_TYPE_GLOBAL;
        item->id = i + 1;
        std::string text = std::string(kOutputs[i / 3]) + ": " + kChoices[i % 3];
        strncpy_s(item->text, sizeof(item->text), text.c_str(), _TRUNCATE);
        item->icon[0] = '\0';
        (*menuItems)[i] = item;
    }
    (*menuItems)[kCount] = nullptr;
    *menuIcon = nullptr;
}

PLUGINS_EXPORTDLL void ts3plugin_onMenuItemEvent(uint64, enum PluginMenuType type, int menuItemID, uint64) {
    if (type != PLUGIN_MENU_TYPE_GLOBAL || menuItemID < 1 || menuItemID > 9) {
        return;
    }
    {
        std::lock_guard lock(g_earMutex);
        g_ears[(menuItemID - 1) / 3] = (menuItemID - 1) % 3 - 1;
    }
    SaveEars();
    ApplyEars();
}

PLUGINS_EXPORTDLL int ts3plugin_init() {
    LoadEars();
    ApplyEars();
    if (!CreateMainWindow()) {
        Log("Nachrichtenfenster konnte nicht angelegt werden", LogLevel_ERROR);
        return 1;
    }
    if (!g_ws.Start(kPort, OnMessage, OnWsState)) {
        DestroyMainWindow();
        Log("Port " + std::to_string(kPort) + " belegt, Plugin nicht gestartet", LogLevel_ERROR);
        return 1;
    }
    Log("Lauscht auf 127.0.0.1:" + std::to_string(kPort));
    if (Connection() != 0) {
        PublishVersion(Connection());
    }
    return 0;
}

PLUGINS_EXPORTDLL void ts3plugin_shutdown() {
    g_ws.Stop();
    g_audio.SetActive(false);
    DestroyMainWindow();
}

PLUGINS_EXPORTDLL void ts3plugin_onConnectStatusChangeEvent(uint64 schid, int newStatus, unsigned int) {
    if (newStatus == STATUS_CONNECTION_ESTABLISHED) {
        PublishVersion(schid);
    }
    if (newStatus == STATUS_CONNECTION_ESTABLISHED || newStatus == STATUS_DISCONNECTED) {
        ApplyEars();
        SendState();
    }
}

PLUGINS_EXPORTDLL void ts3plugin_currentServerConnectionChanged(uint64) { SendState(); }

// Eigener Wechsel aus dem Ingame-Channel während des Spiels: sofort zurück. Verschiebt ein anderer
// (etwa ein Admin in ein Gespräch), bleibt der Client dort und bekommt nur den passenden Namen.
PLUGINS_EXPORTDLL void ts3plugin_onClientMoveEvent(uint64 schid, anyID clientId, uint64, uint64 newChannel, int,
                                                   const char*) {
    if (!g_gameConnected || schid != Connection() || clientId != OwnClientId()) {
        return;
    }
    uint64 ingame = 0;
    std::string password;
    {
        std::lock_guard lock(g_nameMutex);
        ingame = g_ingameChannel;
        password = g_ingamePassword;
    }
    if (ingame != 0 && newChannel != ingame) {
        ts3.requestClientMove(schid, clientId, ingame, password.c_str(), kJoinReturnCode);
        return;
    }
    if (ingame != 0) {
        std::lock_guard lock(g_nameMutex);
        g_heldByOther = false;
        g_joinError.clear();
    }
    ApplyName(newChannel);
    SendState();
}

void MovedByOther(uint64 schid, anyID clientId, uint64 newChannel) {
    if (!g_gameConnected || schid != Connection() || clientId != OwnClientId()) {
        return;
    }
    {
        std::lock_guard lock(g_nameMutex);
        g_heldByOther = g_ingameChannel != 0 && newChannel != g_ingameChannel;
    }
    ApplyName(newChannel);
    SendState();
}

PLUGINS_EXPORTDLL void ts3plugin_onClientMoveMovedEvent(uint64 schid, anyID clientId, uint64, uint64 newChannel, int,
                                                        anyID, const char*, const char*, const char*) {
    MovedByOther(schid, clientId, newChannel);
}

PLUGINS_EXPORTDLL void ts3plugin_onClientKickFromChannelEvent(uint64 schid, anyID clientId, uint64, uint64 newChannel,
                                                              int, anyID, const char*, const char*, const char*) {
    MovedByOther(schid, clientId, newChannel);
}

// Fehlgeschlagener Wechsel in den Ingame-Channel (falsches Passwort, fehlende Rechte)
PLUGINS_EXPORTDLL int ts3plugin_onServerErrorEvent(uint64, const char* errorMessage, unsigned int error,
                                                   const char* returnCode, const char*) {
    if (!returnCode || std::string(returnCode) != kJoinReturnCode) {
        return 0;
    }
    if (error != ERROR_ok) {
        Log(std::string("Wechsel in den Ingame-Channel abgelehnt: ") + (errorMessage ? errorMessage : ""),
            LogLevel_WARNING);
        {
            std::lock_guard lock(g_nameMutex);
            g_joinError = "denied";
        }
        SendState();
        return 0;
    }
    return 1;
}

PLUGINS_EXPORTDLL void ts3plugin_onTalkStatusChangeEvent(uint64 schid, int status, int, anyID clientId) {
    if (schid == Connection() && clientId == OwnClientId()) {
        g_audio.SetSelfTalking(status == STATUS_TALKING);
        g_ws.Send(json{{"t", "talk"}, {"on", status == STATUS_TALKING}}.dump());
    }
}

PLUGINS_EXPORTDLL void ts3plugin_onEditPostProcessVoiceDataEvent(uint64 schid, anyID clientId, short* samples, int sampleCount,
                                                                 int channels, const unsigned int* speakers, unsigned int* fillMask) {
    if (g_gameConnected && schid == Connection()) {
        g_audio.ProcessSpeaker(clientId, samples, sampleCount, channels, speakers, fillMask);
    }
}

PLUGINS_EXPORTDLL void ts3plugin_onEditMixedPlaybackVoiceDataEvent(uint64 schid, short* samples, int sampleCount, int channels,
                                                                   const unsigned int* speakers, unsigned int* fillMask) {
    if (g_gameConnected && schid == Connection()) {
        g_audio.MixTone(samples, sampleCount, channels, speakers, fillMask);
        g_audio.MixSelf(samples, sampleCount, channels, speakers, fillMask);
    }
}

PLUGINS_EXPORTDLL void ts3plugin_onEditCapturedVoiceDataEvent(uint64 schid, short* samples, int sampleCount, int channels,
                                                              int*) {
    if (g_gameConnected && schid == Connection()) {
        g_audio.CaptureSelf(samples, sampleCount, channels);
    }
}
