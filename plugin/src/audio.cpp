#include "audio.h"

#include <algorithm>
#include <cmath>
#include <deque>
#include <mutex>
#include <vector>

#include "teamspeak/public_definitions.h"

Audio g_audio;

namespace {

constexpr float kPi = 3.14159265f;
constexpr int kSampleRate = 48000;

std::mutex g_mutex;
bool g_active = false;
std::unordered_map<uint16_t, Source> g_sources;
bool g_toneOn = false;
Source g_tone;
double g_tonePhase = 0;
long long g_toneSample = 0;

struct Gains {
    float left = 0, right = 0;
};

// Biquad nach RBJ, Zustand je Sprecher, damit die Blöcke nahtlos aneinander anschließen
struct Biquad {
    float b0 = 1, b1 = 0, b2 = 0, a1 = 0, a2 = 0;
    float x1 = 0, x2 = 0, y1 = 0, y2 = 0;

    static Biquad Make(bool highpass, float freq) {
        float w = 2.0f * kPi * freq / kSampleRate;
        float alpha = std::sin(w) / (2.0f * 0.7071f);
        float c = std::cos(w);
        float a0 = 1.0f + alpha;
        Biquad f;
        if (highpass) {
            f.b0 = (1.0f + c) / 2.0f / a0;
            f.b1 = -(1.0f + c) / a0;
        } else {
            f.b0 = (1.0f - c) / 2.0f / a0;
            f.b1 = (1.0f - c) / a0;
        }
        f.b2 = f.b0;
        f.a1 = -2.0f * c / a0;
        f.a2 = (1.0f - alpha) / a0;
        return f;
    }

    float Run(float x) {
        float y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
        x2 = x1;
        x1 = x;
        y2 = y1;
        y1 = y;
        return y;
    }
};

// Telefonklang: Band 300-3400 Hz wie im Festnetz, leicht übersteuert
// Telefonklang: Band 300-3400 Hz wie im Festnetz, leicht übersteuert
struct PhoneFilter {
    Biquad hp1 = Biquad::Make(true, 300.0f), hp2 = Biquad::Make(true, 300.0f);
    Biquad lp1 = Biquad::Make(false, 3400.0f), lp2 = Biquad::Make(false, 3400.0f);

    float Run(float x) {
        float y = lp2.Run(lp1.Run(hp2.Run(hp1.Run(x))));
        return 32767.0f * std::tanh(1.6f * y / 32767.0f);
    }
};

// Funkklang: schmaler als Telefon, stärker übersteuert, dazu Rauschen je nach Empfang
struct RadioFilter {
    Biquad hp1 = Biquad::Make(true, 450.0f), hp2 = Biquad::Make(true, 450.0f);
    Biquad lp1 = Biquad::Make(false, 2800.0f), lp2 = Biquad::Make(false, 2800.0f);
    uint32_t seed = 22222;

    float Run(float x, float noise) {
        seed = seed * 1664525u + 1013904223u;
        float white = ((seed >> 8) / 8388608.0f - 1.0f) * 6000.0f * noise;
        // Schlechter Empfang: Stimme wird leiser und kratziger, das Rauschen lauter
        float y = lp2.Run(lp1.Run(hp2.Run(hp1.Run(x * (1.0f - 0.5f * noise) + white))));
        return 32767.0f * std::tanh((2.5f + 2.0f * noise) * y / 32767.0f);
    }
};

// Megafon: schmales, mittenlastiges Band und kräftig übersteuert
struct MegaphoneFilter {
    Biquad hp1 = Biquad::Make(true, 600.0f), hp2 = Biquad::Make(true, 600.0f);
    Biquad lp1 = Biquad::Make(false, 4000.0f), lp2 = Biquad::Make(false, 4000.0f);

    float Run(float x) {
        float y = lp2.Run(lp1.Run(hp2.Run(hp1.Run(x))));
        return 32767.0f * std::tanh(3.0f * y / 32767.0f);
    }
};

// Dämpfung: Tiefpass, dessen Grenzfrequenz mit der Stärke sinkt; Koeffizienten nur bei Änderung neu,
// der Filterzustand bleibt erhalten, damit es beim Wechsel nicht knackt
struct MuffleFilter {
    Biquad lp1, lp2;
    float level = 0.0f;

