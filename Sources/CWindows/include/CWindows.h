// What the windows app asks of windows. Plain c, so swift can call it.
// Text is utf-16 and ends in a zero. Everything is for the main thread unless it says otherwise.
#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef const uint16_t *PWText;

enum { PW_CTRL = 1, PW_SHIFT = 2, PW_ALT = 4 };
enum { PW_MOVE = 0, PW_DOWN = 1, PW_WHEEL = 2 };

typedef struct {
    void (*paint)(int hud);                     // draw the launcher, or the little message
    int (*key)(int vk, int mods);               // 1 when it was used
    void (*typed)(uint32_t letter);
    void (*mouse)(int kind, double x, double y);
    void (*summon)(void);                       // the shortcut, the tray icon, or a second copy being opened
    void (*lost)(void);                         // something else was clicked
    void (*clip)(void);                         // the clipboard changed
    void (*tick)(void);                         // the timer went off
    void (*menu)(int id);                       // picked from the tray menu
} PWCalls;

// ---- the app
int pw_start(PWCalls calls, double width, double height, double margin);  // 0 when another copy is already running
int pw_run(void);
void pw_quit(void);
void pw_post(void (*run)(void *), void *what);                             // any thread: run it on the main one
void pw_com_begin(void);                                                   // before using windows from another thread
void pw_com_end(void);
void pw_timer(int milliseconds);                                           // 0 stops it
int pw_hotkey(int mods, int vk);                                           // 0 when something else has it. vk 0 lets go
void pw_tray(PWText tip);
void pw_menu_clear(void);
void pw_menu_add(int id, PWText title, int ticked);
void pw_notify(PWText title, PWText body);

// ---- the window
void pw_show(void);
void pw_hide(int give_back);                                               // give_back: the app from before gets the keyboard
int pw_visible(void);
void pw_redraw(void);
void pw_hud(double width, double height, int milliseconds);
void pw_paste(void);                                                       // ctrl v, into the app from before
int pw_snapshot(PWText png, int hud, double width, double height);

// ---- drawing, only inside paint. colours are 0xAARRGGBB
void pw_fill(double x, double y, double w, double h, double r, uint32_t c);
void pw_outline(double x, double y, double w, double h, double r, double line, uint32_t c);
void pw_fade(double x, double y, double w, double h, double r, uint32_t top, uint32_t bottom);
void pw_text(PWText s, double x, double y, double w, double h, double size, int weight, uint32_t c, int align, int emoji); // align 0 left, 1 middle, 2 right
double pw_measure(PWText s, double size, int weight);
int pw_hit(PWText s, double size, int weight, double x);                   // which utf-16 unit is nearest
void pw_clip(double x, double y, double w, double h, double r);
void pw_unclip(void);
void pw_path_begin(double x, double y, double scale);
void pw_path_move(double x, double y);
void pw_path_line(double x, double y);
void pw_path_curve(double ax, double ay, double bx, double by, double x, double y);
void pw_path_arc(double rx, double ry, int large, int sweep, double x, double y);
void pw_path_close(void);
void pw_path_end(double line, uint32_t c);
int pw_image(const uint32_t *pixels, int side);                            // 0 when it didn't work
void pw_draw_image(int image, double x, double y, double side);
void pw_caret(double x, double y);                                         // where an input method should open

// ---- the rest of windows
typedef void (*PWFound)(void *ctx, PWText name, PWText id, uint64_t handle);
void pw_apps(PWFound found, void *ctx);                                    // any thread, after pw_com_begin
int pw_icon(PWText path, int side, uint32_t *pixels);                      // the same
void pw_windows(PWFound found, void *ctx);                                 // name is the title, id is the exe
void pw_window_front(uint64_t handle);
void pw_window_close(uint64_t handle);

int pw_open(PWText what, PWText arguments, int hidden);
int pw_reveal(PWText path);
void pw_copy(PWText s, int secret);
uint16_t *pw_clipboard(void);                                              // null when it isn't text, or asked not to be kept. pw_free it
int pw_clipboard_private(void);
int pw_volume(void);                                                       // 0 to 100, or -1
int pw_set_volume(int n);
int pw_muted(void);
int pw_set_muted(int on);
void pw_press(int vk);
void pw_awake(int on);
int pw_lock(void);
void pw_sleep(void);
void pw_display_off(void);
void pw_screensaver(void);
int pw_empty_bin(void);
int pw_dark(void);
void pw_set_dark(int on);
int pw_at_login(void);
int pw_set_at_login(int on);
int pw_local_ip(char *out, int size);                                      // any thread
uint8_t *pw_fetch(PWText host, PWText path, int *count);                   // any thread, https only. pw_free it
void pw_beep(void);
void pw_free(void *p);

#ifdef __cplusplus
}
#endif
