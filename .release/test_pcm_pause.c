/* Exercise the real PCM queue with SDL's dummy driver. Build with the
 * hotdex include paths, -DSDL_MAIN_HANDLED -DRECOMP_GUEST_BASE=1 -O2 -flto -lSDL2. */
#undef NDEBUG
#include <assert.h>
#include "hle_alsa.c"

static void open_pcm(Pcm *p)
{
    SDL_AudioSpec want = {0};
    want.freq = 48000; want.channels = 6;
    want.format = AUDIO_S16LSB; want.samples = 512;
    p->device = SDL_OpenAudioDevice(NULL, 0, &want, NULL, 0);
    assert(p->device);
    p->channels = 6;
    p->capacity = 5120;
}

int main(void)
{
    SDL_SetMainReady();
    SDL_setenv("SDL_AUDIODRIVER", "dummy", 1);
    SDL_setenv("SDL_AUDIO_DRIVER", "dummy", 1);
    assert(SDL_Init(SDL_INIT_AUDIO) == 0);
    Pcm *p = &g_pcm[0];
    open_pcm(p);
    alsa_pause_output(1);
    alsa_pause_output(0);
    assert(SDL_GetAudioDeviceStatus(p->device) == SDL_AUDIO_PAUSED);
    for (int i = 0; i < 10; ++i) {
        short pcm_block[6*5120] = {1};
        alsa_pause_output(1);
        set_playback(p, 1);
        assert(SDL_QueueAudio(p->device, pcm_block, sizeof pcm_block) == 0);
        SDL_Delay(50);
        assert(!available(p));
        assert(SDL_GetQueuedAudioSize(p->device) == sizeof pcm_block);
        alsa_pause_output(0);
        for (int tick = 0; tick < 100 && SDL_GetQueuedAudioSize(p->device) == sizeof pcm_block; ++tick)
            SDL_Delay(2);
        alsa_pause_output(1);
        unsigned size = SDL_GetQueuedAudioSize(p->device);
        assert(size < sizeof pcm_block && size > 0);
        SDL_Delay(40);
        assert(size == SDL_GetQueuedAudioSize(p->device));
        set_playback(p, 0);
        SDL_ClearQueuedAudio(p->device);
        alsa_pause_output(0);
        assert(SDL_GetAudioDeviceStatus(p->device) == SDL_AUDIO_PAUSED);
    }
    set_playback(p, 1);
    alsa_pause_output(1);
    close_playback(p);
    open_pcm(p);
    alsa_pause_output(0);
    assert(SDL_GetAudioDeviceStatus(p->device) == SDL_AUDIO_PAUSED);
    close_playback(p);
    SDL_Quit();
    puts("PASS six-channel pause, queued samples, resume, drop, close and reopen");
}
