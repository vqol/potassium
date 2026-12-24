import MetalKit
import PotassiumCore
import SwiftUI

/// The weather outside, behind the weather panel: a real 3D sky up top, and rain on the glass all the way down.
struct SkyScene: NSViewRepresentable {
    let look: SkyLook
    func makeNSView(context: Context) -> SkyView { SkyView(look) }
    func updateNSView(_ v: SkyView, context: Context) { v.look = look; v.wake() }
}

/// Fades in, and is a plain picture in a hidden test copy, as pictures of windows leave Metal out.
struct SkyBehind: View {
    let look: SkyLook, m: Metrics
    @State private var shown = false
    var body: some View {
        ZStack {
            SkyScene(look: look)
            #if DEBUG
            if Home.offScreen > 0, Sky.shared.beat >= 0, let i = SkyView.still(look, CGSize(width: m.width, height: m.height)) { Image(decorative: i, scale: 2) }
            #endif
        }
        .opacity(shown ? 1 : 0).onAppear { withAnimation(Motion.off ? nil : .easeOut(duration: 0.6)) { shown = true } }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

final class SkyView: MTKView, MTKViewDelegate {
    private struct Uniforms { var size: SIMD2<Float>, lean: SIMD2<Float>, time: Float, scale: Float, cover: Float, rain: Float, snow: Float, fog: Float, storm: Float, day: Float }

    /// The clouds are soft, so they're drawn small and stretched. Only the rain is drawn sharp.
    private final class Engine {
        let device: MTLDevice, queue: MTLCommandQueue, sky: MTLRenderPipelineState, glass: MTLRenderPipelineState, noise: MTLTexture

        init?() {
            guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let lib = try? device.makeLibrary(source: SkyView.source, options: nil) else { return nil }
            func make(_ f: String, _ p: MTLPixelFormat) -> MTLRenderPipelineState? {
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = lib.makeFunction(name: "corners")
                d.fragmentFunction = lib.makeFunction(name: f)
                d.colorAttachments[0].pixelFormat = p
                return try? device.makeRenderPipelineState(descriptor: d)
            }
            let n = 48, t = MTLTextureDescriptor()
            t.textureType = .type3D
            t.pixelFormat = .r8Unorm
            t.width = n; t.height = n; t.depth = n
            guard let sky = make("sky", .rgba16Float), let glass = make("glass", .bgra8Unorm), let noise = device.makeTexture(descriptor: t) else { return nil }
            var seed: UInt64 = 0x9E3779B97F4A7C15
            let bytes = (0..<n * n * n).map { _ -> UInt8 in seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return UInt8(truncatingIfNeeded: seed >> 24) }
            noise.replace(region: MTLRegionMake3D(0, 0, 0, n, n, n), mipmapLevel: 0, slice: 0, withBytes: bytes, bytesPerRow: n, bytesPerImage: n * n)
            (self.device, self.queue, self.sky, self.glass, self.noise) = (device, queue, sky, glass, noise)
        }

        func canvas(_ size: CGSize) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: max(1, Int(size.width / 1.4)), height: max(1, Int(size.height * 0.62 / 1.4)), mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            return device.makeTexture(descriptor: d)
        }

        func draw(_ b: MTLCommandBuffer, _ u: Uniforms, _ canvas: MTLTexture, _ out: MTLRenderPassDescriptor) {
            var u = u
            let p = MTLRenderPassDescriptor()
            p.colorAttachments[0].texture = canvas
            p.colorAttachments[0].loadAction = .dontCare
            p.colorAttachments[0].storeAction = .store
            for (pass, line, tex) in [(p, sky, noise), (out, glass, canvas)] {
                guard let e = b.makeRenderCommandEncoder(descriptor: pass) else { return }
                e.setRenderPipelineState(line)
                e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
                e.setFragmentTexture(tex, index: 0)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                e.endEncoding()
            }
        }
    }
    private static let engine = Engine()

    var look: SkyLook
    private var canvas: MTLTexture?
    private var lean = SIMD2<Float>(0, 0)
    private var time: Float = 20
    private var last = CACurrentMediaTime()

    init(_ look: SkyLook) {
        self.look = look
        super.init(frame: .zero, device: Self.engine?.device)
        delegate = self
        preferredFramesPerSecond = 30
        layer?.isOpaque = false
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        NotificationCenter.default.addObserver(self, selector: #selector(seen), name: NSWindow.didChangeOcclusionStateNotification, object: nil)
    }
    required init(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); wake() }
    @objc private func seen() { wake() }

    /// Draws only while you can see it. With reduce motion on it holds still.
    func wake() {
        let seen = window?.occlusionState.contains(.visible) ?? false, still = Motion.off
        enableSetNeedsDisplay = still
        isPaused = !seen || still
        if !seen { canvas = nil; releaseDrawables() }
        if still { needsDisplay = true }
        last = CACurrentMediaTime()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { canvas = nil }

    private static func uniforms(_ l: SkyLook, _ size: CGSize, _ lean: SIMD2<Float>, _ time: Float, _ scale: Float) -> Uniforms {
        Uniforms(size: SIMD2(Float(size.width), Float(size.height)), lean: lean, time: time, scale: scale, cover: Float(l.cover), rain: Float(l.rain), snow: Float(l.snow), fog: Float(l.fog), storm: l.storm && !Motion.off ? 1 : 0, day: l.day ? 1 : 0)
    }

    func draw(in view: MTKView) {
        guard let g = Self.engine, let window, bounds.width > 1 else { return }
        if canvas == nil { canvas = g.canvas(bounds.size) }
        guard let canvas, let pass = currentRenderPassDescriptor, let drawable = currentDrawable, let b = g.queue.makeCommandBuffer() else { return }
        let now = CACurrentMediaTime()
        time += Float(min(now - last, 0.1))
        last = now
        // looking around a little as the cursor moves is what makes it feel deep
        let p = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let want = bounds.contains(p) ? SIMD2(Float(p.x / bounds.width) - 0.5, Float(p.y / bounds.height) - 0.5) : SIMD2<Float>(0, 0)
        lean += (want - lean) * 0.06
        g.draw(b, Self.uniforms(look, bounds.size, lean, time, Float(drawableSize.width / bounds.width)), canvas, pass)
        b.present(drawable)
        b.commit()
    }

    #if DEBUG
    static var stillAt: Float = 23.4
    static var cost = 0.0
    static func still(_ look: SkyLook, _ size: CGSize) -> CGImage? {
        let w = Int(size.width * 2), h = Int(size.height * 2), d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let g = engine, let out = g.device.makeTexture(descriptor: d), let c = g.canvas(size), let b = g.queue.makeCommandBuffer() else { return nil }
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = out
        p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].storeAction = .store
        g.draw(b, uniforms(look, size, SIMD2(0, 0), stillAt, 2), c, p)
        b.commit()
        b.waitUntilCompleted()
        cost = (b.gpuEndTime - b.gpuStartTime) * 1000
        var px = [UInt8](repeating: 0, count: w * h * 4)
        out.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
    }
    #endif

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float2 size; float2 lean; float time; float scale; float cover; float rain; float snow; float fog; float storm; float day; };
    constant float SMALL = 1.4;      // points for each dot of the sky picture
    constant float TOP = 0.62;      // how far down the sky picture reaches

