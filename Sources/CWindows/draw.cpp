// Drawing, with direct2d. It's all done in ordinary memory and only when something changes,
// so nothing is kept on the graphics card and nothing runs while the window is away.
#include "shared.h"
#include <d2d1_1.h>
#include <d2d1helper.h>
#include <dwrite_2.h>
#include <wincodec.h>
#include <algorithm>
#include <map>
#include <string>
#include <tuple>
#include <vector>

namespace {
ID2D1Factory *factory;
IDWriteFactory *writer;
ID2D1DCRenderTarget *target;
ID2D1SolidColorBrush *brush;
ID2D1StrokeStyle *round_ends;
std::wstring family = L"Segoe UI";
std::map<std::tuple<int, int, int>, IDWriteTextFormat *> formats;
std::vector<ID2D1Bitmap *> images;
std::vector<bool> clips;                 // true for a rounded one
ID2D1PathGeometry *path;
ID2D1GeometrySink *sink;
bool figure;
D2D1_MATRIX_3X2_F path_place;

D2D1_COLOR_F colour(uint32_t c) { return D2D1::ColorF(c & 0xFFFFFF, float(c >> 24) / 255.f); }
D2D1_RECT_F box(double x, double y, double w, double h) { return D2D1::RectF(float(x), float(y), float(x + w), float(y + h)); }
D2D1_POINT_2F at(double x, double y) { return D2D1::Point2F(float(x), float(y)); }

IDWriteTextFormat *format(double size, int weight, int emoji) {
    auto key = std::make_tuple(int(size * 4 + 0.5), weight, emoji);
    auto hit = formats.find(key);
    if (hit != formats.end()) return hit->second;
    IDWriteTextFormat *f = nullptr;
    if (FAILED(writer->CreateTextFormat(emoji ? L"Segoe UI Emoji" : family.c_str(), nullptr, DWRITE_FONT_WEIGHT(weight), DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, float(size), L"en-gb", &f))) return nullptr;
    f->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
    f->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
    Held<IDWriteInlineObject> dots;
    DWRITE_TRIMMING trim = { DWRITE_TRIMMING_GRANULARITY_CHARACTER, 0, 0 };
    if (SUCCEEDED(writer->CreateEllipsisTrimmingSign(f, dots.out()))) f->SetTrimming(&trim, dots.p);
    formats[key] = f;
    return f;
}

bool layout(PWText s, double size, int weight, int emoji, double w, double h, Held<IDWriteTextLayout> &out) {
    auto f = format(size, weight, emoji);
    return f && SUCCEEDED(writer->CreateTextLayout(wide(s), UINT32(wcslen(wide(s))), f, float(std::max(w, 0.0)), float(std::max(h, 0.0)), out.out()));
}
}

bool draw_start() {
    if (target) return true;
    if (FAILED(D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, &factory))) return false;
    if (FAILED(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory), reinterpret_cast<IUnknown **>(&writer)))) return false;
    // windows 11 has a nicer one
    Held<IDWriteFontCollection> fonts;
    UINT32 n = 0; BOOL there = FALSE;
    if (SUCCEEDED(writer->GetSystemFontCollection(fonts.out())) && SUCCEEDED(fonts->FindFamilyName(L"Segoe UI Variable Text", &n, &there)) && there) family = L"Segoe UI Variable Text";
    auto p = D2D1::RenderTargetProperties(D2D1_RENDER_TARGET_TYPE_SOFTWARE, D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED));
    if (FAILED(factory->CreateDCRenderTarget(&p, &target))) return false;
    target->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    target->CreateSolidColorBrush(D2D1::ColorF(0), &brush);
    auto s = D2D1::StrokeStyleProperties(D2D1_CAP_STYLE_ROUND, D2D1_CAP_STYLE_ROUND, D2D1_CAP_STYLE_ROUND, D2D1_LINE_JOIN_ROUND);
    factory->CreateStrokeStyle(s, nullptr, 0, &round_ends);
    return brush && round_ends;
}

