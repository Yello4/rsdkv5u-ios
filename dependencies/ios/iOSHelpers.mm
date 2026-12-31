// iOS launcher helpers for the RSDKv5U iOS port.
//
// - Documents folder = the engine's user folder (data packs, Settings.ini, saves, mods, log.txt)
// - Finds the .rsdk data packs the player copied in with the Files app and lets them pick one
// - Explains where to put a pack when none is there
// - Rotates log.txt (previous run -> log-previous.txt) and writes a short header about the launch
//
// No game data is bundled with the app.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

#include "SDL.h"

#include <sys/utsname.h>
#include <string>
#include <vector>
#include <algorithm>
#include <cstdio>
#include <cstdarg>
#include <cstring>

#include "cocoaHelpers.hpp"

#ifndef RSDK_IOS_PORT_VERSION
#define RSDK_IOS_PORT_VERSION "dev"
#endif

static std::string g_docs;

const char *getResourcesPath(void)
{
    static char pathStorage[1024] = { 0 };

    if (!pathStorage[0]) {
        @autoreleasepool {
            NSArray *urls = [[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask];
            if (urls.count)
                strncpy(pathStorage, [urls[0] fileSystemRepresentation], sizeof(pathStorage) - 1);
        }
    }

    return pathStorage;
}

void iOS_KeepScreenAwake(void)
{
    SDL_SetHint(SDL_HINT_VIDEO_ALLOW_SCREENSAVER, "0");
    SDL_DisableScreenSaver();
    @autoreleasepool {
        if ([NSThread isMainThread])
            [UIApplication sharedApplication].idleTimerDisabled = YES;
        else
            dispatch_sync(dispatch_get_main_queue(), ^{ [UIApplication sharedApplication].idleTimerDisabled = YES; });
    }
}

static void LogLine(const char *fmt, ...);

void iOS_ActivateAudioSession(void)
{
    @autoreleasepool {
        AVAudioSession *session = [AVAudioSession sharedInstance];
        NSError *err            = nil;
        // Playback: not muted by the ring/silent switch. MixWithOthers: same options SDL uses by default, so SDL keeps it.
        if (![session setCategory:AVAudioSessionCategoryPlayback withOptions:AVAudioSessionCategoryOptionMixWithOthers error:&err])
            LogLine("[iOS] audio: could not set the Playback category: %s", err ? [[err localizedDescription] UTF8String] : "?");
        err = nil;
        if (![session setActive:YES error:&err])
            LogLine("[iOS] audio: could not activate the audio session: %s", err ? [[err localizedDescription] UTF8String] : "?");
    }
}

// ---------------------------------------------------------------------------------------------
// small helpers
// ---------------------------------------------------------------------------------------------

static std::string Lower(std::string s)
{
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) { return (char)std::tolower(c); });
    return s;
}

static bool EndsWithNoCase(const std::string &s, const std::string &suffix)
{
    if (suffix.size() > s.size())
        return false;
    return Lower(s.substr(s.size() - suffix.size())) == Lower(suffix);
}

static std::string DocPath(const std::string &name) { return g_docs + "/" + name; }

static bool FileExists(const std::string &path)
{
    FILE *f = fopen(path.c_str(), "rb");
    if (f) {
        fclose(f);
        return true;
    }
    return false;
}

static long long FileSize(const std::string &path)
{
    FILE *f = fopen(path.c_str(), "rb");
    if (!f)
        return -1;
    fseek(f, 0, SEEK_END);
    long long size = ftell(f);
    fclose(f);
    return size;
}

static void LogLine(const char *fmt, ...)
{
    std::string path = DocPath("log.txt");
    FILE *f          = fopen(path.c_str(), "a");
    if (!f)
        return;
    va_list args;
    va_start(args, fmt);
    vfprintf(f, fmt, args);
    va_end(args);
    fputc('\n', f);
    fclose(f);
}

