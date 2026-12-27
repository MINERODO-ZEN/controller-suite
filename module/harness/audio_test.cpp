// Plays four game sounds on the DualSense's haptic channels.
// audio_test <folder with the WAV files> [check | <sound> <times> [pan]]
// check: print the filtered levels only, no device. <sound>: pistol, shotgun, explosion or "pistol reload"
// pan: -1 left to 1 right, or "sweep" for left, centre, right
#include "../src/audio.h"

#include <windows.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>

int main(int argc, char** argv) {
    if (argc < 2) return 1;
    bool check = argc == 3, sweep = argc > 4 && std::string(argv[4]) == "sweep";
    float pan = argc > 4 && !sweep ? float(atof(argv[4])) : 0;
    struct Item { const char *file, *label; bool clicks; float seconds, cutoff, gain; int times, gap; audio::Clip clip; } items[] = {
        {"pistol_fire2.wav", "pistol", false, 0.18f, 160, 0.8f, 3, 500, {}},
        {"shotgun_fire7.wav", "shotgun", false, 0.35f, 160, 0.8f, 2, 900, {}},
        {"explode3.wav", "explosion", false, 1.0f, 200, 0.72f, 1, 2000, {}},
        {"pistol_reload1.wav", "pistol reload", true, 0, 0, 0.8f, 2, 1500, {}},
    };
    for (Item& item : items) {
        std::ifstream f(std::string(argv[1]) + "/" + item.file, std::ios::binary);
        std::vector<uint8_t> d((std::istreambuf_iterator<char>(f)), {});
        auto wav = audio::DecodeWav(d.data(), d.size());
        if (wav.empty()) { printf("cannot read %s\n", item.file); return 1; }
        item.clip = item.clicks ? audio::MakeClicks(wav, 150) : audio::MakePunch(wav, item.cutoff, item.seconds);
        const auto& a = *item.clip;
        printf("%-14s %.2f s, level per 50 ms:", item.label, a.size() / float(audio::kRate));
        for (size_t i = 0; i < a.size(); i += 2400) {
            float sum = 0; size_t end = std::min(a.size(), i + 2400);
            for (size_t k = i; k < end; k++) sum += a[k] * a[k];
            printf(" %.2f", std::sqrt(sum / (end - i)));
        }
        printf("\n");
    }
    if (check) return 0;
    std::string status;
    audio::Open();
    while (audio::GetState() == audio::State::Opening) Sleep(5);
    bool ok = audio::GetState(&status) == audio::State::Running;
    printf("%s\n", status.c_str()); fflush(stdout);
    if (!ok) return 1;
    Sleep(3000);
    for (Item& item : items) {
        if (argc > 3) {
            if (std::string(argv[2]) != item.label) continue;
            item.times = std::clamp(atoi(argv[3]), 1, 20);
        }
        printf("%s x%d\n", item.label, item.times); fflush(stdout);
        for (int i = 0; i < item.times; i++) {
            if (sweep) pan = float(i % 3 - 1);
            audio::Play(item.clip, item.gain, pan);
            Sleep(item.gap);
        }
        Sleep(700);
    }
    bool failed = audio::GetState() != audio::State::Running;
    audio::Close();
    printf(failed ? "the device went away\n" : "done\n");
    return failed;
}