    float Run(float x, float target) {
        if (target != level) {
            level = target;
            float freq = 3500.0f * std::pow(400.0f / 3500.0f, level);
            Biquad n = Biquad::Make(false, freq);
            lp1.b0 = lp2.b0 = n.b0;
            lp1.b1 = lp2.b1 = n.b1;
            lp1.b2 = lp2.b2 = n.b2;
            lp1.a1 = lp2.a1 = n.a1;
            lp1.a2 = lp2.a2 = n.a2;
        }
        if (level <= 0.0f) return x;
        return lp2.Run(lp1.Run(x)) * (1.0f - 0.55f * level);
    }
};

struct SpeakerFilters {
    PhoneFilter phone;
    RadioFilter radio;
    MegaphoneFilter megaphone;
    MuffleFilter muffle;
};

std::unordered_map<uint16_t, SpeakerFilters> g_filters;

std::mutex g_selfMutex;
bool g_selfMegaphone = false;
bool g_selfTalking = false;
std::deque<float> g_selfBuffer;
MegaphoneFilter g_selfFilter;
// Höchstens so viel eigene Stimme puffern, sonst wächst die Verzögerung
constexpr size_t kSelfMaxBuffered = kSampleRate / 25;
constexpr float kSelfGain = 0.6f;
int g_earPhone = 1, g_earRadio1 = -1, g_earRadio2 = 1;

Gains Ear(int ear, float volume) {
    if (ear < 0) return {volume, 0};
    if (ear > 0) return {0, volume};
    return {volume * 0.7071f, volume * 0.7071f};
}

// Lautstärke fällt bis zur Reichweite auf 0, Panorama mit gleicher Leistung links/rechts
Gains Spatialize(const Source& s) {
    float dist = std::sqrt(s.x * s.x + s.y * s.y + s.z * s.z);
    if (dist >= s.range) {
        return {};
    }
    float volume = std::pow(1.0f - dist / s.range, 1.5f);
    float horizontal = std::sqrt(s.x * s.x + s.y * s.y);
    float pan = horizontal > 0.05f ? std::clamp(s.x / horizontal, -1.0f, 1.0f) : 0.0f;
    // Hinter dem Hörer etwas leiser, damit vorne/hinten unterscheidbar bleibt
    if (s.y < 0 && horizontal > 0.05f) {
        volume *= 1.0f - 0.3f * (-s.y / horizontal);
    }
    float angle = (pan + 1.0f) * kPi / 4.0f;
    return {volume * std::cos(angle), volume * std::sin(angle)};
}

short Clip(float v) {
    return (short)std::clamp(v, -32768.0f, 32767.0f);
}

void WriteStereo(short* samples, int sampleCount, int channels, const unsigned int* speakers,
                 unsigned int* fillMask, const float* mono, Gains g, bool add) {
    int left = -1, right = -1;
    for (int c = 0; c < channels; ++c) {
        if (speakers[c] == SPEAKER_FRONT_LEFT) left = c;
        if (speakers[c] == SPEAKER_FRONT_RIGHT) right = c;
    }
    if (left < 0 || right < 0) {
        return;
    }
    // Nicht gefüllte Kanäle enthalten keine gültigen Daten und zählen beim Mischen als Stille
    bool leftFilled = *fillMask & SPEAKER_FRONT_LEFT;
    bool rightFilled = *fillMask & SPEAKER_FRONT_RIGHT;
    for (int i = 0; i < sampleCount; ++i) {
        short* frame = samples + i * channels;
        if (add) {
            frame[left] = Clip((leftFilled ? frame[left] : 0) + mono[i] * g.left);
            frame[right] = Clip((rightFilled ? frame[right] : 0) + mono[i] * g.right);
        } else {
            for (int c = 0; c < channels; ++c) frame[c] = 0;
            frame[left] = Clip(mono[i] * g.left);
            frame[right] = Clip(mono[i] * g.right);
        }
    }
    if (add) {
        *fillMask |= SPEAKER_FRONT_LEFT | SPEAKER_FRONT_RIGHT;
    } else {
        *fillMask = SPEAKER_FRONT_LEFT | SPEAKER_FRONT_RIGHT;
    }
}

}  // namespace

void Audio::SetActive(bool active) {
    std::lock_guard lock(g_mutex);
    g_active = active;
    if (!active) {
        g_sources.clear();
        g_toneOn = false;
    }
    if (!active) {
        SetSelfMegaphone(false);
    }
}

void Audio::SetSources(std::unordered_map<uint16_t, Source> sources) {
    std::lock_guard lock(g_mutex);
    g_sources = std::move(sources);
    for (auto it = g_filters.begin(); it != g_filters.end();) {
        it = g_sources.count(it->first) ? std::next(it) : g_filters.erase(it);
    }
}

void Audio::SetTone(bool enabled, const Source& tone) {
    std::lock_guard lock(g_mutex);
    g_toneOn = enabled;
    g_tone = tone;
}

void Audio::SetEars(int phone, int radio1, int radio2) {
    std::lock_guard lock(g_mutex);
    g_earPhone = std::clamp(phone, -1, 1);
    g_earRadio1 = std::clamp(radio1, -1, 1);
    g_earRadio2 = std::clamp(radio2, -1, 1);
}