static std::vector<std::string> ListDocuments()
{
    std::vector<std::string> names;
    @autoreleasepool {
        NSString *dir   = [NSString stringWithUTF8String:g_docs.c_str()];
        NSArray *items  = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil];
        for (NSString *item in items) names.push_back([item UTF8String]);
    }
    std::sort(names.begin(), names.end(), [](const std::string &a, const std::string &b) { return Lower(a) < Lower(b); });
    return names;
}

// What kind of pack is this? Reads the first bytes of the file.
enum PackKind { PACK_LEGACY_V4, PACK_LEGACY_V3, PACK_V5, PACK_V4_MOBILE2013, PACK_UNKNOWN, PACK_UNREADABLE };

static PackKind GetPackKind(const std::string &path, char *headerOut)
{
    unsigned char hdr[6] = { 0 };
    FILE *f              = fopen(path.c_str(), "rb");
    if (!f)
        return PACK_UNREADABLE;
    size_t got = fread(hdr, 1, 6, f);
    fclose(f);
    if (headerOut) {
        for (int i = 0; i < 6; ++i) headerOut[i] = (i < (int)got && hdr[i] >= 0x20 && hdr[i] < 0x7F) ? (char)hdr[i] : '?';
        headerOut[6] = 0;
    }
    if (got < 6)
        return PACK_UNKNOWN;
    if (memcmp(hdr, "RSDKv", 5) != 0)
        return PACK_UNKNOWN;
    switch (hdr[5]) {
        case '3': return PACK_LEGACY_V3;
        case '4': return PACK_LEGACY_V4;
        case '5': return PACK_V5;
        case 'B': return PACK_V4_MOBILE2013;
        default: return PACK_UNKNOWN;
    }
}

static std::string PrettyName(const std::string &file)
{
    std::string l = Lower(file);
    if (l.find("sonic1") != std::string::npos || l.find("sonic 1") != std::string::npos)
        return "Sonic 1";
    if (l.find("sonic2") != std::string::npos || l.find("sonic 2") != std::string::npos)
        return "Sonic 2";
    if (l.find("soniccd") != std::string::npos || l.find("sonic cd") != std::string::npos)
        return "Sonic CD";
    if (l.find("sonic3") != std::string::npos || l.find("s3k") != std::string::npos || l.find("sonic 3") != std::string::npos)
        return "Sonic 3 & Knuckles";
    return "";
}

static std::string ButtonLabel(const std::string &file)
{
    std::string pretty = PrettyName(file);
    return pretty.empty() ? file : (pretty + "  (" + file + ")");
}

// Shows a message box; returns the index of the pressed button (or -1)
static int Ask(const char *title, const std::string &message, const std::vector<std::string> &buttons)
{
    std::vector<SDL_MessageBoxButtonData> data;
    for (size_t i = 0; i < buttons.size(); ++i) {
        SDL_MessageBoxButtonData b = {};
        b.buttonid                 = (int)i;
        b.text                     = buttons[i].c_str();
        if (i == 0)
            b.flags |= SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT;
        data.push_back(b);
    }

    SDL_MessageBoxData box = {};
    box.flags              = SDL_MESSAGEBOX_INFORMATION;
    box.window             = NULL;
    box.title              = title;
    box.message            = message.c_str();
    box.numbuttons         = (int)data.size();
    box.buttons            = data.data();

    int pressed = -1;
    if (SDL_ShowMessageBox(&box, &pressed) < 0) {
        LogLine("[iOS] could not show message box: %s", SDL_GetError());
        return -1;
    }
    return pressed;
}

