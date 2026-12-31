
uint8 AudioDevice::contextInitialized;

SDL_AudioDeviceID AudioDevice::device;
SDL_AudioSpec AudioDevice::deviceSpec;

bool32 AudioDevice::Init()
{
    SDL_InitSubSystem(SDL_INIT_AUDIO);
    if (!contextInitialized) {
        contextInitialized = true;
        InitAudioChannels();
    }

    SDL_AudioSpec want;
    SDL_zero(want); // (was left uninitialised: userdata/padding/size held garbage)
    want.freq     = AUDIO_FREQUENCY;
    want.format   = AUDIO_F32SYS;
    want.samples  = MIX_BUFFER_SIZE / AUDIO_CHANNELS;
    want.channels = AUDIO_CHANNELS;
    want.callback = AudioCallback;

    audioState = false;
    if ((device = SDL_OpenAudioDevice(nullptr, 0, &want, &deviceSpec, SDL_AUDIO_ALLOW_SAMPLES_CHANGE)) > 0) {
        SDL_PauseAudioDevice(device, SDL_FALSE);
        audioState = true;
        PrintLog(PRINT_NORMAL, "Audio device opened (%s): %d Hz, %d channels, %d samples", SDL_GetCurrentAudioDriver(), deviceSpec.freq,
                 deviceSpec.channels, deviceSpec.samples);
    }
    else {
        PrintLog(PRINT_NORMAL, "ERROR: Unable to open audio device!");
        PrintLog(PRINT_NORMAL, "ERROR: %s", SDL_GetError());
    }

    return true;
}

#if RETRO_PLATFORM == RETRO_iOS
// iOS: after a phone call, Siri, another app taking the audio session, or coming back from the background,
// make sure the session is active again and the device is running (SDL only pauses on interruption).
void AudioDevice::Resume()
{
    if (!device)
        return;
    iOS_ActivateAudioSession();
    SDL_PauseAudioDevice(device, SDL_FALSE);
}
#endif

void AudioDevice::Release()
{
    SDL_PauseAudioDevice(device, SDL_TRUE);

    LockAudioDevice();
    AudioDeviceBase::Release();
    UnlockAudioDevice();

    SDL_CloseAudioDevice(device);
    SDL_QuitSubSystem(SDL_INIT_AUDIO);
}

void AudioDevice::InitAudioChannels()
{
    AudioDeviceBase::InitAudioChannels();
}

void AudioDevice::AudioCallback(void *data, uint8 *stream, int32 len)
{
    (void)data; // Unused

    AudioDevice::ProcessAudioMixing(stream, len / sizeof(SAMPLE_FORMAT));
}
