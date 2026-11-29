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
    fprintf(f, "Settings.ini, saves and log.txt are written here too. Send log.txt if something goes wrong.\n");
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
    SDL_InitSubSystem(SDL_INIT_VIDEO | SDL_INIT_EVENTS);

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
        LogLine("[iOS] starting engine with %s", pack.c_str());
        return true;
    }
}
