#ifndef COCOA_HELPERS_H
#define COCOA_HELPERS_H

// iOS helpers for the RSDKv5U iOS port (implemented in iOSHelpers.mm).

// The app's Documents folder (no trailing slash). It is visible in the Files app
// (On My iPhone > RSDKv5U) because Info.plist sets UIFileSharingEnabled and
// LSSupportsOpeningDocumentsInPlace. Data packs, Settings.ini, saves and log.txt live here.
const char *getResourcesPath(void);

// Runs before the engine starts: rotates log.txt, finds the .rsdk data packs in Documents,
// lets the player pick one when there are several (or explains where to put one when there are none),
// and writes the choice into Settings.ini ([Game] dataFile=...).
// Returns false when the app should quit instead of starting the engine.
bool iOS_PrepareLaunch(void);

// Called once the engine window exists: keeps the screen from dimming/locking during play.
void iOS_KeepScreenAwake(void);

#endif
