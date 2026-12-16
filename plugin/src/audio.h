#pragma once

#include <cstdint>
#include <unordered_map>

// Position relativ zum Hörer in Metern: x rechts, y vorne, z oben
struct Source {
    float x = 0, y = 0, z = 0;
    // 0 = nicht über die Nähe hörbar (z. B. nur Anrufpartner)
    float range = 8.0f;
    // Anrufpartner: Lautstärke 0..1, mittig und mit Telefonklang, unabhängig von der Position
    float phone = 0.0f;
    // Über die Position hörbar, aber mit Telefonklang (Handy-Lautsprecher eines Umstehenden)
    bool filtered = false;
    // Funk: Lautstärke 0..1, Kanal 1 oder 2 (Ohr laut Einstellung), Rauschen 0..1 nach Empfang
    float radio = 0.0f;
    int channel = 1;
    float noise = 0.0f;
    // Dämpfung durch Wände, geschlossene Fahrzeuge oder Wasser: 0 frei bis 1 stark gedämpft
    float muffle = 0.0f;
    // Über ein Megafon: Nähe-Stimme blechern und übersteuert
    bool megaphone = false;
};

class Audio {
public:
    // active = Spiel verbunden; nur dann wird gefiltert, sonst bleibt TeamSpeak unverändert
    void SetActive(bool active);
    void SetSources(std::unordered_map<uint16_t, Source> sources);
    void SetTone(bool enabled, const Source& tone);
    // Ohr je Ausgabe: -1 links, 0 beide, 1 rechts
    void SetEars(int phone, int radio1, int radio2);

    void ProcessSpeaker(uint16_t clientId, short* samples, int sampleCount, int channels,
                        const unsigned int* speakers, unsigned int* fillMask);
    void MixTone(short* samples, int sampleCount, int channels, const unsigned int* speakers,
                 unsigned int* fillMask);
    // Eigenes Megafon: die eigene Stimme mit Megafonklang mithören, so wie sie bei den anderen ankommt
    void SetSelfMegaphone(bool on);
    // Sprechstatus aus TeamSpeak: nur mithören, solange die eigene Stimme wirklich gesendet wird
    void SetSelfTalking(bool talking);
    void CaptureSelf(const short* samples, int sampleCount, int channels);
    void MixSelf(short* samples, int sampleCount, int channels, const unsigned int* speakers,
                 unsigned int* fillMask);
};

extern Audio g_audio;