void Audio::ProcessSpeaker(uint16_t clientId, short* samples, int sampleCount, int channels,
                           const unsigned int* speakers, unsigned int* fillMask) {
    int left = -1, right = -1;
    for (int c = 0; c < channels; ++c) {
        if (speakers[c] == SPEAKER_FRONT_LEFT) left = c;
        if (speakers[c] == SPEAKER_FRONT_RIGHT) right = c;
    }
    std::lock_guard lock(g_mutex);
    if (!g_active) {
        return;
    }
    auto it = g_sources.find(clientId);
    if (it == g_sources.end() || left < 0 || right < 0) {
        *fillMask = 0;
        return;
    }
    const Source& s = it->second;
    Gains near = s.range > 0 ? Spatialize(s) : Gains{};
    float phone = std::clamp(s.phone, 0.0f, 1.0f);
    float radio = std::clamp(s.radio, 0.0f, 1.0f);
    Gains phoneGains = Ear(g_earPhone, phone);
    Gains radioGains = Ear(s.channel == 2 ? g_earRadio2 : g_earRadio1, radio);
    float noise = std::clamp(s.noise, 0.0f, 1.0f);
    float muffle = std::clamp(s.muffle, 0.0f, 1.0f);
    if (near.left + near.right + phone + radio <= 0.0001f) {
        *fillMask = 0;
        return;
    }
    SpeakerFilters& f = g_filters[clientId];
    for (int i = 0; i < sampleCount; ++i) {
        short* frame = samples + i * channels;
        float sum = 0;
        int used = 0;
        for (int c = 0; c < channels; ++c) {
            if (*fillMask & speakers[c]) {
                sum += frame[c];
                ++used;
            }
        }
        float mono = used ? sum / used : 0;
        float phoned = (phone > 0 || s.filtered) ? f.phone.Run(mono) : 0;
        float radioed = radio > 0 ? f.radio.Run(mono, noise) : 0;
        float dry = s.filtered ? phoned : s.megaphone ? f.megaphone.Run(mono) : mono;
        dry = f.muffle.Run(dry, muffle);
        float l = dry * near.left + phoned * phoneGains.left + radioed * radioGains.left;
        float r = dry * near.right + phoned * phoneGains.right + radioed * radioGains.right;
        for (int c = 0; c < channels; ++c) frame[c] = 0;
        frame[left] = Clip(l);
        frame[right] = Clip(r);
    }
    *fillMask = SPEAKER_FRONT_LEFT | SPEAKER_FRONT_RIGHT;
}

// Testton für den Machbarkeitstest: kurze 440-Hz-Pieptöne an einer festen Stelle der Spielwelt
void Audio::MixTone(short* samples, int sampleCount, int channels, const unsigned int* speakers,
                    unsigned int* fillMask) {
    Gains g;
    {
        std::lock_guard lock(g_mutex);
        if (!g_active || !g_toneOn) {
            return;
        }
        g = Spatialize(g_tone);
    }
    std::vector<float> mono(sampleCount);
    for (int i = 0; i < sampleCount; ++i) {
        bool beep = (g_toneSample % kSampleRate) < kSampleRate / 4;
        mono[i] = beep ? 9000.0f * (float)std::sin(g_tonePhase) : 0.0f;
        g_tonePhase += 2.0 * kPi * 440.0 / kSampleRate;
        if (g_tonePhase > 2.0 * kPi) g_tonePhase -= 2.0 * kPi;
        ++g_toneSample;
    }
    if (g.left > 0.0001f || g.right > 0.0001f) {
        WriteStereo(samples, sampleCount, channels, speakers, fillMask, mono.data(), g, true);
    }
}

void Audio::SetSelfMegaphone(bool on) {
    std::lock_guard lock(g_selfMutex);
    if (g_selfMegaphone != on) {
        g_selfMegaphone = on;
        g_selfBuffer.clear();
    }
}

void Audio::SetSelfTalking(bool talking) {
    std::lock_guard lock(g_selfMutex);
    g_selfTalking = talking;
}

void Audio::CaptureSelf(const short* samples, int sampleCount, int channels) {
    std::lock_guard lock(g_selfMutex);
    if (!g_selfMegaphone || !g_selfTalking || channels < 1) {
        return;
    }
    for (int i = 0; i < sampleCount; ++i) {
        float sum = 0;
        for (int c = 0; c < channels; ++c) sum += samples[i * channels + c];
        g_selfBuffer.push_back(sum / channels);
    }
    while (g_selfBuffer.size() > kSelfMaxBuffered) g_selfBuffer.pop_front();
}

void Audio::MixSelf(short* samples, int sampleCount, int channels, const unsigned int* speakers,
                    unsigned int* fillMask) {
    std::vector<float> mono;
    {
        std::lock_guard lock(g_selfMutex);
        if (!g_selfMegaphone || g_selfBuffer.empty()) {
            return;
        }
        mono.resize(sampleCount, 0.0f);
        int n = std::min<int>(sampleCount, (int)g_selfBuffer.size());
        for (int i = 0; i < n; ++i) {
            mono[i] = g_selfFilter.Run(g_selfBuffer.front());
            g_selfBuffer.pop_front();
        }
    }
    float g = kSelfGain * 0.7071f;
    WriteStereo(samples, sampleCount, channels, speakers, fillMask, mono.data(), Gains{g, g}, true);
}
