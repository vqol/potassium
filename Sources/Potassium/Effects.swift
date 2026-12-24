import MetalKit
import SwiftUI

/// Optional moving backgrounds that follow the cursor. Nothing is loaded while they're off,
/// and nothing is drawn while their window is shut.
struct Effect: NSViewRepresentable {
    static let names = ["off", "waves", "ascii", "dots", "glow"]
    let kind: Int
    let strength: Double

    func makeNSView(context: Context) -> EffectView { EffectView() }
    func updateNSView(_ v: EffectView, context: Context) {
        v.kind = Int32(kind)
        v.strength = Float(strength)
        v.accent = Theme.accents[min(Store.shared.prefs.accent, Theme.accents.count - 1)]
        v.wake()
    }
}

final class EffectView: MTKView, MTKViewDelegate {
    private struct Uniforms { var size: SIMD2<Float>, mouse: SIMD2<Float>, time: Float, strength: Float, scale: Float, kind: Int32, accent: SIMD4<Float> }
    private static let device = MTLCreateSystemDefaultDevice()
    private static let pipeline: MTLRenderPipelineState? = {
        guard let device, let library = try? device.makeLibrary(source: source, options: nil) else { return nil }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "corners")
        d.fragmentFunction = library.makeFunction(name: "paint")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        return try? device.makeRenderPipelineState(descriptor: d)
    }()
    private static let queue = device?.makeCommandQueue()

    var kind: Int32 = 1
    var strength: Float = 0.5
    var accent: UInt32 = 0xFFFFFF
    private var mouse = SIMD2<Float>(-9999, -9999)
    private var time: Float = 0
    private var last = CACurrentMediaTime()

    init() {
        super.init(frame: .zero, device: Self.device)
        delegate = self
        preferredFramesPerSecond = 30
        layer?.isOpaque = false
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.wake() } }
    }
    required init(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); wake() }

    /// Draws only while you can see it. With reduce motion on it holds still.
    func wake() {
        let seen = window?.occlusionState.contains(.visible) ?? false
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        enableSetNeedsDisplay = still
        isPaused = !seen || still
        if still { needsDisplay = true }
        last = CACurrentMediaTime()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pipeline = Self.pipeline, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = Self.queue?.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass), let window else { return }
        let now = CACurrentMediaTime()
        time += Float(min(now - last, 0.1))
        last = now
        let p = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let scale = Float(drawableSize.width / max(bounds.width, 1))
        let want = bounds.insetBy(dx: -60, dy: -60).contains(p) ? SIMD2(Float(p.x), Float(bounds.height - p.y)) : SIMD2<Float>(-9999, -9999)
        // glide after the cursor
        mouse = mouse.x < -999 || want.x < -999 ? want : mouse + (want - mouse) * 0.25
        var u = Uniforms(size: SIMD2(Float(bounds.width), Float(bounds.height)), mouse: mouse, time: time, strength: strength, scale: scale, kind: kind,
                         accent: SIMD4(Float(accent >> 16 & 255) / 255, Float(accent >> 8 & 255) / 255, Float(accent & 255) / 255, 1))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float2 size; float2 mouse; float time; float strength; float scale; int kind; float4 accent; };

    vertex float4 corners(uint i [[vertex_id]]) { float2 p = float2((i << 1) & 2, i & 2); return float4(p * 2 - 1, 0, 1); }

    float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
    float noise(float2 p) {
        float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
    }
    // how much the cursor is felt here
    float near(float2 p, float2 m, float r) { float d = distance(p, m); return exp(-d * d / (r * r)); }

    fragment float4 paint(float4 at [[position]], constant U &u [[buffer(0)]]) {
        float2 p = at.xy / u.scale;
        float t = u.time, a = 0;
        if (u.kind == 1) {                       // waves that bend away from the cursor
            float pull = near(p, u.mouse, 110);
            for (int i = 0; i < 9; i++) {
                float fi = i;
                float y = u.size.y * (0.12 + fi * 0.1) + sin(p.x * 0.012 + t * 0.7 + fi * 0.8) * (14 + fi * 2) + sin(p.x * 0.031 - t * 0.4 + fi) * 6;
                y += (y - u.mouse.y) * near(float2(p.x, y), u.mouse, 90) * 0.9;
                a += smoothstep(1.6, 0.0, abs(p.y - y)) * (0.3 + 0.7 * pull);
            }
        } else if (u.kind == 2) {                // ascii that lights up under the cursor
            float2 cell = float2(10, 14), id = floor(p / cell), in = fract(p / cell);
            float2 c = (id + 0.5) * cell;
            float lit = near(c, u.mouse, 90);
            float v = noise(id * 0.11 + float2(t * 0.18, -t * 0.11)) * 0.75 + lit;
            int glyphs[8] = { 0, 4096, 131200, 14336, 145536, 332772, 11512810, 15255086 };
            int g = glyphs[clamp(int(v * 7.0), 0, 7)];
            int2 q = int2(floor((in - float2(0.1, 0.14)) / float2(0.16, 0.144)));
            if (q.x >= 0 && q.x < 5 && q.y >= 0 && q.y < 5 && ((g >> (q.x + 5 * q.y)) & 1)) a = 0.16 + lit * 0.84;
        } else if (u.kind == 3) {                // a grid of dots that swells and ripples
            float step = 16;
            float2 c = (floor(p / step) + 0.5) * step;
            float d = distance(c, u.mouse);
            float lit = near(c, u.mouse, 100);
            float ripple = sin(d * 0.07 - t * 4) * exp(-d / 160) * (u.mouse.x > -999 ? 1.0 : 0.0);
            float r = 1.0 + lit * 2.6 + ripple * 1.2 + sin(t + c.x * 0.02 + c.y * 0.03) * 0.3;
            a = smoothstep(r, r - 1.0, distance(p, c)) * (0.3 + lit * 0.7);
        } else {                                 // soft light that drifts, and gathers at the cursor
            float2 q = p / 190;
            float f = noise(q + float2(t * 0.12, t * 0.07)) * noise(q * 1.7 - float2(t * 0.09, 0));
            a = f * 0.9 + near(p, u.mouse, 150) * 0.7;
        }
        a = clamp(a * u.strength, 0.0, 0.8);
        return float4(u.accent.rgb * a, a);      // premultiplied
    }
    """
}
