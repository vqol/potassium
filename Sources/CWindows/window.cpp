// The launcher's window, the small message window, the shortcut, the tray icon and the message loop.
#include "shared.h"
#include <windowsx.h>
#include <shellapi.h>
#include <shellscalingapi.h>
#include <imm.h>
#include <algorithm>
#include <string>
#include <vector>

namespace {
PWCalls calls;
Surface panel, hud;
double margin;                       // room for the shadow, around the launcher
HWND before;                         // what was in front when the launcher opened
bool stale, hiding;
HANDLE only;
UINT summon_message, taskbar_message;
wchar_t high;                        // the first half of a letter that comes in two
struct Entry { int id; std::wstring title; bool ticked; };
std::vector<Entry> menu;
std::wstring tray_tip;
constexpr UINT RUN = WM_APP + 1, TRAY = WM_APP + 2, REDRAW = WM_APP + 3;
constexpr UINT_PTR TICK = 1, HUD_AWAY = 2;

double scale_of(HWND w) { UINT d = GetDpiForWindow(w); return d ? d / 96.0 : 1; }

int mods() {
    auto down = [](int k) { return GetKeyState(k) < 0; };
    return (down(VK_CONTROL) ? PW_CTRL : 0) | (down(VK_SHIFT) ? PW_SHIFT : 0) | (down(VK_MENU) ? PW_ALT : 0);
}

void push(Surface &s) {
    POINT from = { 0, 0 };
    SIZE size = { s.across, s.down };
    BLENDFUNCTION mix = { AC_SRC_OVER, 0, 255, AC_SRC_ALPHA };
    UpdateLayeredWindow(s.window, nullptr, nullptr, &size, s.dc, &from, 0, &mix, ULW_ALPHA);
}

void draw(Surface &s, int which) {
    double k = scale_of(s.window);
    if (surface_size(s, s.width, s.height, k) && surface_paint(s, k, calls.paint, which)) push(s);
}

RECT screen(bool pointer) {
    POINT p = { 0, 0 };
    GetCursorPos(&p);
    MONITORINFO i = { sizeof i };
    GetMonitorInfoW(pointer ? MonitorFromPoint(p, MONITOR_DEFAULTTONEAREST) : MonitorFromWindow(panel.window, MONITOR_DEFAULTTOPRIMARY), &i);
    return i.rcWork;
}

/// Windows changes a window's scale when it lands on another screen, so move first and measure after.
void place(Surface &s, double down) {
    RECT r = screen(true);
    SetWindowPos(s.window, HWND_TOPMOST, r.left, r.top, 0, 0, SWP_NOSIZE | SWP_NOACTIVATE);
    double k = scale_of(s.window);
    int w = int(s.width * k + 0.5), h = int(s.height * k + 0.5);
    int x = r.left + (r.right - r.left - w) / 2, y = r.top + int((r.bottom - r.top - h) * down);
    SetWindowPos(s.window, HWND_TOPMOST, x, y, w, h, SWP_NOACTIVATE);
}

NOTIFYICONDATAW icon_data() {
    NOTIFYICONDATAW d = {};
    d.cbSize = sizeof d;
    d.hWnd = panel.window;
    d.uID = 1;
    return d;
}

void add_tray() {
    auto d = icon_data();
    d.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
    d.uCallbackMessage = TRAY;
    d.hIcon = static_cast<HICON>(LoadImageW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(1), IMAGE_ICON, GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), LR_SHARED));
    if (!d.hIcon) d.hIcon = LoadIconW(nullptr, IDI_APPLICATION);
    wcsncpy_s(d.szTip, tray_tip.c_str(), _TRUNCATE);
    Shell_NotifyIconW(NIM_ADD, &d);
    d.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &d);
}

void show_menu() {
    HMENU m = CreatePopupMenu();
    for (auto &e : menu) {
        if (e.id == 0) AppendMenuW(m, MF_SEPARATOR, 0, nullptr);
        else AppendMenuW(m, MF_STRING | (e.ticked ? MF_CHECKED : 0), e.id, e.title.c_str());
    }
    POINT p;
    GetCursorPos(&p);
    SetForegroundWindow(panel.window);      // or it won't go away when you click somewhere else
    int id = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, p.x, p.y, 0, panel.window, nullptr);
    DestroyMenu(m);
    if (id) calls.menu(id);
}