bool surface_size(Surface &s, double w, double h, double scale) {
    int across = int(w * scale + 0.5), down = int(h * scale + 0.5);
    s.width = w; s.height = h;
    if (s.pixels && across == s.across && down == s.down) return true;
    if (!s.dc) s.dc = CreateCompatibleDC(nullptr);
    BITMAPINFO i = {};
    i.bmiHeader.biSize = sizeof i.bmiHeader;
    i.bmiHeader.biWidth = across;
    i.bmiHeader.biHeight = -down;
    i.bmiHeader.biPlanes = 1;
    i.bmiHeader.biBitCount = 32;
    void *bits = nullptr;
    HBITMAP fresh = CreateDIBSection(s.dc, &i, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (!fresh) return false;
    HGDIOBJ old = SelectObject(s.dc, fresh);
    if (s.bitmap) DeleteObject(s.bitmap); else s.before = old;
    s.bitmap = fresh; s.pixels = static_cast<uint32_t *>(bits); s.across = across; s.down = down;
    return true;
}

bool surface_paint(Surface &s, double scale, void (*paint)(int), int hud) {
    if (!draw_start()) return false;
    RECT r = { 0, 0, s.across, s.down };
    if (FAILED(target->BindDC(s.dc, &r))) return false;
    target->SetDpi(float(96 * scale), float(96 * scale));
    target->BeginDraw();
    target->SetTransform(D2D1::Matrix3x2F::Identity());
    target->Clear(D2D1::ColorF(0, 0));
    paint(hud);
    while (!clips.empty()) pw_unclip();
    bool fine = SUCCEEDED(target->EndDraw());
    GdiFlush();
    return fine;
}

bool surface_save(Surface &s, const wchar_t *where) {
    Held<IWICImagingFactory> f; Held<IWICStream> file; Held<IWICBitmapEncoder> png; Held<IWICBitmapFrameEncode> frame; Held<IWICBitmap> b; Held<IWICFormatConverter> turned;
    GUID kind = GUID_WICPixelFormat32bppBGRA;
    return SUCCEEDED(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_IWICImagingFactory, f.raw()))
        && SUCCEEDED(f->CreateBitmapFromMemory(s.across, s.down, GUID_WICPixelFormat32bppPBGRA, s.across * 4, s.across * s.down * 4, reinterpret_cast<BYTE *>(s.pixels), b.out()))
        && SUCCEEDED(f->CreateFormatConverter(turned.out()))
        && SUCCEEDED(turned->Initialize(b.p, kind, WICBitmapDitherTypeNone, nullptr, 0, WICBitmapPaletteTypeCustom))
        && SUCCEEDED(f->CreateStream(file.out())) && SUCCEEDED(file->InitializeFromFilename(where, GENERIC_WRITE))
        && SUCCEEDED(f->CreateEncoder(GUID_ContainerFormatPng, nullptr, png.out())) && SUCCEEDED(png->Initialize(file.p, WICBitmapEncoderNoCache))
        && SUCCEEDED(png->CreateNewFrame(frame.out(), nullptr)) && SUCCEEDED(frame->Initialize(nullptr)) && SUCCEEDED(frame->SetSize(s.across, s.down))
        && SUCCEEDED(frame->SetPixelFormat(&kind)) && SUCCEEDED(frame->WriteSource(turned.p, nullptr)) && SUCCEEDED(frame->Commit()) && SUCCEEDED(png->Commit());
}

