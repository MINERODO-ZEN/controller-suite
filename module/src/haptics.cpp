// DualSense audio haptics over Bluetooth: stereo int8 PCM at 3 kHz in HID output report 0x32.
// Report format documented by SAxense (https://apps.sdore.me/SAxense).
#include "consuite.h"

#include <atomic>
#include <cmath>
#include <cstring>
#include <mutex>
#include <thread>

constexpr int REPORT_SIZE = 142;
constexpr int FRAME_SAMPLES = 32;
constexpr int SAMPLE_RATE = 3000;
constexpr int MAX_VOICES = 16;
constexpr uint8_t BUFFER_LENGTH = 48;

struct Voice {
    float phase, step, left, right;
    int samplesLeft;
};

static Voice voices[MAX_VOICES];
static std::mutex voiceLock;
static std::thread worker;
static std::atomic<bool> running{ false };
static std::atomic<unsigned> sent{ 0 }, failed{ 0 };
static std::atomic<double> maxGapMs{ 0 };
static SDL_hid_device* device;

static void Mix( uint8_t* out )
{
    std::lock_guard<std::mutex> guard( voiceLock );
    for ( int i = 0; i < FRAME_SAMPLES; ++i ) {
        float left = 0, right = 0;
        for ( Voice& voice : voices ) {
            if ( voice.samplesLeft <= 0 ) continue;
            const float s = std::sin( voice.phase );
            left += s * voice.left;
            right += s * voice.right;
            voice.phase = std::fmod( voice.phase + voice.step, 6.2831853f );
            --voice.samplesLeft;
        }
        left = std::fmax( -1.0f, std::fmin( 1.0f, left ) );
        right = std::fmax( -1.0f, std::fmin( 1.0f, right ) );
        out[i * 2] = uint8_t( int8_t( left * 127 ) );
        out[i * 2 + 1] = uint8_t( int8_t( right * 127 ) );
    }
}

static void Stream()
{
    SetThreadPriority( GetCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL );
    HANDLE timer = CreateWaitableTimerExW( nullptr, nullptr, 0x00000002 /* high resolution */, TIMER_ALL_ACCESS );
    if ( !timer ) timer = CreateWaitableTimerW( nullptr, FALSE, nullptr );

    LARGE_INTEGER freq, now;
    QueryPerformanceFrequency( &freq );
    QueryPerformanceCounter( &now );
    const double period = double( freq.QuadPart ) * FRAME_SAMPLES / SAMPLE_RATE;
    double next = double( now.QuadPart );
    double last = next;
    uint8_t sequence = 0, counter = 0;

    while ( running ) {
        uint8_t report[REPORT_SIZE] = { 0x32, uint8_t( sequence << 4 ), 0x91, 4, 0x66, BUFFER_LENGTH, BUFFER_LENGTH,
            counter++, 0x92, FRAME_SAMPLES * 2 };
        sequence = ( sequence + 1 ) & 0x0F;
        Mix( report + 10 );

        const uint8_t header = 0xA2;
        Uint32 crc = SDL_crc32( 0, &header, 1 );
        crc = SDL_crc32( crc, report, REPORT_SIZE - 4 );
        std::memcpy( report + REPORT_SIZE - 4, &crc, 4 );

        if ( SDL_hid_write( device, report, REPORT_SIZE ) < 0 ) ++failed;
        else ++sent;

        QueryPerformanceCounter( &now );
        const double gap = ( double( now.QuadPart ) - last ) * 1000.0 / double( freq.QuadPart );
        if ( gap > maxGapMs ) maxGapMs = gap;
        last = double( now.QuadPart );

        next += period;
        double wait = next - last;
        if ( wait < -4 * period ) { // stalled: drop the backlog
            next = last;
            wait = 0;
        }
        if ( wait > 0 ) {
            LARGE_INTEGER due;
            due.QuadPart = -LONGLONG( wait * 1e7 / double( freq.QuadPart ) );
            SetWaitableTimer( timer, &due, 0, nullptr, nullptr, FALSE );
            WaitForSingleObject( timer, 100 );
        }
    }
    CloseHandle( timer );
}

bool HapticsStart( SDL_Gamepad* pad, const char** error )
{
    if ( running ) return true;
    if ( SDL_GetGamepadType( pad ) != SDL_GAMEPAD_TYPE_PS5 ) {
        *error = "not a DualSense";
        return false;
    }
    if ( SDL_GetGamepadConnectionState( pad ) != SDL_JOYSTICK_CONNECTION_WIRELESS ) {
        *error = "not connected over Bluetooth";
        return false;
    }
    const char* path = SDL_GetGamepadPath( pad );
    if ( !path || SDL_hid_init() != 0 || !( device = SDL_hid_open_path( path ) ) ) {
        *error = SDL_GetError();
        return false;
    }
    sent = failed = 0;
    maxGapMs = 0;
    running = true;
    worker = std::thread( Stream );
    return true;
}

void HapticsStop()
{
    if ( !running ) return;
    running = false;
    worker.join();
    SDL_hid_close( device );
    SDL_hid_exit();
    device = nullptr;
}

bool HapticsTone( float freq, float left, float right, int ms )
{
    std::lock_guard<std::mutex> guard( voiceLock );
    for ( Voice& voice : voices ) {
        if ( voice.samplesLeft > 0 ) continue;
        voice = { 0, 6.2831853f * freq / SAMPLE_RATE, left, right, ms * SAMPLE_RATE / 1000 };
        return true;
    }
    return false;
}

HapticsStats HapticsGetStats()
{
    return { running, sent, failed, maxGapMs };
}