// Settings.ini: set [Game] dataFile=<pack>, creating a default file (Origins-friendly) when missing
static void WriteSettings(const std::string &pack)
{
    std::string path = DocPath("Settings.ini");

    // the engine reads "Settings.ini" (the iPhone file system is case-sensitive); adopt "settings.ini" etc.
    if (!FileExists(path)) {
        for (const std::string &name : ListDocuments()) {
            if (Lower(name) == "settings.ini" && name != "Settings.ini") {
                rename(DocPath(name).c_str(), path.c_str());
                LogLine("[iOS] renamed %s to Settings.ini", name.c_str());
                break;
            }
        }
    }

    if (!FileExists(path)) {
        FILE *f = fopen(path.c_str(), "w");
        if (!f) {
            LogLine("[iOS] could not create Settings.ini");
            return;
        }
        fprintf(f, "; Retro Engine Config File\n\n");
        fprintf(f, "[Game]\n");
        fprintf(f, "; picked by the iOS launcher each time the app starts (set to the pack you choose)\n");
        fprintf(f, "dataFile=%s\n", pack.c_str());
        fprintf(f, "devMenu=n\n");
        fprintf(f, "faceButtonFlip=n\n");
        fprintf(f, "disableFocusPause=n\n");
        fprintf(f, "fastForwardSpeed=8\n");
        fprintf(f, "region=-1\n");
        fprintf(f, "txtScripts=n\n");
        fprintf(f, "; 1 = Origins release (use this for Sonic Origins packs), 0 = original standalone releases\n");
        fprintf(f, "gameType=1\n");
        fprintf(f, "language=0\n\n");
        fprintf(f, "[Video]\n");
        fprintf(f, "windowed=n\n");
        fprintf(f, "border=n\n");
        fprintf(f, "exclusiveFS=n\n");
        fprintf(f, "vsync=y\n");
        fprintf(f, "tripleBuffering=n\n");
        fprintf(f, "pixWidth=424\n");
        fprintf(f, "winWidth=424\n");
        fprintf(f, "winHeight=240\n");
        fprintf(f, "refreshRate=60\n");
        fprintf(f, "shaderSupport=n\n");
        fprintf(f, "screenShader=0\n");
        fprintf(f, "maxPixWidth=424\n\n");
        fprintf(f, "[Audio]\n");
        fprintf(f, "streamsEnabled=y\n");
        fprintf(f, "streamVolume=1.000000\n");
        fprintf(f, "sfxVolume=1.000000\n");
        fclose(f);
        LogLine("[iOS] created Settings.ini (gameType=1, dataFile=%s)", pack.c_str());
        return;
    }

    // patch dataFile inside [Game], keep everything else as the player left it
    std::vector<std::string> lines;
    {
        FILE *f = fopen(path.c_str(), "r");
        if (!f)
            return;
        char buf[0x400];
        while (fgets(buf, sizeof(buf), f)) {
            std::string line = buf;
            while (!line.empty() && (line.back() == '\n' || line.back() == '\r')) line.pop_back();
            lines.push_back(line);
        }
        fclose(f);
    }

    bool inGame = false, done = false;
    int gameHeader = -1;
    for (size_t i = 0; i < lines.size() && !done; ++i) {
        std::string t = lines[i];
        t.erase(0, t.find_first_not_of(" \t"));
        if (!t.empty() && t[0] == '[') {
            inGame = Lower(t).rfind("[game]", 0) == 0;
            if (inGame)
                gameHeader = (int)i;
            continue;
        }
        if (inGame && Lower(t).rfind("datafile", 0) == 0) {
            std::string rest = t.substr(8);
            rest.erase(0, rest.find_first_not_of(" \t"));
            if (!rest.empty() && rest[0] == '=') {
                lines[i] = "dataFile=" + pack;
                done     = true;
            }
        }
    }
    if (!done) {
        if (gameHeader >= 0)
            lines.insert(lines.begin() + gameHeader + 1, "dataFile=" + pack);
        else {
            lines.insert(lines.begin(), "");
            lines.insert(lines.begin(), "dataFile=" + pack);
            lines.insert(lines.begin(), "[Game]");
        }
    }

    FILE *f = fopen(path.c_str(), "w");
    if (!f) {
        LogLine("[iOS] could not update Settings.ini");
        return;
    }
    for (const std::string &line : lines) fprintf(f, "%s\n", line.c_str());
    fclose(f);
    LogLine("[iOS] Settings.ini: dataFile=%s", pack.c_str());
}

