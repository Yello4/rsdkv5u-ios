# Play Sonic 1, Sonic 2 and Sonic CD from Sonic Origins on your iPhone

No Mac needed. You need a Windows PC, your iPhone and its cable, and a free Apple ID.

> **No game files come with this app.** You copy them from **your own** Sonic Origins on Steam. Don't download game files from websites.

## Which games work?

| Game | File | Works? |
|---|---|---|
| Sonic 1 | `Sonic1u.rsdk` | ✅ Yes |
| Sonic 2 | `Sonic2u.rsdk` | ✅ Yes |
| Sonic CD | `SonicCDu.rsdk` | ✅ Yes |
| Sonic 3 & Knuckles | `Sonic3ku.rsdk` | ❌ No. Its game code is inside the Origins program, not in the file. |

**The games have no sound on their own.** Sonic Origins keeps its music and sound effects outside these files, so with only the Origins files the game is silent. That's normal, not a bug. You can add the sound yourself as a mod, see "Adding sound" below.

Origins Plus extras (like Amy) are turned off, same as every public build of this engine.

---

## Part 1: Get the app file

1. On your PC, go to <https://github.com/Yello4/rsdkv5u-ios/releases>.
2. Click the newest release whose name starts with **ios-v**.
3. Under **Assets**, click **RSDKv5U.ipa** to download it.

## Part 2: Put the app on your iPhone (Sideloadly)

1. On your PC, install **iTunes** and **iCloud** from Apple's website (not the Microsoft Store versions). Sideloadly's site links to them.
2. Install **Sideloadly** from <https://sideloadly.io>.
3. Plug your iPhone into the PC. If the iPhone asks **Trust This Computer?**, tap **Trust**.
4. Open Sideloadly. Your iPhone shows up at the top.
5. Drag **RSDKv5U.ipa** into Sideloadly.
6. Type your Apple ID email and click **Start**.
7. Type your Apple ID password, and the code your phone shows if it asks.
8. Wait for **Done**.

*Other ways:* **AltStore** (<https://altstore.io>) or **SideStore** (<https://sidestore.io>) work too. Set one up with their guide, then tap **+** in **My Apps** and pick `RSDKv5U.ipa`.

## Part 3: Let the app open

1. On your iPhone open **Settings > General > VPN & Device Management**.
2. Tap your Apple ID email, then **Trust**.
3. iOS 16 or newer: open **Settings > Privacy & Security > Developer Mode**, turn it **on**, and let the phone restart. After it restarts, tap **Turn On**.

## Part 4: Open the app once

1. Tap **RSDKv5U** on your Home Screen.
2. It says **No game data found**. That's expected! Leave it open.

Opening it once makes its folder in the Files app.

## Part 5: Find the game files on your PC

1. Open **Steam** and go to your **Library**.
2. Right-click **Sonic Origins** and choose **Manage > Browse local files**.
3. Open the folders **image**, then **x64**, then **raw**, then **retro**.
   - The full path is usually `C:\Program Files (x86)\Steam\steamapps\common\SonicOrigins\image\x64\raw\retro`
4. You'll see `Sonic1u.rsdk`, `Sonic2u.rsdk` and `SonicCDu.rsdk`. Those are the ones you want.
   - Skip `Sonic3ku.rsdk` (Sonic 3 & Knuckles doesn't work).
   - **Copy** them. Don't move or delete them, or Origins on your PC breaks.

## Part 6: Copy the files into the app

They need to end up in **Files > On My iPhone > RSDKv5U** (on iPad: **On My iPad**).

**Easiest way (iTunes, with the cable):**

1. Plug in the iPhone and open **iTunes** on the PC.
2. Click the little **phone icon**, then **File Sharing**.
3. Click **RSDKv5U** in the list.
4. Drag the `.rsdk` files into the box on the right.

**Or with iCloud Drive (no cable):**

1. On the PC, go to <https://icloud.com>, open **Drive**, and upload the `.rsdk` files.
2. On the iPhone, open the **Files** app and go to **iCloud Drive**.
3. Press and hold a file, tap **Copy**.
4. Go to **On My iPhone > RSDKv5U**, press and hold an empty spot, tap **Paste**.

Check the files are **right inside** the RSDKv5U folder (not in another folder) and still end in `.rsdk` (not `.zip`).

## Part 7: Play!

1. Go back to the app and tap **Check again**. (Or close the app fully and open it again.)
2. If you copied more than one game, it asks **Choose a game**. Tap Sonic 1, Sonic 2 or Sonic CD.
3. To switch games later, close the app fully (swipe it away) and open it again. It asks again.

**Controls:** d-pad on the left, jump on the lower right, pause in the top right. A Bluetooth controller (Xbox, PlayStation) works too.

**Change the controls:** hold the pause button for 2 seconds (a yellow ring fills up). Then:
- drag the d-pad, jump or pause button to where you want it,
- **SMALLER** / **BIGGER** change their size,
- **FAINTER** / **BRIGHTER** make them more or less see-through,
- **RESET** puts everything back, **DONE** saves.

The game pauses while you do this; unpause it when you're done. Your layout is saved in `TouchControls.ini` in the app's folder (delete that file to go back to the normal layout).

## Adding sound

1. In the app's folder (Files app > On My iPhone > RSDKv5U), make a folder `mods`, inside it a folder `audio`, and inside that a folder `Data`.
2. In `Data`, make a `Music` folder for the music (`.ogg`) and a `SoundFX` folder for the sound effects (`.wav`). The files must come from a version of the game that has them, with the same names and sub-folders that game uses.
3. Make a text file `mods/audio/mod.ini` with one line: `Name=Audio`
4. Open the app. It switches the mod on by itself.

Your saves and settings stay in the same RSDKv5U folder.

## Part 8: Every 7 days

With a free Apple ID the app stops opening after **7 days**. Just install it again with Sideloadly and the **same** Apple ID (Part 2). Your games and saves stay. (AltStore/SideStore: tap **Refresh All**.)

---

## Something wrong?

- **"No game data found"**: the files aren't in **On My iPhone > RSDKv5U** yet. Do Part 6 again.
- **"This pack may not work"**: you picked Sonic 3 & Knuckles or a file from a different game. Pick Sonic 1, 2 or CD.
- **App closes right away**: did you do Part 3? Has it been 7 days (Part 8)?
- **No sound**: normal with only the Origins files, see "Adding sound". Sound plays even when the silent switch is on; check the volume buttons.
- **Controls don't react**: update to the newest app version (versions before 1.0.1 had a bug where a single finger did nothing).
- **The RSDKv5U folder isn't in Files**: open the app once (Part 4), then close and reopen Files.

### Send the log

The app writes **log.txt** every time it starts (the one before it is **log-previous.txt**).

1. Open **Files > On My iPhone > RSDKv5U**.
2. Press and hold **log.txt**.
3. Tap **Share** and send it (Messages, email, or attach it to a GitHub issue).

---

*Fan project based on the RSDKv5 decompilation by RSDKModding. Sonic the Hedgehog belongs to SEGA. Only use game files you own.*
