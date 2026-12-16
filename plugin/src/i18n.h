#pragma once

#include <windows.h>

struct Texts {
    const char* description;
    const char* inactive;
    const char* outputs[3];
    const char* choices[3];
    const wchar_t* settingsTitle;
    const wchar_t* settingsQuestion;
    const wchar_t* outputsW[3];
    const wchar_t* choicesW[3];
    const wchar_t* save;
    const wchar_t* cancel;
};

// Deutsch bei deutscher Windows-Oberfläche, sonst Englisch
inline const Texts& T() {
    static const Texts de{
        "Positionsabhängige Sprache, Telefon und Funk für FiveM.",
        "nicht aktiv",
        {"Telefon", "Funk Kanal 1", "Funk Kanal 2"},
        {"linkes Ohr", "beide Ohren", "rechtes Ohr"},
        L"Chapter V Voice – Einstellungen",
        L"Auf welchem Ohr hörst du was?",
        {L"Telefon", L"Funk Kanal 1", L"Funk Kanal 2"},
        {L"Linkes Ohr", L"Beide Ohren", L"Rechtes Ohr"},
        L"Speichern",
        L"Abbrechen",
    };
    static const Texts en{
        "Proximity voice, phone and radio for FiveM.",
        "not active",
        {"Phone", "Radio channel 1", "Radio channel 2"},
        {"left ear", "both ears", "right ear"},
        L"Chapter V Voice – Settings",
        L"Which ear hears what?",
        {L"Phone", L"Radio channel 1", L"Radio channel 2"},
        {L"Left ear", L"Both ears", L"Right ear"},
        L"Save",
        L"Cancel",
    };
    static const bool german = PRIMARYLANGID(GetUserDefaultUILanguage()) == LANG_GERMAN;
    return german ? de : en;
}