extern "C" {

void pw_fill(double x, double y, double w, double h, double r, uint32_t c) {
    brush->SetColor(colour(c));
    if (r <= 0) target->FillRectangle(box(x, y, w, h), brush);
    else target->FillRoundedRectangle(D2D1::RoundedRect(box(x, y, w, h), float(r), float(r)), brush);
}

void pw_outline(double x, double y, double w, double h, double r, double line, uint32_t c) {
    brush->SetColor(colour(c));
    double in = line / 2;
    target->DrawRoundedRectangle(D2D1::RoundedRect(box(x + in, y + in, w - line, h - line), float(r - in), float(r - in)), brush, float(line));
}

void pw_fade(double x, double y, double w, double h, double r, uint32_t top, uint32_t bottom) {
    D2D1_GRADIENT_STOP stops[2] = { { 0, colour(top) }, { 1, colour(bottom) } };
    Held<ID2D1GradientStopCollection> all; Held<ID2D1LinearGradientBrush> b;
    if (FAILED(target->CreateGradientStopCollection(stops, 2, all.out()))) return;
    if (FAILED(target->CreateLinearGradientBrush(D2D1::LinearGradientBrushProperties(at(x, y), at(x, y + h)), all.p, b.out()))) return;
    target->FillRoundedRectangle(D2D1::RoundedRect(box(x, y, w, h), float(r), float(r)), b.p);
}

void pw_text(PWText s, double x, double y, double w, double h, double size, int weight, uint32_t c, int align, int emoji) {
    Held<IDWriteTextLayout> l;
    if (w <= 0 || !layout(s, size, weight, emoji, w, h, l)) return;
    l->SetTextAlignment(align == 1 ? DWRITE_TEXT_ALIGNMENT_CENTER : align == 2 ? DWRITE_TEXT_ALIGNMENT_TRAILING : DWRITE_TEXT_ALIGNMENT_LEADING);
    brush->SetColor(colour(c));
    target->DrawTextLayout(at(x, y), l.p, brush, D2D1_DRAW_TEXT_OPTIONS(D2D1_DRAW_TEXT_OPTIONS_CLIP | 4 /* colour fonts */));
}

double pw_measure(PWText s, double size, int weight) {
    Held<IDWriteTextLayout> l;
    DWRITE_TEXT_METRICS m;
    if (!draw_start() || !layout(s, size, weight, 0, 100000, 100, l) || FAILED(l->GetMetrics(&m))) return 0;
    return m.widthIncludingTrailingWhitespace;
}

int pw_hit(PWText s, double size, int weight, double x) {
    Held<IDWriteTextLayout> l;
    BOOL after = FALSE, inside = FALSE;
    DWRITE_HIT_TEST_METRICS m;
    if (!draw_start() || !layout(s, size, weight, 0, 100000, 100, l) || FAILED(l->HitTestPoint(float(x), 50, &after, &inside, &m))) return 0;
    return int(m.textPosition + (after ? m.length : 0));
}

void pw_clip(double x, double y, double w, double h, double r) {
    if (r > 0) {
        Held<ID2D1RoundedRectangleGeometry> g;
        if (SUCCEEDED(factory->CreateRoundedRectangleGeometry(D2D1::RoundedRect(box(x, y, w, h), float(r), float(r)), g.out()))) {
            target->PushLayer(D2D1::LayerParameters(box(x, y, w, h), g.p), nullptr);
            clips.push_back(true);
            return;
        }
    }
    target->PushAxisAlignedClip(box(x, y, w, h), D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    clips.push_back(false);
}

void pw_unclip(void) {
    if (clips.empty()) return;
    if (clips.back()) target->PopLayer(); else target->PopAxisAlignedClip();
    clips.pop_back();
}

void pw_path_begin(double x, double y, double scale) {
    path_place = D2D1::Matrix3x2F(float(scale), 0, 0, float(scale), float(x), float(y));
    figure = false;
    if (FAILED(factory->CreatePathGeometry(&path))) { path = nullptr; return; }
    if (FAILED(path->Open(&sink))) { sink = nullptr; }
}

void pw_path_move(double x, double y) {
    if (!sink) return;
    if (figure) sink->EndFigure(D2D1_FIGURE_END_OPEN);
    sink->BeginFigure(at(x, y), D2D1_FIGURE_BEGIN_HOLLOW);
    figure = true;
}
void pw_path_line(double x, double y) { if (sink && figure) sink->AddLine(at(x, y)); }
void pw_path_curve(double ax, double ay, double bx, double by, double x, double y) { if (sink && figure) sink->AddBezier(D2D1::BezierSegment(at(ax, ay), at(bx, by), at(x, y))); }
void pw_path_arc(double rx, double ry, int large, int sweep, double x, double y) {
    if (sink && figure) sink->AddArc(D2D1::ArcSegment(at(x, y), D2D1::SizeF(float(rx), float(ry)), 0, sweep ? D2D1_SWEEP_DIRECTION_CLOCKWISE : D2D1_SWEEP_DIRECTION_COUNTER_CLOCKWISE, large ? D2D1_ARC_SIZE_LARGE : D2D1_ARC_SIZE_SMALL));
}
void pw_path_close(void) { if (sink && figure) { sink->EndFigure(D2D1_FIGURE_END_CLOSED); figure = false; } }

void pw_path_end(double line, uint32_t c) {
    if (sink) {
        if (figure) sink->EndFigure(D2D1_FIGURE_END_OPEN);
        bool fine = SUCCEEDED(sink->Close());
        sink->Release(); sink = nullptr;
        if (fine) {
            brush->SetColor(colour(c));
            target->SetTransform(path_place);
            target->DrawGeometry(path, brush, float(line), round_ends);
            target->SetTransform(D2D1::Matrix3x2F::Identity());
        }
    }
    if (path) { path->Release(); path = nullptr; }
}

int pw_image(const uint32_t *pixels, int side) {
    if (!draw_start()) return 0;
    ID2D1Bitmap *b = nullptr;
    auto p = D2D1::BitmapProperties(D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED));
    if (FAILED(target->CreateBitmap(D2D1::SizeU(side, side), pixels, side * 4, p, &b))) return 0;
    images.push_back(b);
    return int(images.size());
}

void pw_draw_image(int image, double x, double y, double side) {
    if (image < 1 || image > int(images.size())) return;
    target->DrawBitmap(images[image - 1], box(x, y, side, side), 1, D2D1_BITMAP_INTERPOLATION_MODE_LINEAR);
}

}
