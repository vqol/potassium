#pragma once
#define WIN32_LEAN_AND_MEAN
#ifndef UNICODE
#define UNICODE
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#include <winsock2.h>
#include <windows.h>
#include <objbase.h>
#include "include/CWindows.h"

static_assert(sizeof(wchar_t) == 2, "windows text is utf-16");
inline const wchar_t *wide(PWText s) { return reinterpret_cast<const wchar_t *>(s); }
inline PWText plain(const wchar_t *s) { return reinterpret_cast<PWText>(s); }

/// Lets go of a com thing when it's done with.
template <class T> struct Held {
    T *p = nullptr;
    Held() = default;
    Held(const Held &) = delete;
    Held &operator=(const Held &) = delete;
    ~Held() { drop(); }
    void drop() { if (p) { p->Release(); p = nullptr; } }
    T **out() { drop(); return &p; }
    void **raw() { return reinterpret_cast<void **>(out()); }
    T *operator->() const { return p; }
    explicit operator bool() const { return p != nullptr; }
};

/// One see-through window and what's drawn on it.
struct Surface {
    HWND window = nullptr;
    double width = 0, height = 0;     // before scaling
    int across = 0, down = 0;         // in pixels
    HDC dc = nullptr;
    HBITMAP bitmap = nullptr;
    HGDIOBJ before = nullptr;
    uint32_t *pixels = nullptr;
};

HWND main_window();
bool draw_start();
bool surface_size(Surface &s, double w, double h, double scale);
bool surface_paint(Surface &s, double scale, void (*paint)(int), int hud);
bool surface_save(Surface &s, const wchar_t *path);