LRESULT CALLBACK events(HWND w, UINT m, WPARAM a, LPARAM b) {
    if (w != panel.window) return DefWindowProcW(w, m, a, b);
    if (m == summon_message && m) { calls.summon(); return 0; }
    if (m == taskbar_message && m) { if (!tray_tip.empty()) add_tray(); return 0; }
    auto mouse = [&](int kind) {
        double k = scale_of(w);
        calls.mouse(kind, GET_X_LPARAM(b) / k - margin, GET_Y_LPARAM(b) / k - margin);
    };
    switch (m) {
    case RUN: reinterpret_cast<void (*)(void *)>(a)(reinterpret_cast<void *>(b)); return 0;
    case REDRAW: stale = false; if (IsWindowVisible(w)) draw(panel, 0); return 0;
    case WM_HOTKEY: calls.summon(); return 0;
    case TRAY:
        if (LOWORD(b) == NIN_SELECT || LOWORD(b) == NIN_KEYSELECT || LOWORD(b) == NIN_BALLOONUSERCLICK) calls.summon();
        else if (LOWORD(b) == WM_CONTEXTMENU) show_menu();
        return 0;
    case WM_TIMER:
        if (a == TICK) calls.tick();
        else if (a == HUD_AWAY) { KillTimer(w, HUD_AWAY); ShowWindow(hud.window, SW_HIDE); }
        return 0;
    case WM_CLIPBOARDUPDATE: calls.clip(); return 0;
    case WM_ACTIVATE: if (LOWORD(a) == WA_INACTIVE && !hiding && IsWindowVisible(w)) calls.lost(); return 0;
    case WM_MOUSEMOVE: mouse(PW_MOVE); return 0;
    case WM_LBUTTONDOWN: mouse(PW_DOWN); return 0;
    case WM_MOUSEWHEEL: calls.mouse(PW_WHEEL, 0, GET_WHEEL_DELTA_WPARAM(a) / 120.0); return 0;
    case WM_CHAR: {
        wchar_t c = wchar_t(a);
        if (IS_HIGH_SURROGATE(c)) { high = c; return 0; }
        if (IS_LOW_SURROGATE(c)) { if (high) calls.typed(0x10000 + ((high - 0xD800) << 10) + (c - 0xDC00)); high = 0; return 0; }
        high = 0;
        if (c >= 32 && c != 127) calls.typed(c);
        return 0;
    }
    case WM_SYSCHAR: return 0;              // no beep, and no window menu
    case WM_SYSCOMMAND: if ((a & 0xFFF0) == SC_KEYMENU) return 0; break;
    case WM_DPICHANGED: if (IsWindowVisible(w)) { place(panel, 0.3); draw(panel, 0); } return 0;
    case WM_CLOSE: calls.lost(); return 0;
    case WM_QUERYENDSESSION: return TRUE;
    }
    return DefWindowProcW(w, m, a, b);
}
}

HWND main_window() { return panel.window; }

extern "C" {

int pw_start(PWCalls c, double width, double height, double room) {
    calls = c;
    margin = room;
    summon_message = RegisterWindowMessageW(L"potassium.summon");
    only = CreateMutexW(nullptr, FALSE, L"potassium.only");
    if (GetLastError() == ERROR_ALREADY_EXISTS) {
        if (HWND other = FindWindowW(L"potassium.panel", nullptr)) {
            DWORD pid = 0;
            GetWindowThreadProcessId(other, &pid);
            AllowSetForegroundWindow(pid);
            PostMessageW(other, summon_message, 0, 0);
        }
        return 0;
    }
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    OleInitialize(nullptr);
    taskbar_message = RegisterWindowMessageW(L"TaskbarCreated");
    WNDCLASSEXW k = {};
    k.cbSize = sizeof k;
    k.lpfnWndProc = events;
    k.hInstance = GetModuleHandleW(nullptr);
    k.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    k.lpszClassName = L"potassium.panel";
    RegisterClassExW(&k);
    k.lpszClassName = L"potassium.hud";
    RegisterClassExW(&k);
    panel.width = width + room * 2;
    panel.height = height + room * 2;
    panel.window = CreateWindowExW(WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_TOPMOST, L"potassium.panel", L"potassium", WS_POPUP, 0, 0, 10, 10, nullptr, nullptr, k.hInstance, nullptr);
    hud.window = CreateWindowExW(WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT, L"potassium.hud", L"potassium message", WS_POPUP, 0, 0, 10, 10, nullptr, nullptr, k.hInstance, nullptr);
    if (!panel.window || !hud.window || !draw_start()) return -1;
    AddClipboardFormatListener(panel.window);
    return 1;
}

int pw_run(void) {
    MSG m;
    while (GetMessageW(&m, nullptr, 0, 0) > 0) {
        // an input method gets its keys first, as VK_PROCESSKEY
        if ((m.message == WM_KEYDOWN || m.message == WM_SYSKEYDOWN) && m.hwnd == panel.window && m.wParam != VK_PROCESSKEY && calls.key(int(m.wParam), mods())) continue;
        TranslateMessage(&m);
        DispatchMessageW(&m);
    }
    return int(m.wParam);
}

void pw_quit(void) {
    pw_awake(0);
    if (!tray_tip.empty()) { auto d = icon_data(); Shell_NotifyIconW(NIM_DELETE, &d); }
    PostQuitMessage(0);
}

void pw_post(void (*run)(void *), void *what) { PostMessageW(panel.window, RUN, reinterpret_cast<WPARAM>(run), reinterpret_cast<LPARAM>(what)); }
void pw_com_begin(void) { CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE); }
void pw_com_end(void) { CoUninitialize(); }

void pw_timer(int ms) { if (ms > 0) SetTimer(panel.window, TICK, ms, nullptr); else KillTimer(panel.window, TICK); }

