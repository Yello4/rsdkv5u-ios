// On-screen touch controls (see TouchOverlay.hpp). Included from Input.cpp.
// Plain shapes only (circles, arrows, bars); no game art is used. Labels use the engine's built-in dev font.
//
// Players can change the controls: hold the pause button for 2 seconds to open the layout editor (drag the d-pad,
// jump and pause buttons around, make them bigger/smaller and more/less see-through). The layout is saved to
// TouchControls.ini in the user folder (the app's Documents folder on iOS); delete it to go back to the default.

#if RETRO_TOUCH_OVERLAY

#include <math.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>

// 8x8 dev font from RSDK/Dev/DevFont.hpp (defined in Drawing.cpp)
extern uint8 devTextStencil[];

namespace RSDK
{
namespace TouchOverlay
{

// last known output size in pixels (updated by Draw); start with an iPhone 12 in landscape
static int32 outW = 2532;
static int32 outH = 1170;

static bool32 heldUp, heldDown, heldLeft, heldRight, heldJump, heldPause;
static uint32 lastTouchTicks = 0;

// ---------------------------------------------------------------------------------------------
// settings (TouchControls.ini)
// ---------------------------------------------------------------------------------------------

enum { CTRL_PAD, CTRL_JUMP, CTRL_PAUSE, CTRL_COUNT };

struct Config {
    float size;              // 0.6 .. 1.6
    float opacity;           // 0.2 .. 1.0
    float posX[CTRL_COUNT];  // centre in 0..1 screen units, < 0 = default spot
    float posY[CTRL_COUNT];
};

static const float DEFAULT_SIZE    = 1.0f;
static const float DEFAULT_OPACITY = 0.6f;

static Config cfg;
static bool32 cfgLoaded = false;

static float Clampf(float v, float lo, float hi) { return v < lo ? lo : (v > hi ? hi : v); }

static void ResetConfig()
{
    cfg.size    = DEFAULT_SIZE;
    cfg.opacity = DEFAULT_OPACITY;
    for (int32 i = 0; i < CTRL_COUNT; ++i) cfg.posX[i] = cfg.posY[i] = -1.0f;
}

static void ConfigPath(char *buf, size_t size) { snprintf(buf, size, "%sTouchControls.ini", SKU::userFileDir); }

static const char *ctrlKeys[CTRL_COUNT] = { "dpad", "jump", "pause" };

static void LoadConfig()
{
    cfgLoaded = true;
    ResetConfig();

    char path[0x200];
    ConfigPath(path, sizeof(path));
    FILE *f = fopen(path, "r");
    if (!f)
        return;

    char line[0x100];
    while (fgets(line, sizeof(line), f)) {
        char key[0x40];
        float v = 0;
        if (sscanf(line, " %63[^= ] = %f", key, &v) != 2)
            continue;
        if (!strcmp(key, "size"))
            cfg.size = v;
        else if (!strcmp(key, "opacity"))
            cfg.opacity = v;
        for (int32 i = 0; i < CTRL_COUNT; ++i) {
            char k[0x40];
            snprintf(k, sizeof(k), "%sX", ctrlKeys[i]);
            if (!strcmp(key, k))
                cfg.posX[i] = v;
            snprintf(k, sizeof(k), "%sY", ctrlKeys[i]);
            if (!strcmp(key, k))
                cfg.posY[i] = v;
        }
    }
    fclose(f);

    cfg.size    = Clampf(cfg.size, 0.6f, 1.6f);
    cfg.opacity = Clampf(cfg.opacity, 0.2f, 1.0f);
    for (int32 i = 0; i < CTRL_COUNT; ++i) {
        if (cfg.posX[i] >= 0 || cfg.posY[i] >= 0) {
            cfg.posX[i] = Clampf(cfg.posX[i], 0.0f, 1.0f);
            cfg.posY[i] = Clampf(cfg.posY[i], 0.0f, 1.0f);
        }
    }
    PrintLog(PRINT_NORMAL, "[touch] loaded %s (size %.1f, opacity %.1f)", path, cfg.size, cfg.opacity);
}

static void SaveConfig()
{
    char path[0x200];
    ConfigPath(path, sizeof(path));
    FILE *f = fopen(path, "w");
    if (!f) {
        PrintLog(PRINT_NORMAL, "[touch] could not save %s", path);
        return;
    }
    fprintf(f, "; On-screen touch controls. Hold the pause button for 2 seconds in the game to change them.\n");
    fprintf(f, "; Delete this file to go back to the normal layout.\n");
    fprintf(f, "; size: 0.6 - 1.6, opacity: 0.2 - 1.0, positions: 0 - 1 across/down the screen (-1 = normal spot)\n");
    fprintf(f, "size=%.2f\n", cfg.size);
    fprintf(f, "opacity=%.2f\n", cfg.opacity);
    for (int32 i = 0; i < CTRL_COUNT; ++i) {
        fprintf(f, "%sX=%.4f\n", ctrlKeys[i], cfg.posX[i]);
        fprintf(f, "%sY=%.4f\n", ctrlKeys[i], cfg.posY[i]);
    }
    fclose(f);
    PrintLog(PRINT_NORMAL, "[touch] saved %s", path);
}

// ---------------------------------------------------------------------------------------------
// layout
// ---------------------------------------------------------------------------------------------

struct Layout {
    float x[CTRL_COUNT], y[CTRL_COUNT], r[CTRL_COUNT];
};

static Layout GetLayout(float w, float h)
{
    Layout l;
    float u    = h;
    float side = w * 0.05f; // keep clear of the notch / rounded corners in landscape

    l.r[CTRL_PAD] = u * 0.17f * cfg.size;
    l.x[CTRL_PAD] = side + u * 0.22f;
    l.y[CTRL_PAD] = h - u * 0.25f;

    l.r[CTRL_JUMP] = u * 0.12f * cfg.size;
    l.x[CTRL_JUMP] = w - side - u * 0.17f;
    l.y[CTRL_JUMP] = h - u * 0.26f;

    l.r[CTRL_PAUSE] = u * 0.055f * (cfg.size < 1.0f ? 1.0f : cfg.size); // never smaller than normal, it is hard to hit already
    l.x[CTRL_PAUSE] = w - side - u * 0.06f;
    l.y[CTRL_PAUSE] = u * 0.09f;

    for (int32 i = 0; i < CTRL_COUNT; ++i) {
        if (cfg.posX[i] >= 0 && cfg.posY[i] >= 0) {
            l.x[i] = cfg.posX[i] * w;
            l.y[i] = cfg.posY[i] * h;
        }
        // keep every control fully on screen
        l.x[i] = Clampf(l.x[i], l.r[i], w - l.r[i]);
        l.y[i] = Clampf(l.y[i], l.r[i], h - l.r[i]);
    }
    return l;
}

static float Dist(float ax, float ay, float bx, float by) { return sqrtf((ax - bx) * (ax - bx) + (ay - by) * (ay - by)); }

// ---------------------------------------------------------------------------------------------
// layout editor (hold pause for 2 seconds)
// ---------------------------------------------------------------------------------------------

enum { EDITBTN_SMALLER, EDITBTN_BIGGER, EDITBTN_FAINTER, EDITBTN_BRIGHTER, EDITBTN_RESET, EDITBTN_DONE, EDITBTN_COUNT };
static const char *editLabels[EDITBTN_COUNT] = { "SMALLER", "BIGGER", "FAINTER", "BRIGHTER", "RESET", "DONE" };

static const uint32 EDIT_HOLD_MS = 2000;

static bool32 editing        = false;
static bool32 waitForRelease = false; // after leaving the editor: ignore touches until every finger is lifted
static uint32 pauseHoldStart = 0;
static int32 grabbed         = -1;
static float grabX, grabY;
static bool32 btnWasTouched[EDITBTN_COUNT];
static bool32 hadTouch = false;

struct Rect {
    float x, y, w, h;
};

static Rect EditButtonRect(int32 b, float w, float h)
{
    float bw  = w * 0.135f;
    float bh  = h * 0.11f;
    float gap = w * 0.008f;
    float total = EDITBTN_COUNT * bw + (EDITBTN_COUNT - 1) * gap;
    Rect r;
    r.x = (w - total) * 0.5f + b * (bw + gap);
    r.y = h * 0.30f;
    r.w = bw;
    r.h = bh;
    return r;
}

static bool32 InRect(const Rect &r, float x, float y) { return x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h; }

static void UpdateEditor(float w, float h)
{
    Layout l = GetLayout(w, h);

    // toolbar: a button fires when a finger lands on it
    for (int32 b = 0; b < EDITBTN_COUNT; ++b) {
        Rect r         = EditButtonRect(b, w, h);
        bool32 touched = false;
        for (int32 t = 0; t < touchInfo.count; ++t)
            if (touchInfo.down[t] && InRect(r, touchInfo.x[t] * w, touchInfo.y[t] * h))
                touched = true;

        if (touched && !btnWasTouched[b] && grabbed < 0) {
            PrintLog(PRINT_NORMAL, "[touch] editor: %s", editLabels[b]);
            switch (b) {
                case EDITBTN_SMALLER: cfg.size = Clampf(cfg.size - 0.1f, 0.6f, 1.6f); break;
                case EDITBTN_BIGGER: cfg.size = Clampf(cfg.size + 0.1f, 0.6f, 1.6f); break;
                case EDITBTN_FAINTER: cfg.opacity = Clampf(cfg.opacity - 0.1f, 0.2f, 1.0f); break;
                case EDITBTN_BRIGHTER: cfg.opacity = Clampf(cfg.opacity + 0.1f, 0.2f, 1.0f); break;
                case EDITBTN_RESET: ResetConfig(); break;
                case EDITBTN_DONE:
                    SaveConfig();
                    editing        = false;
                    waitForRelease = true;
                    break;
            }
        }
        btnWasTouched[b] = touched;
    }
    if (!editing)
        return;

    // dragging: grab a control a finger lands on, follow that finger until it lifts
    int32 nearest = -1;
    float best    = 1e9f;
    for (int32 t = 0; t < touchInfo.count; ++t) {
        if (!touchInfo.down[t])
            continue;
        float x = touchInfo.x[t] * w, y = touchInfo.y[t] * h;
        if (grabbed >= 0) {
            float d = Dist(x, y, grabX, grabY);
            if (d < best) {
                best    = d;
                nearest = t;
            }
        }
        else if (!hadTouch) {
            for (int32 c = 0; c < CTRL_COUNT; ++c) {
                if (Dist(x, y, l.x[c], l.y[c]) <= l.r[c] * 1.3f) {
                    PrintLog(PRINT_NORMAL, "[touch] editor: moving %s", ctrlKeys[c]);
                    grabbed = c;
                    nearest = t;
                    break;
                }
            }
        }
    }

    if (grabbed >= 0) {
        if (nearest < 0) {
            grabbed = -1;
        }
        else {
            grabX            = touchInfo.x[nearest] * w;
            grabY            = touchInfo.y[nearest] * h;
            cfg.posX[grabbed] = Clampf(touchInfo.x[nearest], 0.0f, 1.0f);
            cfg.posY[grabbed] = Clampf(touchInfo.y[nearest], 0.0f, 1.0f);
        }
    }

    bool32 any = false;
    for (int32 t = 0; t < touchInfo.count; ++t) any |= touchInfo.down[t];
    hadTouch = any;
}

#if RETRO_TOUCH_OVERLAY_TEST
// test hook for desktop builds, behaves like real SDL finger events: the file named by RSDK_FAKE_TOUCH_FILE holds
// "x,y;x,y" (normalised 0..1 window coordinates, empty = no fingers). touchInfo is only rewritten when the file
// changes, exactly like the SDL_FINGER* handler only rewrites it when a finger event arrives.
void TestPollFakeTouchFile()
{
    static char last[0x200] = { 1, 0 };
    const char *path        = getenv("RSDK_FAKE_TOUCH_FILE");
    if (!path || !*path)
        return;
    char buf[0x200] = { 0 };
    FILE *f         = fopen(path, "rb");
    if (f) {
        fread(buf, 1, sizeof(buf) - 1, f);
        fclose(f);
    }
    if (!strcmp(buf, last))
        return;
    strcpy(last, buf);

    touchInfo.count = 0;
    const char *p   = buf;
    while (*p && touchInfo.count < 0x10) {
        float x = 0, y = 0;
        if (sscanf(p, "%f,%f", &x, &y) != 2)
            break;
        touchInfo.x[touchInfo.count]    = x;
        touchInfo.y[touchInfo.count]    = y;
        touchInfo.down[touchInfo.count] = true;
        touchInfo.count++;
        const char *next = strchr(p, ';');
        if (!next)
            break;
        p = next + 1;
    }
    PrintLog(PRINT_NORMAL, "[touch-test] fingers=%d", touchInfo.count);
}
#endif

void ApplyToControllers()
{
    if (!cfgLoaded)
        LoadConfig();

    heldUp = heldDown = heldLeft = heldRight = heldJump = heldPause = false;

    float w        = (float)outW;
    float h        = (float)outH;
    bool32 anyDown = false;
    for (int32 t = 0; t < touchInfo.count; ++t) anyDown |= touchInfo.down[t];
    if (anyDown)
        lastTouchTicks = SDL_GetTicks();

    if (editing) {
        UpdateEditor(w, h);
    }
    else if (waitForRelease) {
        if (!anyDown)
            waitForRelease = false;
    }
    else {
        Layout l = GetLayout(w, h);

        // which side of the screen belongs to the d-pad (players may swap the d-pad and jump around)
        float split    = (l.x[CTRL_PAD] + l.x[CTRL_JUMP]) * 0.5f;
        bool32 padLeft = l.x[CTRL_PAD] <= l.x[CTRL_JUMP];

        for (int32 t = 0; t < touchInfo.count; ++t) {
            if (!touchInfo.down[t])
                continue;

            float x = touchInfo.x[t] * w;
            float y = touchInfo.y[t] * h;

            // pause (checked first, it is the smallest)
            if (Dist(x, y, l.x[CTRL_PAUSE], l.y[CTRL_PAUSE]) <= l.r[CTRL_PAUSE] * 1.8f) {
                heldPause = true;
                continue;
            }

            float dPad  = Dist(x, y, l.x[CTRL_PAD], l.y[CTRL_PAD]);
            float dJump = Dist(x, y, l.x[CTRL_JUMP], l.y[CTRL_JUMP]);
            bool32 onPad, onJump;
            if (dPad <= l.r[CTRL_PAD] * 1.9f || dJump <= l.r[CTRL_JUMP] * 2.2f) {
                // near a control: the closer one (measured against its size) wins
                onPad  = dPad / l.r[CTRL_PAD] <= dJump / l.r[CTRL_JUMP];
                onJump = !onPad;
            }
            else {
                // anywhere else in the lower 3/4 of the screen: the d-pad's half or the jump button's half
                if (y < h * 0.25f)
                    continue;
                onPad  = padLeft ? (x < split) : (x >= split);
                onJump = !onPad;
            }

            if (onPad) {
                float dx = x - l.x[CTRL_PAD], dy = y - l.y[CTRL_PAD];
                if (dPad > l.r[CTRL_PAD] * 0.18f) {
                    float cx = dx / dPad, cy = dy / dPad;
                    // 0.38 ~ cos(67.5 deg): 8-way with diagonals
                    if (cx > 0.38f)
                        heldRight = true;
                    if (cx < -0.38f)
                        heldLeft = true;
                    if (cy > 0.38f)
                        heldDown = true;
                    if (cy < -0.38f)
                        heldUp = true;
                }
            }
            else if (onJump) {
                heldJump = true;
            }
        }

        // holding pause opens the layout editor
        if (heldPause) {
            if (!pauseHoldStart)
                pauseHoldStart = SDL_GetTicks() | 1;
            else if (SDL_GetTicks() - pauseHoldStart >= EDIT_HOLD_MS) {
                editing        = true;
                grabbed        = -1;
                hadTouch       = true; // the finger still on pause must not grab anything
                pauseHoldStart = 0;
                memset(btnWasTouched, 0, sizeof(btnWasTouched));
                PrintLog(PRINT_NORMAL, "[touch] layout editor opened");
            }
        }
        else {
            pauseHoldStart = 0;
        }
    }

#if RETRO_TOUCH_OVERLAY_TEST
    {
        static int32 lastMask = -1;
        int32 mask = (heldUp << 0) | (heldDown << 1) | (heldLeft << 2) | (heldRight << 3) | (heldJump << 4) | (heldPause << 5) | (editing << 6);
        if (mask != lastMask) {
            PrintLog(PRINT_NORMAL, "[touch-test] held: up=%d down=%d left=%d right=%d jump=%d pause=%d editing=%d (touch0 at %.3f,%.3f)", heldUp,
                     heldDown, heldLeft, heldRight, heldJump, heldPause, editing, touchInfo.count ? touchInfo.x[0] : -1.0f,
                     touchInfo.count ? touchInfo.y[0] : -1.0f);
            lastMask = mask;
        }
    }
#endif

    int32 ids[] = { CONT_ANY, CONT_P1 };
    for (int32 i = 0; i < 2; ++i) {
        ControllerState *c = &controller[ids[i]];
        c->keyUp.press |= heldUp;
        c->keyDown.press |= heldDown;
        c->keyLeft.press |= heldLeft;
        c->keyRight.press |= heldRight;
        c->keyA.press |= heldJump;
        c->keyStart.press |= heldPause;
    }

#if RETRO_REV02
    // the engine's own "dim after 5 minutes" is not wanted on a phone you are holding
    videoSettings.dimTimer = 0;
#endif
}

#if RETRO_RENDERDEVICE_SDL2

static void FillCircle(SDL_Renderer *r, float cx, float cy, float rad, SDL_Color col)
{
    const int32 segs = 40;
    SDL_Vertex v[segs * 3];
    for (int32 i = 0; i < segs; ++i) {
        float a0 = (float)i / segs * 6.2831853f;
        float a1 = (float)(i + 1) / segs * 6.2831853f;
        v[i * 3 + 0] = { { cx, cy }, col, { 0, 0 } };
        v[i * 3 + 1] = { { cx + cosf(a0) * rad, cy + sinf(a0) * rad }, col, { 0, 0 } };
        v[i * 3 + 2] = { { cx + cosf(a1) * rad, cy + sinf(a1) * rad }, col, { 0, 0 } };
    }
    SDL_RenderGeometry(r, NULL, v, segs * 3, NULL, 0);
}

static void Ring(SDL_Renderer *r, float cx, float cy, float rad, float thick, SDL_Color col)
{
    const int32 segs = 48;
    SDL_Vertex v[segs * 6];
    float inner = rad - thick;
    for (int32 i = 0; i < segs; ++i) {
        float a0 = (float)i / segs * 6.2831853f;
        float a1 = (float)(i + 1) / segs * 6.2831853f;
        SDL_FPoint o0 = { cx + cosf(a0) * rad, cy + sinf(a0) * rad };
        SDL_FPoint o1 = { cx + cosf(a1) * rad, cy + sinf(a1) * rad };
        SDL_FPoint i0 = { cx + cosf(a0) * inner, cy + sinf(a0) * inner };
        SDL_FPoint i1 = { cx + cosf(a1) * inner, cy + sinf(a1) * inner };
        v[i * 6 + 0]  = { o0, col, { 0, 0 } };
        v[i * 6 + 1]  = { o1, col, { 0, 0 } };
        v[i * 6 + 2]  = { i0, col, { 0, 0 } };
        v[i * 6 + 3]  = { i0, col, { 0, 0 } };
        v[i * 6 + 4]  = { o1, col, { 0, 0 } };
        v[i * 6 + 5]  = { i1, col, { 0, 0 } };
    }
    SDL_RenderGeometry(r, NULL, v, segs * 6, NULL, 0);
}

// triangle pointing in direction (dx, dy) with its tip at distance 'dist' from the centre
static void Arrow(SDL_Renderer *r, float cx, float cy, float dx, float dy, float dist, float size, SDL_Color col)
{
    float px = -dy, py = dx; // perpendicular
    SDL_FPoint tip  = { cx + dx * dist, cy + dy * dist };
    SDL_FPoint base = { cx + dx * (dist - size), cy + dy * (dist - size) };
    SDL_Vertex v[3] = {
        { tip, col, { 0, 0 } },
        { { base.x + px * size * 0.8f, base.y + py * size * 0.8f }, col, { 0, 0 } },
        { { base.x - px * size * 0.8f, base.y - py * size * 0.8f }, col, { 0, 0 } },
    };
    SDL_RenderGeometry(r, NULL, v, 3, NULL, 0);
}

static void Bar(SDL_Renderer *r, float x, float y, float w, float h, SDL_Color col)
{
    SDL_Vertex v[6] = {
        { { x, y }, col, { 0, 0 } },     { { x + w, y }, col, { 0, 0 } }, { { x, y + h }, col, { 0, 0 } },
        { { x, y + h }, col, { 0, 0 } }, { { x + w, y }, col, { 0, 0 } }, { { x + w, y + h }, col, { 0, 0 } },
    };
    SDL_RenderGeometry(r, NULL, v, 6, NULL, 0);
}

static uint8 A(float a) { return (uint8)Clampf(a * cfg.opacity * 255.0f, 0, 255); }

static void Text(SDL_Renderer *r, const char *str, float cx, float cy, float px, SDL_Color col)
{
    int32 len = (int32)strlen(str);
    float x0  = cx - len * 8 * px * 0.5f;
    float y0  = cy - 8 * px * 0.5f;
    static SDL_FRect rects[64 * 48];
    int32 n = 0;
    SDL_SetRenderDrawColor(r, col.r, col.g, col.b, col.a);
    for (int32 i = 0; i < len && i < 48; ++i) {
        uint8 ch = (uint8)str[i] & 0x7F;
        uint8 *g = &devTextStencil[0x40 * ch];
        for (int32 y = 0; y < 8; ++y)
            for (int32 x = 0; x < 8; ++x)
                if (g[y * 8 + x])
                    rects[n++] = { x0 + (i * 8 + x) * px, y0 + y * px, px, px };
    }
    SDL_RenderFillRectsF(r, rects, n);
}

static bool32 ControllerConnected()
{
    for (int32 i = 0; i < SDL_NumJoysticks(); ++i)
        if (SDL_IsGameController(i))
            return true;
    return false;
}

void Draw(SDL_Renderer *renderer)
{
    if (!cfgLoaded)
        LoadConfig();

    // with a game controller connected, hide the controls until the screen is touched again
    if (!editing && ControllerConnected() && SDL_GetTicks() - lastTouchTicks > 10000)
        return;

    int32 lw = 0, lh = 0;
    SDL_RenderGetLogicalSize(renderer, &lw, &lh);
    SDL_RenderSetLogicalSize(renderer, 0, 0); // draw in real pixels, over the whole screen (pillarboxes included)
    SDL_RenderSetViewport(renderer, NULL);
    SDL_RenderSetScale(renderer, 1.0f, 1.0f);

    int32 w = 0, h = 0;
    SDL_GetRendererOutputSize(renderer, &w, &h);
    if (w > 0 && h > 0) {
        outW = w;
        outH = h;
    }

    float fw = (float)outW, fh = (float)outH;
    Layout l = GetLayout(fw, fh);
    SDL_SetRenderDrawBlendMode(renderer, SDL_BLENDMODE_BLEND);

    if (editing) {
        SDL_SetRenderDrawColor(renderer, 0, 0, 0, 0xA0);
        SDL_RenderFillRect(renderer, NULL);
    }

    // colours at full strength; the player's opacity setting scales them
    SDL_Color base   = { 0xFF, 0xFF, 0xFF, A(0.30f) };
    SDL_Color line   = { 0xFF, 0xFF, 0xFF, A(0.75f) };
    SDL_Color idle   = { 0xFF, 0xFF, 0xFF, A(0.85f) };
    SDL_Color active = { 0xFF, 0xFF, 0xFF, A(1.00f) };
    SDL_Color pushed = { 0xFF, 0xFF, 0xFF, A(0.65f) };

    float padR = l.r[CTRL_PAD], padX = l.x[CTRL_PAD], padY = l.y[CTRL_PAD];
    float thick = padR * 0.06f;

    // d-pad
    FillCircle(renderer, padX, padY, padR, base);
    Ring(renderer, padX, padY, padR, thick, line);
    float ad = padR * 0.85f, as = padR * 0.28f;
    Arrow(renderer, padX, padY, 0, -1, ad, as, heldUp ? active : idle);
    Arrow(renderer, padX, padY, 0, 1, ad, as, heldDown ? active : idle);
    Arrow(renderer, padX, padY, -1, 0, ad, as, heldLeft ? active : idle);
    Arrow(renderer, padX, padY, 1, 0, ad, as, heldRight ? active : idle);

    // jump
    float jR = l.r[CTRL_JUMP], jX = l.x[CTRL_JUMP], jY = l.y[CTRL_JUMP];
    FillCircle(renderer, jX, jY, jR, heldJump ? pushed : base);
    Ring(renderer, jX, jY, jR, thick, line);
    Arrow(renderer, jX, jY + jR * 0.2f, 0, -1, jR * 0.55f, jR * 0.45f, heldJump ? active : idle);

    // pause
    float pR = l.r[CTRL_PAUSE], pX = l.x[CTRL_PAUSE], pY = l.y[CTRL_PAUSE];
    FillCircle(renderer, pX, pY, pR, heldPause ? pushed : base);
    Ring(renderer, pX, pY, pR, thick * 0.6f, line);
    float bw = pR * 0.22f, bh = pR * 0.9f;
    Bar(renderer, pX - bw * 1.6f, pY - bh * 0.5f, bw, bh, heldPause ? active : idle);
    Bar(renderer, pX + bw * 0.6f, pY - bh * 0.5f, bw, bh, heldPause ? active : idle);

    // holding pause: a ring fills up until the layout editor opens
    if (!editing && pauseHoldStart) {
        uint32 held = SDL_GetTicks() - pauseHoldStart;
        if (held > 300) {
            float frac       = Clampf((float)held / EDIT_HOLD_MS, 0, 1);
            SDL_Color yellow = { 0xFF, 0xD8, 0x30, 0xF0 };
            int32 segs       = (int32)(48 * frac);
            float rr = pR * 1.45f, th = pR * 0.22f;
            for (int32 i = 0; i < segs; ++i) {
                float a0 = -1.5707963f + (float)i / 48 * 6.2831853f, a1 = -1.5707963f + (float)(i + 1) / 48 * 6.2831853f;
                SDL_Vertex v[6] = {
                    { { pX + cosf(a0) * rr, pY + sinf(a0) * rr }, yellow, { 0, 0 } },
                    { { pX + cosf(a1) * rr, pY + sinf(a1) * rr }, yellow, { 0, 0 } },
                    { { pX + cosf(a0) * (rr - th), pY + sinf(a0) * (rr - th) }, yellow, { 0, 0 } },
                    { { pX + cosf(a0) * (rr - th), pY + sinf(a0) * (rr - th) }, yellow, { 0, 0 } },
                    { { pX + cosf(a1) * rr, pY + sinf(a1) * rr }, yellow, { 0, 0 } },
                    { { pX + cosf(a1) * (rr - th), pY + sinf(a1) * (rr - th) }, yellow, { 0, 0 } },
                };
                SDL_RenderGeometry(renderer, NULL, v, 6, NULL, 0);
            }
        }
    }

    if (editing) {
        SDL_Color yellow = { 0xFF, 0xD8, 0x30, 0xFF };
        for (int32 c = 0; c < CTRL_COUNT; ++c) Ring(renderer, l.x[c], l.y[c], l.r[c] * 1.12f, l.r[c] * 0.05f + 2, yellow);

        float px = fh / 240.0f * 1.25f; // dev font pixel size
        if (px < 1)
            px = 1;
        SDL_Color white = { 0xFF, 0xFF, 0xFF, 0xFF };
        Text(renderer, "TOUCH CONTROLS", fw * 0.5f, fh * 0.12f, px * 1.4f, yellow);
        Text(renderer, "DRAG THE BUTTONS TO MOVE THEM", fw * 0.5f, fh * 0.21f, px, white);

        for (int32 b = 0; b < EDITBTN_COUNT; ++b) {
            Rect r = EditButtonRect(b, fw, fh);
            SDL_FRect fr = { r.x, r.y, r.w, r.h };
            if (b == EDITBTN_DONE)
                SDL_SetRenderDrawColor(renderer, 0x20, 0x90, 0x40, 0xF0);
            else
                SDL_SetRenderDrawColor(renderer, 0x30, 0x30, 0x48, 0xF0);
            SDL_RenderFillRectF(renderer, &fr);
            SDL_SetRenderDrawColor(renderer, 0xFF, 0xFF, 0xFF, btnWasTouched[b] ? 0xFF : 0x90);
            for (int32 i = 0; i < (int32)(px > 2 ? px : 2); ++i) {
                SDL_FRect o = { r.x + i, r.y + i, r.w - 2 * i, r.h - 2 * i };
                SDL_RenderDrawRectF(renderer, &o);
            }
            float tpx = px;
            while (tpx > 0.5f && strlen(editLabels[b]) * 8 * tpx > r.w * 0.9f) tpx -= 0.25f;
            Text(renderer, editLabels[b], r.x + r.w * 0.5f, r.y + r.h * 0.5f, tpx, white);
        }

        char info[64];
        snprintf(info, sizeof(info), "SIZE %d%%   SEE-THROUGH %d%%", (int32)(cfg.size * 100 + 0.5f), (int32)((1.0f - cfg.opacity) * 100 + 0.5f));
        Text(renderer, info, fw * 0.5f, fh * 0.47f, px, white);
    }

    // back to the engine's own scaling
    if (lw > 0 && lh > 0)
        SDL_RenderSetLogicalSize(renderer, lw, lh);
}
#endif

} // namespace TouchOverlay
} // namespace RSDK

#endif