static void WriteHelpFile()
{
    std::string path = DocPath("HOW TO ADD GAMES.txt");
    FILE *f          = fopen(path.c_str(), "w");
    if (!f)
        return;
    fprintf(f, "RSDKv5U for iOS - put your own game data in THIS folder (Files app > On My iPhone > RSDKv5U).\n\n");
    fprintf(f, "Works with the Sonic Origins data packs for:\n");
    fprintf(f, "  Sonic1u.rsdk   (Sonic 1)\n  Sonic2u.rsdk   (Sonic 2)\n  SonicCDu.rsdk  (Sonic CD)\n");
    fprintf(f, "or any single pack named Data.rsdk.\n\n");
    fprintf(f, "Sonic 3 & Knuckles from Origins does NOT work (its game code is not in the data pack).\n\n");
    fprintf(f, "Copy the .rsdk file(s) here, then open the app. With more than one pack, the app asks which game to start.\n");
    fprintf(f, "Settings.ini, saves and log.txt are written here too. Send log.txt if something goes wrong.\n\n");
    fprintf(f, "NO SOUND? The Sonic Origins packs have no music or sound effects inside them (Origins plays its audio from\n");
    fprintf(f, "its own program), so with Origins packs the game is silent until you add the audio as a mod:\n");
    fprintf(f, "  1. In this folder make:  mods/audio/Data/Music   and   mods/audio/Data/SoundFX\n");
    fprintf(f, "  2. Put the .ogg music files in Music and the .wav sound effects in SoundFX (from a version of the game\n");
    fprintf(f, "     that has them, using the same file names and sub-folders that game uses).\n");
    fprintf(f, "  3. Make a text file mods/audio/mod.ini containing:  Name=Audio\n");
    fprintf(f, "The app switches on every mod folder it finds (it writes mods/modconfig.ini for you).\n");
    fprintf(f, "Mod folder names are made lower-case automatically, because the engine looks them up in lower case.\n\n");
    fprintf(f, "TOUCH CONTROLS: hold the pause button for 2 seconds to move them, resize them or make them more see-through.\n");
    fprintf(f, "The layout is saved in TouchControls.ini (delete that file to go back to the normal layout).\n");
    fprintf(f, "No game data comes with the app.\n");
    fclose(f);
}

static void RotateLog()
{
    std::string log  = DocPath("log.txt");
    std::string prev = DocPath("log-previous.txt");
    if (FileExists(log)) {
        remove(prev.c_str());
        rename(log.c_str(), prev.c_str());
    }
}