int pw_hotkey(int m, int vk) {
    UnregisterHotKey(panel.window, 1);
    if (!vk) return 1;
    UINT f = MOD_NOREPEAT | (m & PW_CTRL ? MOD_CONTROL : 0) | (m & PW_SHIFT ? MOD_SHIFT : 0) | (m & PW_ALT ? MOD_ALT : 0);
    return RegisterHotKey(panel.window, 1, f, vk) ? 1 : 0;
}

void pw_tray(PWText tip) { tray_tip = wide(tip); add_tray(); }
void pw_menu_clear(void) { menu.clear(); }
void pw_menu_add(int id, PWText title, int ticked) { menu.push_back({ id, wide(title), ticked != 0 }); }

void pw_notify(PWText title, PWText body) {
    auto d = icon_data();
    d.uFlags = NIF_INFO;
    d.dwInfoFlags = NIIF_NONE;
    wcsncpy_s(d.szInfoTitle, wide(title), _TRUNCATE);
    wcsncpy_s(d.szInfo, wide(body), _TRUNCATE);
    Shell_NotifyIconW(NIM_MODIFY, &d);
}

void pw_show(void) {
    HWND front = GetForegroundWindow();
    if (front && front != panel.window) before = front;
    place(panel, 0.3);
    draw(panel, 0);
    ShowWindow(panel.window, SW_SHOW);
    if (!SetForegroundWindow(panel.window)) {
        // windows only lets the app you last touched come forward. a pressed key counts
        INPUT i[2] = {};
        i[0].type = i[1].type = INPUT_KEYBOARD;
        i[0].ki.wVk = i[1].ki.wVk = VK_F24;
        i[1].ki.dwFlags = KEYEVENTF_KEYUP;
        SendInput(2, i, sizeof(INPUT));
        SetForegroundWindow(panel.window);
    }
    SetFocus(panel.window);
}

void pw_hide(int give_back) {
    if (!IsWindowVisible(panel.window)) return;
    hiding = true;
    if (give_back && before && IsWindow(before)) SetForegroundWindow(before);
    ShowWindow(panel.window, SW_HIDE);
    hiding = false;
}

int pw_visible(void) { return IsWindowVisible(panel.window) ? 1 : 0; }
void pw_redraw(void) { if (!stale) { stale = true; PostMessageW(panel.window, REDRAW, 0, 0); } }

void pw_hud(double w, double h, int ms) {
    hud.width = w; hud.height = h;
    place(hud, 0.88);
    draw(hud, 1);
    ShowWindow(hud.window, SW_SHOWNOACTIVATE);
    SetTimer(panel.window, HUD_AWAY, ms, nullptr);
}

void pw_paste(void) {
    if (!before || !IsWindow(before)) return;
    SetForegroundWindow(before);
    // it's in front straight away, but it can take a moment to say which part of it gets the keys
    DWORD thread = GetWindowThreadProcessId(before, nullptr);
    bool ready = false;
    for (int n = 0; n < 40 && !ready; n++) {
        GUITHREADINFO i = {};
        i.cbSize = sizeof i;
        ready = GetForegroundWindow() == before && GetGUIThreadInfo(thread, &i) && i.hwndFocus;
        if (!ready) Sleep(10);
    }
    if (GetForegroundWindow() != before) return;
    std::vector<INPUT> all;
    auto press = [&](WORD k, bool up) {
        INPUT i = {};
        i.type = INPUT_KEYBOARD;
        i.ki.wVk = k;
        i.ki.wScan = WORD(MapVirtualKeyW(k, MAPVK_VK_TO_VSC));
        i.ki.dwFlags = up ? KEYEVENTF_KEYUP : 0;
        all.push_back(i);
    };
    // anything still held would make it a different shortcut
    for (WORD k : { VK_LMENU, VK_RMENU, VK_LSHIFT, VK_RSHIFT, VK_LWIN, VK_RWIN }) if (GetAsyncKeyState(k) < 0) press(k, true);
    press(VK_CONTROL, false); press('V', false); press('V', true); press(VK_CONTROL, true);
    SendInput(UINT(all.size()), all.data(), sizeof(INPUT));
}

int pw_snapshot(PWText png, int which, double w, double h) {
    Surface s;
    s.window = panel.window;
    bool fine = surface_size(s, which ? w : panel.width, which ? h : panel.height, 2) && surface_paint(s, 2, calls.paint, which) && surface_save(s, wide(png));
    if (s.dc) { SelectObject(s.dc, s.before); DeleteObject(s.bitmap); DeleteDC(s.dc); }
    return fine;
}

void pw_caret(double x, double y) {
    HIMC c = ImmGetContext(panel.window);
    if (!c) return;
    double k = scale_of(panel.window);
    COMPOSITIONFORM f = {};
    f.dwStyle = CFS_POINT;
    f.ptCurrentPos = { LONG((x + margin) * k), LONG((y + margin) * k) };
    ImmSetCompositionWindow(c, &f);
    ImmReleaseContext(panel.window, c);
}

}
