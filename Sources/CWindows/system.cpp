// Apps, windows, the clipboard, sound, power and the other things windows can do.
#include "shared.h"
#include <initguid.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <shellapi.h>
#include <mmdeviceapi.h>
#include <endpointvolume.h>
#include <dwmapi.h>
#include <powrprof.h>
#include <winhttp.h>
#include <ws2tcpip.h>
#include <string>
#include <vector>

namespace {
// spelled out, because older headers don't have them
const GUID APPS = { 0x1e87508d, 0x89c2, 0x42f0, { 0x8a, 0x7e, 0x64, 0x5a, 0x0f, 0x50, 0xca, 0x58 } };
const GUID ITEMS = { 0x94f60519, 0x2850, 0x4924, { 0xaa, 0x5a, 0xd1, 0x5e, 0x84, 0x86, 0x80, 0x39 } };

/// The speakers, or whatever's in use now.
bool speakers(Held<IAudioEndpointVolume> &v) {
    Held<IMMDeviceEnumerator> all; Held<IMMDevice> d;
    return SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, __uuidof(IMMDeviceEnumerator), all.raw()))
        && SUCCEEDED(all->GetDefaultAudioEndpoint(eRender, eConsole, d.out()))
        && SUCCEEDED(d->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr, v.raw()));
}

std::wstring exe_of(HWND w) {
    DWORD pid = 0;
    GetWindowThreadProcessId(w, &pid);
    HANDLE p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!p) return L"";
    wchar_t s[1024];
    DWORD n = 1024;
    bool fine = QueryFullProcessImageNameW(p, 0, s, &n);
    CloseHandle(p);
    return fine ? std::wstring(s, n) : L"";
}

struct Looking { PWFound found; void *ctx; };

BOOL CALLBACK each(HWND w, LPARAM p) {
    if (!IsWindowVisible(w) || GetWindow(w, GW_OWNER)) return TRUE;
    LONG_PTR style = GetWindowLongPtrW(w, GWL_EXSTYLE);
    if ((style & WS_EX_TOOLWINDOW) || (style & WS_EX_NOACTIVATE)) return TRUE;
    // store apps keep hidden windows around, which say they're visible
    DWORD cloaked = 0;
    if (SUCCEEDED(DwmGetWindowAttribute(w, 14 /* DWMWA_CLOAKED */, &cloaked, sizeof cloaked)) && cloaked) return TRUE;
    wchar_t title[512];
    if (!GetWindowTextW(w, title, 512) || !wcscmp(title, L"Program Manager")) return TRUE;
    auto l = reinterpret_cast<Looking *>(p);
    l->found(l->ctx, plain(title), plain(exe_of(w).c_str()), reinterpret_cast<uint64_t>(w));
    return TRUE;
}

bool open_clipboard() {
    for (int i = 0; i < 10; i++) { if (OpenClipboard(main_window())) return true; Sleep(8); }
    return false;
}