// mods/<folder>/mod.ini found -> make sure the folder name is lower case (the engine reads modconfig.ini keys in lower
// case and the iPhone file system is case-sensitive) and that modconfig.ini switches it on. Returns how many are on.
static int EnableMods()
{
    std::string modsDir = DocPath("mods");
    std::vector<std::string> folders;
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray *items    = [fm contentsOfDirectoryAtPath:[NSString stringWithUTF8String:modsDir.c_str()] error:nil];
        for (NSString *item in items) {
            std::string name = [item UTF8String];
            std::string dir  = modsDir + "/" + name;
            BOOL isDir       = NO;
            if (![fm fileExistsAtPath:[NSString stringWithUTF8String:dir.c_str()] isDirectory:&isDir] || !isDir)
                continue;
            if (!FileExists(dir + "/mod.ini")) {
                LogLine("[iOS] mods/%s has no mod.ini, skipped", name.c_str());
                continue;
            }
            std::string lower = Lower(name);
            if (lower != name) {
                std::string to = modsDir + "/" + lower;
                if (!FileExists(to + "/mod.ini") && rename(dir.c_str(), to.c_str()) == 0)
                    LogLine("[iOS] renamed mods/%s to mods/%s", name.c_str(), lower.c_str());
                else
                    LogLine("[iOS] could not rename mods/%s to lower case", name.c_str());
            }
            folders.push_back(lower);
        }
    }
    if (folders.empty())
        return 0;

    std::string cfg = modsDir + "/modconfig.ini";
    std::vector<std::string> lines;
    {
        FILE *f = fopen(cfg.c_str(), "r");
        if (f) {
            char buf[0x400];
            while (fgets(buf, sizeof(buf), f)) {
                std::string line = buf;
                while (!line.empty() && (line.back() == '\n' || line.back() == '\r')) line.pop_back();
                lines.push_back(line);
            }
            fclose(f);
        }
    }

    int modsHeader = -1, active = 0;
    std::vector<std::string> listed;
    bool inMods = false;
    for (size_t i = 0; i < lines.size(); ++i) {
        std::string t = lines[i];
        t.erase(0, t.find_first_not_of(" \t"));
        if (!t.empty() && t[0] == '[') {
            inMods = Lower(t).rfind("[mods]", 0) == 0;
            if (inMods)
                modsHeader = (int)i;
            continue;
        }
        size_t eq = t.find('=');
        if (inMods && eq != std::string::npos) {
            std::string key = Lower(t.substr(0, eq));
            key.erase(key.find_last_not_of(" \t") + 1);
            listed.push_back(key);
            std::string val = Lower(t.substr(eq + 1));
            if (!val.empty() && (val[0] == 'y' || val[0] == '1' || val[0] == 't'))
                active++;
        }
    }
    bool changed = false;
    if (modsHeader < 0) {
        lines.push_back("[Mods]");
        modsHeader = (int)lines.size() - 1;
        changed    = true;
    }
    for (const std::string &m : folders) {
        if (std::find(listed.begin(), listed.end(), m) == listed.end()) {
            lines.insert(lines.begin() + modsHeader + 1, m + "=y");
            LogLine("[iOS] switched on mod %s", m.c_str());
            active++;
            changed = true;
        }
    }
    if (changed) {
        FILE *f = fopen(cfg.c_str(), "w");
        if (f) {
            for (const std::string &line : lines) fprintf(f, "%s\n", line.c_str());
            fclose(f);
        }
    }
    return active;
}

// One-time heads-up: Origins packs are silent without an audio mod (asked about in issue #1)
static void MaybeExplainNoAudio(const std::string &pack, int activeMods)
{
    std::string l = Lower(pack);
    bool origins  = l.find("u.rsdk") != std::string::npos; // Sonic1u / Sonic2u / SonicCDu
    std::string flag = DocPath(".no-audio-note-shown");
    if (!origins || activeMods > 0 || FileExists(flag))
        return;
    LogLine("[iOS] Origins pack without audio mods: showing the no-sound note");
    Ask("About sound",
        "Sonic Origins packs have no music or sound effects inside them (Origins plays its audio from its own program), so the game "
        "will be silent.\n\nTo get sound, add the audio files as a mod. The steps are in \"HOW TO ADD GAMES.txt\" in this app's folder.",
        { "OK" });
    FILE *f = fopen(flag.c_str(), "w");
    if (f)
        fclose(f);
}

// ---------------------------------------------------------------------------------------------