    vertex float4 corners(uint i [[vertex_id]]) { float2 p = float2((i << 1) & 2, i & 2); return float4(p * 2 - 1, 0, 1); }

    float3 hash(float3 p) { p = fract(p * float3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.xxy + p.yxx) * p.zyx); }

    // MARK: the sky

    // we're up among them: a sea of cloud below, towers rising past eye level, open sky above
    float cloud(float3 p, constant U &u, texture3d<float> n, bool fine, float soft) {
        constexpr sampler s(filter::linear, address::repeat);
        float gate = mix(0.60, 0.475, u.cover) + (p.y + 1.2) * mix(0.070, 0.046, u.cover);
        if (gate > 0.86) return 0.0;
        float3 q = p * float3(0.0072, 0.0092, 0.0072) + float3(0.13, 0.31, u.time * 0.0016);
        float d = n.sample(s, q).r * 0.50 + n.sample(s, q * 2.13 + 0.37).r * 0.26 + n.sample(s, q * 4.4 + 0.11).r * 0.13;
        if (fine) d += n.sample(s, q * 9.1 - float3(0, u.time * 0.0012, 0)).r * 0.075 + n.sample(s, q * 19.0).r * 0.035;
        else d += 0.055;
        return saturate((d - gate) * soft);
    }

    fragment float4 sky(float4 at [[position]], constant U &u [[buffer(0)]], texture3d<float> n [[texture(0)]]) {
        float2 size = float2(u.size.x, u.size.y * TOP), uv = at.xy * SMALL / size;
        float aspect = size.x / size.y;
        float3 rd = normalize(float3((uv.x - 0.5) * aspect * 0.95 + u.lean.x * 0.16, 0.50 - uv.y * 0.95 + u.lean.y * 0.10, 1.0));
        float3 sun = normalize(float3(0.62, 0.26, 1.0));
        float grey = smoothstep(0.55, 1.0, u.cover), wet = max(u.rain, u.storm);

        float3 high = mix(float3(0.012, 0.022, 0.065), mix(float3(0.07, 0.20, 0.47), float3(0.17, 0.21, 0.28), grey), u.day);
        float3 low  = mix(float3(0.05, 0.08, 0.17), mix(float3(0.34, 0.53, 0.74), float3(0.34, 0.39, 0.46), grey), u.day);
        float3 c = mix(low, high, smoothstep(-0.05, 0.42, rd.y));
        float see = 1.0 - smoothstep(0.55, 0.85, u.cover), to = max(dot(rd, sun), 0.0);
        float2 seat = rd.xy / rd.z - sun.xy / sun.z;                    // measured on the glass, so it stays round
        if (u.day > 0.5) {
            c += float3(1.0, 0.80, 0.50) * (pow(to, 12.0) * 0.22 + pow(to, 90.0) * 0.45) * see;
            c += float3(1.0, 0.94, 0.80) * smoothstep(0.056, 0.040, length(seat)) * see;
        } else {
            float2 g = uv * float2(aspect, 1.0) * 34.0, id = floor(g);  // stars
            float3 r = hash(float3(id, 3.0));
            float star = smoothstep(0.11, 0.0, distance(fract(g), 0.25 + r.xy * 0.5)) * step(0.80, r.z);
            c += star * (0.45 + 0.4 * sin(u.time * (0.6 + r.x * 1.6) + r.y * 40.0)) * see * smoothstep(0.0, 0.3, rd.y);
            float disc = smoothstep(0.052, 0.047, length(seat)), bite = smoothstep(0.052, 0.042, length(seat - float2(0.026, 0.018)));
            c += float3(0.88, 0.92, 1.0) * (disc * (1.0 - bite) + pow(to, 60.0) * 0.12) * see;
        }

        // walk through the cloud layer, letting light through as it thins
        if (u.cover > 0.02) {
            const int N = 60;
            float nudge = fract(52.98 * fract(dot(at.xy, float2(0.0671, 0.00584))));
            float through = 1.0;
            float3 sum = 0;
            float3 bright = mix(float3(0.20, 0.25, 0.38), mix(float3(1.04, 1.00, 0.94), float3(0.66, 0.70, 0.76), grey), u.day) * (1.0 - 0.30 * wet);
            float3 dark = mix(float3(0.020, 0.028, 0.055), mix(float3(0.22, 0.31, 0.46), float3(0.105, 0.13, 0.17), grey), u.day) * (1.0 - 0.35 * wet);
            float beat = floor(u.time / 5.0), flash = 0.0;              // a soft flicker inside the cloud, not a strobe
            if (u.storm > 0.5) { float3 r = hash(float3(beat, 7.0, 1.0)); float f = u.time - beat * 5.0 - r.x * 3.0; flash = f > 0.0 ? exp(-f * 3.2) * smoothstep(0.0, 0.08, f) * step(0.35, r.y) : 0.0; }
            float side = (hash(float3(beat, 2.0, 5.0)).x - 0.5) * 16.0;
            for (int i = 0; i < N && through > 0.03; i++) {
                // short steps close by, long ones far away
                float t = 2.0 * pow(32.0, (float(i) + nudge) / float(N)), dt = t * 0.0595;
                float3 p = rd * t;
                float d = cloud(p, u, n, true, 20.0 / (1.0 + t * 0.045)) * smoothstep(2.0, 5.5, t);
                if (d < 0.01) continue;
                float shade = cloud(p + sun * 0.8 + float3(0, 0.5, 0), u, n, false, 14.0) + cloud(p + sun * 2.0 + float3(0, 1.4, 0), u, n, false, 14.0);
                float light = (0.12 + 0.95 * exp(-shade * 1.35)) * (0.85 + 0.5 * pow(to, 6.0)) * mix(0.55, 1.0, smoothstep(-3.5, 0.8, p.y));
                float3 col = mix(dark, bright, saturate(light)) + float3(0.55, 0.62, 0.85) * flash * exp(-abs(p.x - side) * 0.16);
                col = mix(low, col, exp(-t * 0.022));                   // distance haze
                float hold = 1.0 - exp(-d * dt * 0.95);
                sum += col * hold * through;
                through *= 1.0 - hold;
            }
            c = c * through + sum;
        }
        if (u.fog > 0.0) {
            constexpr sampler s(filter::linear, address::repeat);
            float roll = n.sample(s, float3(uv.x * 0.10 + u.time * 0.0016, uv.y * 0.07, u.time * 0.0010)).r * 0.6 + n.sample(s, float3(uv.x * 0.19 - u.time * 0.0010, uv.y * 0.13, 0.5)).r * 0.4;
            c = mix(c, mix(float3(0.10, 0.12, 0.17), float3(0.46, 0.50, 0.55), u.day), u.fog * saturate(roll * 0.95 + uv.y * 0.70));
        }
        return float4(c, 1.0);
    }

    // MARK: the window

    // a drop is a little lens: xy is which way its surface leans, z how much of it is here
    float3 bead(float2 d, float r) {
        float l = length(d) / max(r, 0.01);
        return float3(d / max(r, 0.01), 1.0) * smoothstep(1.0, 0.72, l);
    }

    // drops that land, sit for a while, and dry up. w is the splash as they land
    float4 landed(float2 p, float t, float cell, float amount) {
        float2 g = p / cell, id = floor(g);
        float3 r = hash(float3(id, cell));
        float period = 3.5 + r.z * 6.0, clock = t / period + r.x, turn = floor(clock), age = fract(clock) * period;
        float3 q = hash(float3(id + turn * 13.7, cell + 5.0));
        if (q.z > amount) return 0;
        float2 d = (fract(g) - (0.28 + q.xy * 0.44)) * cell;
        d.x *= 1.0 + 0.16 * sin(q.x * 40.0 + d.y * 0.5);
        float squash = 1.0 + 0.55 * exp(-age * 16.0);                   // spreads as it hits, then pulls itself together
        float size = cell * (0.07 + 0.19 * q.y * q.y * q.y) * squash * smoothstep(0.0, 0.05, age) * smoothstep(period, period * 0.6, age);
        float ring = age * cell * 1.5;
        float splash = smoothstep(1.6, 0.0, abs(length(d) - ring)) * smoothstep(0.30, 0.0, age) * step(0.35, q.y);
        return float4(bead(d, size), splash);
    }

    // drops heavy enough to run: they stick, slip, and leave beads behind them
    float4 running(float2 p, float t, float lane, float height, float amount) {
        float id = floor(p.x / lane);
        float3 r = hash(float3(id, lane, 3.0));
        float period = 5.0 + r.y * 7.0, clock = t / period + r.x, turn = floor(clock), f = fract(clock);
        float3 q = hash(float3(id, turn, lane));
        if (q.z > amount) return 0;
        float slips = 3.0 + floor(q.x * 4.0);
        float go = f - 0.92 * sin(6.2832 * slips * f) / (6.2832 * slips);
        float y = go * (height + 260.0) - 30.0, mid = (id + 0.36 + q.y * 0.28) * lane;
        #define PATH(Y) (mid + (sin((Y) * 0.031 + q.x * 30.0) + 0.5 * sin((Y) * 0.083 + q.y * 20.0)) * lane * 0.085)
        float size = lane * (0.075 + 0.045 * q.x);
        float2 d = float2(p.x - PATH(y), p.y - y);
        d.y *= d.y < 0.0 ? 0.62 : 1.0;                                  // a tail above, round below
        float3 b = bead(d, size);
        float up = y - p.y, trail = 0.0;
        if (up > 0.0) {
            float gap = 8.0, row = floor(p.y / gap);
            float3 k = hash(float3(row, id + turn, 9.0));
            float by = (row + 0.5) * gap, fade = saturate(1.0 - (y - by) / 210.0);
            float3 left = bead(float2(p.x - PATH(by) - (k.x - 0.5) * size * 0.9, p.y - by - (k.y - 0.5) * 3.0), size * 0.46 * k.z * fade);
            if (left.z > b.z) b = left;
            trail = smoothstep(size * 0.85, size * 0.35, abs(p.x - PATH(p.y))) * saturate(1.0 - up / 150.0);
        }
        return float4(b, trail);
        #undef PATH
    }

    fragment float4 glass(float4 at [[position]], constant U &u [[buffer(0)]], texture2d<float> pic [[texture(0)]]) {
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        float2 p = at.xy / u.scale, uv = p / u.size, suv = float2(uv.x, uv.y / TOP);
        float t = u.time;

        float3 c = pic.sample(s, suv).rgb;
        {                                                               // wet glass is a little out of focus
            float2 e = (u.rain > 0.0 ? 4.5 : 1.5) / float2(u.size.x, u.size.y * TOP);
            c = (c * 2.0 + pic.sample(s, suv + e * float2(1, 0.4)).rgb + pic.sample(s, suv - e * float2(1, 0.4)).rgb + pic.sample(s, suv + e * float2(-0.4, 1)).rgb + pic.sample(s, suv - e * float2(-0.4, 1)).rgb) / 6.0;
        }
        float a = smoothstep(0.61, 0.36, uv.y);                         // the sky melts away by the middle
        a *= 0.94;
        c *= 0.86;
        float4 o = float4(c * a, a);

        if (u.rain > 0.0) {
            // rain falling outside, near and far
            for (int i = 0; i < 3; i++) {
                float z = float(i), w = 7.0 + z * 6.0, tall = 90.0 + z * 60.0;
                float2 q = float2(p.x + p.y * 0.07, p.y);
                float lane = floor(q.x / w);
                float3 r = hash(float3(lane, z, 11.0));
                float fall = q.y / tall - t * (3.4 + z * 0.9 + r.x) + r.y * 9.0;
                float3 k = hash(float3(lane, floor(fall), z + 20.0));
                float line = smoothstep(0.55 + z * 0.25, 0.0, abs(fract(q.x / w) - 0.5) * w) * smoothstep(0.0, 0.28, fract(fall)) * smoothstep(0.42, 0.30, fract(fall));
                float on = line * step(k.x, 0.25 + 0.5 * u.rain) * (0.10 + 0.05 * z) * (1.0 - 0.45 * uv.y) * mix(0.55, 1.0, u.day);
                o += float4(float3(0.80, 0.88, 1.0) * on, on) * (1.0 - o.a * 0.2);
            }
            // rain on the window
            float4 b = landed(p, t, 26.0, 0.30 + 0.55 * u.rain), m = landed(p + 137.0, t * 1.1, 15.0, 0.20 + 0.45 * u.rain);
            float splash = max(b.w, m.w);
            if (m.z > b.z) b = m;
            float4 l = running(p, t, 74.0, u.size.y, 0.30 + 0.65 * u.rain), k = running(p + float2(31.0, 0), t * 0.83 + 40.0, 47.0, u.size.y, 0.15 + 0.50 * u.rain);
            if (l.z > b.z) b = l;
            if (k.z > b.z) b = k;
            float wipe = max(l.w, k.w);
            float3 clear = pic.sample(s, suv).rgb;
            o.rgb = mix(o.rgb, clear * 0.92 * a, wipe * 0.75 * a);
            o += float4(0.75, 0.84, 1.0, 1.0) * wipe * 0.030;
            if (b.z > 0.0) {
                // each one shows the sky upside down
                float2 look = float2(uv.x + b.x * 0.09, 0.40 - b.y * 0.34);
                float3 in = pic.sample(s, saturate(look)).rgb;
                in = in * mix(0.45, 1.55, smoothstep(-0.8, 0.9, b.y)) + float3(0.10, 0.12, 0.15) * smoothstep(-0.2, 1.0, b.y) * mix(0.4, 1.0, u.day);
                float edge = dot(b.xy, b.xy);
                in *= 1.0 - 0.45 * smoothstep(0.45, 1.0, edge);
                in += float3(0.95, 0.98, 1.0) * smoothstep(0.34, 0.0, distance(b.xy, float2(-0.36, -0.42))) * 0.75 * mix(0.6, 1.0, u.day);
                float hold = b.z * mix(0.92, 0.72, smoothstep(0.3, 0.7, uv.y));
                o = o * (1.0 - hold) + float4(in, 1.0) * hold;
            }
            o += float4(0.85, 0.92, 1.0, 1.0) * splash * 0.22;
        }

        if (u.snow > 0.0) {
            for (int i = 0; i < 5; i++) {
                float z = float(i), cell = 26.0 + z * 17.0;
                float2 q = p + float2(sin(t * 0.5 + p.y * 0.012 + z * 2.0) * (6.0 + z * 3.0) + t * (3.0 + z), -t * (16.0 + z * 11.0));
                float2 id = floor(q / cell);
                float3 r = hash(float3(id, z + 31.0));
                float d = length((fract(q / cell) - (0.25 + r.xy * 0.5)) * cell), size = 0.9 + z * 0.75;
                float on = smoothstep(size, size * (z > 3.0 ? 0.1 : 0.4), d) * step(r.z, 0.35 + 0.5 * u.snow) * (0.75 - z * 0.09) * (1.0 - 0.45 * uv.y);
                o = o * (1.0 - on) + float4(0.92, 0.95, 1.0, 1.0) * on;
            }
        }
        return min(o, 1.0);
    }
    """
}