constexpr wchar_t LOOK[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr wchar_t LOGIN[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
}

extern "C" {

void pw_apps(PWFound found, void *ctx) {
    // the same list as the start menu, with desktop and store apps together
    Held<IShellItem> folder; Held<IEnumShellItems> all;
    if (FAILED(SHGetKnownFolderItem(APPS, KF_FLAG_DEFAULT, nullptr, IID_PPV_ARGS(folder.out())))) return;
    if (FAILED(folder->BindToHandler(nullptr, ITEMS, IID_PPV_ARGS(all.out())))) return;
    for (;;) {
        Held<IShellItem> i;
        if (all->Next(1, i.out(), nullptr) != S_OK) break;
        LPWSTR name = nullptr, id = nullptr;
        if (SUCCEEDED(i->GetDisplayName(SIGDN_NORMALDISPLAY, &name)) && SUCCEEDED(i->GetDisplayName(SIGDN_PARENTRELATIVEPARSING, &id))) found(ctx, plain(name), plain(id), 0);
        CoTaskMemFree(name);
        CoTaskMemFree(id);
    }
}

int pw_icon(PWText path, int side, uint32_t *pixels) {
    Held<IShellItemImageFactory> f;
    HBITMAP b = nullptr;
    if (FAILED(SHCreateItemFromParsingName(wide(path), nullptr, IID_PPV_ARGS(f.out())))) return 0;
    if (FAILED(f->GetImage({ side, side }, SIIGBF_ICONONLY, &b))) return 0;
    BITMAP is = {};
    GetObjectW(b, sizeof is, &is);
    BITMAPINFO i = {};
    i.bmiHeader.biSize = sizeof i.bmiHeader;
    i.bmiHeader.biWidth = side;
    i.bmiHeader.biHeight = -side;
    i.bmiHeader.biPlanes = 1;
    i.bmiHeader.biBitCount = 32;
    HDC dc = GetDC(nullptr);
    int lines = is.bmWidth == side && is.bmHeight == side ? GetDIBits(dc, b, 0, side, pixels, &i, DIB_RGB_COLORS) : 0;
    ReleaseDC(nullptr, dc);
    DeleteObject(b);
    if (lines != side) return 0;
    // old icons have no see-through part at all, which would leave them invisible
    bool any = false;
    for (int n = 0; n < side * side; n++) if (pixels[n] >> 24) { any = true; break; }
    if (!any) for (int n = 0; n < side * side; n++) if (pixels[n]) pixels[n] |= 0xFF000000;
    return 1;
}

void pw_windows(PWFound found, void *ctx) { Looking l = { found, ctx }; EnumWindows(each, reinterpret_cast<LPARAM>(&l)); }

void pw_window_front(uint64_t h) {
    HWND w = reinterpret_cast<HWND>(h);
    if (IsIconic(w)) ShowWindow(w, SW_RESTORE);
    SetForegroundWindow(w);
}
void pw_window_close(uint64_t h) { PostMessageW(reinterpret_cast<HWND>(h), WM_CLOSE, 0, 0); }

int pw_open(PWText what, PWText arguments, int hidden) {
    SHELLEXECUTEINFOW i = {};
    i.cbSize = sizeof i;
    i.fMask = SEE_MASK_FLAG_NO_UI;
    i.lpFile = wide(what);
    i.lpParameters = arguments ? wide(arguments) : nullptr;
    i.nShow = hidden ? SW_HIDE : SW_SHOWNORMAL;
    return ShellExecuteExW(&i) ? 1 : 0;
}

int pw_reveal(PWText path) {
    LPITEMIDLIST l = nullptr;
    if (FAILED(SHParseDisplayName(wide(path), nullptr, &l, 0, nullptr))) return 0;
    HRESULT r = SHOpenFolderAndSelectItems(l, 0, nullptr, 0);
    CoTaskMemFree(l);
    return SUCCEEDED(r);
}

// ---- the clipboard

void pw_copy(PWText s, int secret) {
    size_t bytes = (wcslen(wide(s)) + 1) * 2;
    HGLOBAL m = GlobalAlloc(GMEM_MOVEABLE, bytes);
    if (!m) return;
    memcpy(GlobalLock(m), s, bytes);
    GlobalUnlock(m);
    if (!open_clipboard()) { GlobalFree(m); return; }
    EmptyClipboard();
    if (!SetClipboardData(CF_UNICODETEXT, m)) GlobalFree(m);
    if (secret) {
        // what password managers do, so no clipboard history keeps it
        for (auto name : { L"ExcludeClipboardContentFromMonitorProcessing", L"CanIncludeInClipboardHistory", L"CanUploadToCloudClipboard" }) {
            HGLOBAL no = GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, sizeof(DWORD));
            if (no && !SetClipboardData(RegisterClipboardFormatW(name), no)) GlobalFree(no);
        }
    }
    CloseClipboard();
}

int pw_clipboard_private(void) {
    static UINT never = RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing"), keep = RegisterClipboardFormatW(L"CanIncludeInClipboardHistory"), old = RegisterClipboardFormatW(L"Clipboard Viewer Ignore");
    if (IsClipboardFormatAvailable(never) || IsClipboardFormatAvailable(old)) return 1;
    if (!IsClipboardFormatAvailable(keep)) return 0;
    // when it can't be read, take it as a no
    int hidden = 1;
    if (open_clipboard()) {
        if (HANDLE h = GetClipboardData(keep)) if (auto p = static_cast<DWORD *>(GlobalLock(h))) { hidden = GlobalSize(h) < sizeof(DWORD) || *p == 0; GlobalUnlock(h); }
        CloseClipboard();
    }
    return hidden;
}

uint16_t *pw_clipboard(void) {
    if (!IsClipboardFormatAvailable(CF_UNICODETEXT) || !open_clipboard()) return nullptr;
    uint16_t *out = nullptr;
    if (HANDLE h = GetClipboardData(CF_UNICODETEXT)) if (auto p = static_cast<wchar_t *>(GlobalLock(h))) {
        size_t n = wcsnlen(p, GlobalSize(h) / 2);
        if (n < 2500000 && (out = static_cast<uint16_t *>(malloc((n + 1) * 2)))) { memcpy(out, p, n * 2); out[n] = 0; }
        GlobalUnlock(h);
    }
    CloseClipboard();
    return out;
}

// ---- sound

int pw_volume(void) { Held<IAudioEndpointVolume> v; float f = 0; return speakers(v) && SUCCEEDED(v->GetMasterVolumeLevelScalar(&f)) ? int(f * 100 + 0.5f) : -1; }
int pw_set_volume(int n) { Held<IAudioEndpointVolume> v; return speakers(v) && SUCCEEDED(v->SetMasterVolumeLevelScalar(float(n < 0 ? 0 : n > 100 ? 100 : n) / 100.f, nullptr)); }
int pw_muted(void) { Held<IAudioEndpointVolume> v; BOOL b = FALSE; return speakers(v) && SUCCEEDED(v->GetMute(&b)) ? b != 0 : -1; }
int pw_set_muted(int on) { Held<IAudioEndpointVolume> v; return speakers(v) && SUCCEEDED(v->SetMute(on, nullptr)); }

void pw_press(int vk) {
    INPUT i[2] = {};
    i[0].type = i[1].type = INPUT_KEYBOARD;
    i[0].ki.wVk = i[1].ki.wVk = WORD(vk);
    i[1].ki.dwFlags = KEYEVENTF_KEYUP;
    SendInput(2, i, sizeof(INPUT));
}
void pw_beep(void) { MessageBeep(MB_ICONASTERISK); }

// ---- power

void pw_awake(int on) { SetThreadExecutionState(on ? ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED : ES_CONTINUOUS); }
int pw_lock(void) { return LockWorkStation(); }
void pw_sleep(void) { SetSuspendState(FALSE, FALSE, FALSE); }
void pw_display_off(void) { PostMessageW(GetDesktopWindow(), WM_SYSCOMMAND, SC_MONITORPOWER, 2); }
void pw_screensaver(void) { PostMessageW(GetDesktopWindow(), WM_SYSCOMMAND, SC_SCREENSAVE, 0); }

int pw_empty_bin(void) {
    SHQUERYRBINFO i = {};
    i.cbSize = sizeof i;
    if (SUCCEEDED(SHQueryRecycleBinW(nullptr, &i)) && i.i64NumItems == 0) return 2;
    return SUCCEEDED(SHEmptyRecycleBinW(nullptr, nullptr, SHERB_NOCONFIRMATION | SHERB_NOPROGRESSUI | SHERB_NOSOUND));
}

// ---- settings windows keeps

int pw_dark(void) {
    DWORD light = 1, n = sizeof light;
    RegGetValueW(HKEY_CURRENT_USER, LOOK, L"AppsUseLightTheme", RRF_RT_REG_DWORD, nullptr, &light, &n);
    return light == 0;
}

void pw_set_dark(int on) {
    DWORD light = on ? 0 : 1;
    for (auto name : { L"AppsUseLightTheme", L"SystemUsesLightTheme" }) RegSetKeyValueW(HKEY_CURRENT_USER, LOOK, name, REG_DWORD, &light, sizeof light);
    SendNotifyMessageW(HWND_BROADCAST, WM_SETTINGCHANGE, 0, reinterpret_cast<LPARAM>(L"ImmersiveColorSet"));
}

int pw_at_login(void) { return RegGetValueW(HKEY_CURRENT_USER, LOGIN, L"potassium", RRF_RT_REG_SZ, nullptr, nullptr, nullptr) == ERROR_SUCCESS; }

int pw_set_at_login(int on) {
    if (!on) return RegDeleteKeyValueW(HKEY_CURRENT_USER, LOGIN, L"potassium") == ERROR_SUCCESS;
    wchar_t me[1024];
    DWORD n = GetModuleFileNameW(nullptr, me, 1024);
    if (!n || n >= 1024) return 0;
    std::wstring s = L"\"" + std::wstring(me) + L"\" --quiet";
    return RegSetKeyValueW(HKEY_CURRENT_USER, LOGIN, L"potassium", REG_SZ, s.c_str(), DWORD((s.size() + 1) * 2)) == ERROR_SUCCESS;
}

// ---- the network

int pw_local_ip(char *out, int size) {
    WSADATA d;
    if (WSAStartup(MAKEWORD(2, 2), &d)) return 0;
    // connecting this kind of socket sends nothing. it only asks which way out would be used
    SOCKET s = socket(AF_INET, SOCK_DGRAM, 0);
    sockaddr_in to = {};
    to.sin_family = AF_INET;
    to.sin_port = htons(53);
    inet_pton(AF_INET, "192.0.2.1", &to.sin_addr);
    int n = sizeof to;
    bool fine = s != INVALID_SOCKET && !connect(s, reinterpret_cast<sockaddr *>(&to), sizeof to) && !getsockname(s, reinterpret_cast<sockaddr *>(&to), &n) && inet_ntop(AF_INET, &to.sin_addr, out, size);
    if (s != INVALID_SOCKET) closesocket(s);
    WSACleanup();
    return fine;
}

uint8_t *pw_fetch(PWText host, PWText path, int *count) {
    std::vector<uint8_t> all;
    bool fine = false;
    HINTERNET s = WinHttpOpen(L"potassium", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, nullptr, nullptr, 0);
    if (s) WinHttpSetTimeouts(s, 8000, 8000, 8000, 15000);
    HINTERNET c = s ? WinHttpConnect(s, wide(host), INTERNET_DEFAULT_HTTPS_PORT, 0) : nullptr;
    HINTERNET r = c ? WinHttpOpenRequest(c, L"GET", wide(path), nullptr, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE) : nullptr;
    DWORD code = 0, n = sizeof code;
    if (r && WinHttpSendRequest(r, nullptr, 0, nullptr, 0, 0, 0) && WinHttpReceiveResponse(r, nullptr)
        && WinHttpQueryHeaders(r, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, nullptr, &code, &n, nullptr) && code == 200) {
        for (;;) {
            uint8_t part[8192];
            DWORD got = 0;
            if (!WinHttpReadData(r, part, sizeof part, &got) || all.size() + got > 4000000) break;
            if (!got) { fine = true; break; }
            all.insert(all.end(), part, part + got);
        }
    }
    for (auto h : { r, c, s }) if (h) WinHttpCloseHandle(h);
    if (!fine || all.empty()) return nullptr;
    auto out = static_cast<uint8_t *>(malloc(all.size()));
    if (!out) return nullptr;
    memcpy(out, all.data(), all.size());
    *count = int(all.size());
    return out;
}

void pw_free(void *p) { free(p); }

}