bool iOS_PrepareLaunch(void)
{
    g_docs = getResourcesPath();
    @autoreleasepool {
        [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:g_docs.c_str()]
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
    }

    RotateLog();
    WriteHelpFile();

    SDL_SetHint(SDL_HINT_ORIENTATIONS, "LandscapeLeft LandscapeRight");
    // the iPhone's motion sensor must not show up as a "joystick" (it made the touch controls hide themselves)
    SDL_SetHint(SDL_HINT_ACCELEROMETER_AS_JOYSTICK, "0");
    // touches must reach the game as fingers only, never as fake mouse clicks
    SDL_SetHint(SDL_HINT_TOUCH_MOUSE_EVENTS, "0");
    SDL_SetHint(SDL_HINT_MOUSE_TOUCH_EVENTS, "0");
    SDL_InitSubSystem(SDL_INIT_VIDEO | SDL_INIT_EVENTS);
    iOS_ActivateAudioSession();

    {
        struct utsname sys;
        uname(&sys);
        NSString *osVersion = [[UIDevice currentDevice] systemVersion];
        LogLine("==== RSDKv5U iOS port %s | %s | iOS %s ====", RSDK_IOS_PORT_VERSION, sys.machine, [osVersion UTF8String]);
        LogLine("[iOS] Documents: %s", g_docs.c_str());
    }

    while (true) {
        std::vector<std::string> files = ListDocuments();
        std::vector<std::string> packs;
        LogLine("[iOS] files in Documents:");
        for (const std::string &name : files) {
            LogLine("[iOS]   %s (%lld bytes)", name.c_str(), FileSize(DocPath(name)));
            if (EndsWithNoCase(name, ".rsdk"))
                packs.push_back(name);
        }

        if (packs.empty()) {
            LogLine("[iOS] no .rsdk data pack found");
            int b = Ask("No game data found",
                        "Copy your own Sonic Origins data pack (Sonic1u.rsdk, Sonic2u.rsdk, SonicCDu.rsdk) or a Data.rsdk into this app's "
                        "folder:\n\nFiles app > On My iPhone > RSDKv5U\n\nThen come back and tap Check again. (Sonic 3 & Knuckles from Origins "
                        "is not supported.)",
                        { "Check again", "Quit" });
            if (b == 0)
                continue;
            return false;
        }

        std::string pack;
        if (packs.size() == 1) {
            pack = packs[0];
        }
        else {
            std::vector<std::string> labels;
            size_t shown = std::min<size_t>(packs.size(), 8);
            for (size_t i = 0; i < shown; ++i) labels.push_back(ButtonLabel(packs[i]));
            labels.push_back("Quit");
            int b = Ask("Choose a game", "Which data pack should start?", labels);
            if (b < 0 || b >= (int)shown)
                return false;
            pack = packs[b];
        }

        char header[8];
        PackKind kind = GetPackKind(DocPath(pack), header);
        LogLine("[iOS] selected pack: %s (header \"%s\", %lld bytes)", pack.c_str(), header, FileSize(DocPath(pack)));

        std::string warning;
        switch (kind) {
            case PACK_LEGACY_V4:
            case PACK_LEGACY_V3: break;
            case PACK_V5:
                warning = pack
                          + " is an RSDKv5 pack (Sonic Mania or Sonic 3 & Knuckles from Origins). Those need game code that is not part "
                            "of this app, so it will most likely not start. Sonic 1, Sonic 2 and Sonic CD packs from Origins work.";
                break;
            case PACK_V4_MOBILE2013:
                warning = pack
                          + " looks like a 2013 mobile Data.rsdk (RSDKvB). This engine is made for the Sonic Origins packs; use the RSDKv4 "
                            "app for the mobile data.";
                break;
            case PACK_UNREADABLE: warning = pack + " could not be opened."; break;
            default: warning = pack + " is not a data pack this engine recognises (it may still be copying, or be a different file)."; break;
        }
        if (PrettyName(pack) == "Sonic 3 & Knuckles")
            warning = "Sonic 3 & Knuckles from Sonic Origins can't run here: its game code lives in the Origins program, not in the data pack.";

        if (!warning.empty()) {
            LogLine("[iOS] warning: %s", warning.c_str());
            bool onlyOne = packs.size() == 1;
            int b        = Ask("This pack may not work", warning, { "Try anyway", onlyOne ? "Quit" : "Back" });
            if (b != 0) {
                if (onlyOne)
                    return false;
                continue;
            }
        }

        WriteSettings(pack);
        int activeMods = EnableMods();
        LogLine("[iOS] active mods: %d", activeMods);
        MaybeExplainNoAudio(pack, activeMods);
        LogLine("[iOS] starting engine with %s", pack.c_str());
        return true;
    }
}
