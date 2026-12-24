// Draws every wallpaper in wallpaper/. swift scripts/wallpapers.swift <folder> [width height] [name ...]
import AppKit
import Metal

let code = """
#include <metal_stdlib>
using namespace metal;
struct P { float2 size, jitter; float seed; int kind; float angle, folds, warp, split, grain, glow; float4 back, a, b, c; };

float h1(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n2(float2 p) { float2 i = floor(p), f = fract(p); f = f*f*f*(f*(f*6-15)+10);
  return mix(mix(h1(i), h1(i+float2(1,0)), f.x), mix(h1(i+float2(0,1)), h1(i+float2(1,1)), f.x), f.y); }
float soft(float2 p) { return n2(p) * 0.65 + n2(p * 2.03 + 7.1) * 0.25 + n2(p * 4.1 + 3.3) * 0.10; }
float2 turn(float2 p, float a) { float c = cos(a), s = sin(a); return float2(c*p.x - s*p.y, s*p.x + c*p.y); }
float bell(float x, float w) { return exp(-x*x/(w*w)); }

// what one colour of light sees at a place in a fold. f is across it (0 is the crease), v along it
float sheen(float f, float v, float id, constant P &u, float shift) {
  f += shift;
  float s = u.seed + id * 17.13, light = 0;
  for (int k = 0; k < 3; k++) {
    float ks = s + k * 5.7;
    float at = 0.16 + 0.30 * k + 0.16 * (soft(float2(v * 0.55 + ks, ks)) - 0.5);
    float on = smoothstep(0.48, 0.80, soft(float2(v * 0.62 + ks * 2.3, ks + 9.0)));
    float wide = 0.055 + 0.15 * soft(float2(v * 0.5 + ks * 3.1, ks + 21.0)) + 0.02 * k;
    float d = f - at;
    // sharper on the side nearer the crease
    light += on * bell(d, d < 0 ? wide * 0.62 : wide * 1.25) * (k == 0 ? 1.25 : k == 1 ? 0.62 : 0.34);
  }
  return light;
}
float crease(float f, float v, float id, constant P &u, float shift) {
  float on = 0.10 + 0.90 * smoothstep(0.35, 0.72, soft(float2(v * 0.8 + id * 11.7 + u.seed, id + 2.0)));
  return on * (bell(f - 0.020 - shift * 0.40, 0.0065) + 0.42 * bell(f - 0.044 - shift * 0.62, 0.012));
}
float3 spectrum(float t) { return clamp(float3(bell(t - 0.12, 0.30) , bell(t - 0.50, 0.27), bell(t - 0.88, 0.30)), 0, 1); }

float3 folds(float across, float v, constant P &u, float3 tintA, float3 tintB) {
  float id = floor(across), f = across - id;
  if (u.kind == 1) id -= u.folds * floor(id / u.folds);        // the last petal meets the first
  float3 sum = 0, line = 0, whole = 0;
  const int N = 9;
  for (int i = 0; i < N; i++) {
    float t = (i + 0.5) / N, sh = (t - 0.5) * u.split * 0.78; float3 w = spectrum(t);
    sum += w * sheen(f, v, id, u, sh); line += w * crease(f, v, id, u, sh); whole += w;
  }
  sum /= whole; line /= whole;
  float pick = smoothstep(0.25, 0.75, soft(float2(v * 0.45 + id * 3.7, u.seed + 40.0)));
  float3 tint = mix(tintA, tintB, pick);
  float shade = 0.35 + 0.65 * smoothstep(0.0, 0.20, f) * (1.0 - 0.6 * smoothstep(0.55, 1.0, f));
  float body = 0.5 + 0.5 * soft(float2(id * 3.1 + f * 0.7, v * 0.5 + 3.0));
  float3 c = u.back.rgb * shade * (0.55 + 0.9 * body);
  c += tint * sum * u.glow + mix(tint, float3(1), 0.35) * pow(sum, float3(3.0)) * 0.55 * u.glow;
  c += mix(tint, float3(1), 0.5) * line * 0.85;
  return c;
}

kernel void draw(texture2d<float, access::read_write> out [[texture(0)]], constant P &u [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
  float2 px = (float2(g) + u.jitter) / u.size, p = (px * 2 - 1) * float2(u.size.x / u.size.y, 1);
  float3 c = u.back.rgb;
  float2 w = float2(soft(p * 0.55 + u.seed), soft(p * 0.55 + u.seed + 31.7)) - 0.5;
  if (u.kind < 2) w = float2(n2(p * 0.46 + u.seed), n2(p * 0.46 + u.seed + 31.7)) - 0.5;      // long and calm
  if (u.kind == 0) {                       // ribbons: long folds, flowing one way
    float2 q = turn(p, u.angle) + w * u.warp;
    float across = q.y * u.folds + 0.5 * sin(q.x * 0.9 + u.seed) + 20.0;
    c = folds(across, q.x + 5.0, u, u.a.rgb, u.b.rgb);
  } else if (u.kind == 1) {                // bloom: folds round a point, like petals
    float2 q = p - float2(0.55, 0.72) + w * u.warp * 0.6;
    float r = length(q), a = atan2(q.y, q.x) / 6.28318;
    float across = a * u.folds + 0.9 * r + 40.0;
    c = folds(across + 0.25 * sin(r * 2.6 + u.seed), r * 1.7 + 3.0, u, u.a.rgb, u.b.rgb) * smoothstep(0.0, 0.55, r);
  } else if (u.kind == 2) {                // fluted: a glow behind ridged glass
    float2 q = turn(p, u.angle); float x = q.x * u.folds, id = floor(x), f = x - id;
    float bend = (f - 0.5); float3 sum = 0, whole = 0;
    for (int i = 0; i < 9; i++) { float t = (i + 0.5) / 9; float3 k = spectrum(t);
      float2 s = float2((id + 0.5) / u.folds - bend * (0.62 + (t - 0.5) * u.split), q.y);
      s += (float2(soft(s * 0.6 + u.seed), soft(s * 0.6 + u.seed + 9.0)) - 0.5) * u.warp;
      float g1 = bell(length((s - float2(-0.55, 0.42)) * float2(0.9, 1.0)), 0.72), g2 = bell(length((s - float2(0.72, -0.30)) * float2(0.9, 1.1)), 0.66), g3 = bell(length(s - float2(0.10, 0.95)), 0.55);
      sum += k * (u.a.rgb * g1 + u.b.rgb * g2 + u.c.rgb * g3); whole += k; }
    c = u.back.rgb + sum / whole * u.glow * (0.55 + 0.45 * sin(f * 3.14159));
    c += mix(u.a.rgb, float3(1), 0.6) * (bell(f - 0.03, 0.018) * 0.16 + bell(f - 0.94, 0.03) * 0.05) * dot(sum / whole, float3(0.6));
    c *= 1.0 - 0.45 * smoothstep(0.86, 1.0, f);
  } else if (u.kind == 3) {                // halo: a ring of light, split into colours
    float2 q = p - float2(0.0, 0.10) + w * u.warp * 0.12; float a = atan2(q.y, q.x), r = length(q);
    float3 sum = 0, whole = 0;
    float lit = 0.16 + 0.84 * pow(0.5 + 0.5 * cos(a + 2.2 + u.seed), 1.6);
    for (int i = 0; i < 15; i++) { float t = (i + 0.5) / 15; float3 k = spectrum(t);
      float rr = 0.62 + (t - 0.5) * u.split * (0.35 + 0.65 * lit), d = r - rr;
      float v = bell(d, 0.0055) * 1.9 + (d > 0 ? exp(-d * 7.5) * 0.52 : exp(d * 30.0) * 0.52) + (d > 0 ? exp(-d * 1.9) * 0.16 : 0);
      sum += k * v; whole += k; }
    float3 tint = mix(u.a.rgb, u.b.rgb, 0.5 + 0.5 * sin(a * 1.0 + 0.6));
    c = u.back.rgb * (r < 0.62 ? 0.25 : 1.0) + sum / whole * lit * mix(tint, float3(1), 0.25) * u.glow;
    c += tint * 0.05 * soft(p * 1.3 + u.seed) * smoothstep(0.62, 1.4, r);
  }
  // the middle of the top stays calm, so the menu bar and notch are easy to read
  c *= 1.0 - 0.22 * smoothstep(0.75, 1.0, -p.y) * (u.back.r + u.back.g + u.back.b < 1.2 ? 1.0 : 0.0);
  c = max(c, 0);
  c = u.back.a > 0.5 ? c : c / (1.0 + max(c - 0.72, 0.0) * 0.55);
  out.write(out.read(g) + float4(c, 1), g);
}
kernel void finish(texture2d<float, access::read> sum [[texture(0)]], texture2d<float, access::write> out [[texture(1)]], constant P &u [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
  float4 s = sum.read(g); float3 c = clamp(s.rgb / s.a, 0, 1);
  float r = fract(sin(dot(float2(g % 4093), float2(12.9898, 78.233))) * 43758.5453) + fract(sin(dot(float2(g % 4079), float2(39.346, 11.135))) * 24634.6345) - 1.0;
  float l = dot(c, float3(0.3, 0.6, 0.1));
  out.write(float4(clamp(c + r * u.grain * (0.35 + sqrt(l) * (1.2 - l)), 0, 1), 1), g);
}
"""

struct P { var size = SIMD2<Float>(), jitter = SIMD2<Float>(); var seed: Float = 0; var kind: Int32 = 0; var angle: Float = 0, folds: Float = 0, warp: Float = 0, split: Float = 0, grain: Float = 0.030, glow: Float = 1; var back = SIMD4<Float>(), a = SIMD4<Float>(), b = SIMD4<Float>(), c = SIMD4<Float>() }
func hex(_ v: UInt32, _ w: Float = 0) -> SIMD4<Float> { SIMD4(Float(v >> 16 & 255) / 255, Float(v >> 8 & 255) / 255, Float(v & 255) / 255, w) }
func make(_ kind: Int32, _ seed: Float, angle: Float = 0, folds: Float = 2, warp: Float = 0.5, split: Float = 0.06, glow: Float = 1, _ back: UInt32, _ a: UInt32, _ b: UInt32, _ c: UInt32 = 0xFFFFFF, light: Bool = false) -> P {
    P(seed: seed, kind: kind, angle: angle, folds: folds, warp: warp, split: split, glow: glow, back: hex(back, light ? 1 : 0), a: hex(a), b: hex(b), c: hex(c))
}
let all: [(String, P)] = [
    // black and white, with a breath of colour at most
    ("silver", make(0, 3.1, angle: -0.62, folds: 2.1, warp: 1.1, split: 0.07, glow: 1.05, 0x101113, 0xF4F1EC, 0xD3D8E8)),
    ("ember", make(0, 11.4, angle: -0.50, folds: 1.8, warp: 1.3, split: 0.07, glow: 1.05, 0x120F0E, 0xDCC3B4, 0xF3E6DA)),
    ("lilac", make(0, 27.9, angle: 0.55, folds: 1.9, warp: 1.4, split: 0.08, glow: 1.05, 0x100F14, 0xC3BCD8, 0xECE4F2)),
    ("glacier", make(0, 41.2, angle: -0.85, folds: 2.3, warp: 1.2, split: 0.08, glow: 1.05, 0x0D1114, 0xB4C8D4, 0xE6F0F2)),
    ("moss", make(0, 58.6, angle: 0.75, folds: 2.0, warp: 1.5, split: 0.07, glow: 1.0, 0x0E110F, 0xB9C8BC, 0xE8EEDF)),
    ("bloom", make(1, 6.3, folds: 9, warp: 0.9, split: 0.07, glow: 1.05, 0x121011, 0xDCC4CB, 0xF4EBE6)),
    ("fluted", make(2, 9.7, folds: 6.5, warp: 0.5, split: 0.30, glow: 0.95, 0x0B0B0D, 0xD8CCC4, 0xA9AEC2, 0xECE8EA)),
    ("halo", make(3, 0.4, warp: 0.5, split: 0.05, glow: 1.25, 0x09090B, 0xDADFEA, 0xEFE6DF)),
    ("banana", make(0, 73.3, angle: -0.35, folds: 1.7, warp: 1.4, split: 0.07, glow: 1.05, 0x12110D, 0xE2D7B4, 0xF7F2E2)),
]

let args = CommandLine.arguments.dropFirst(), folder = URL(filePath: args.first ?? "wallpaper")
let numbers = args.dropFirst().compactMap { Int($0) }, only = args.dropFirst().filter { Int($0) == nil }
let W = numbers.first ?? 3840, H = numbers.count > 1 ? numbers[1] : 2400
let gpu = MTLCreateSystemDefaultDevice()!, queue = gpu.makeCommandQueue()!, lib = try! gpu.makeLibrary(source: code, options: nil)
let draw = try! gpu.makeComputePipelineState(function: lib.makeFunction(name: "draw")!), finish = try! gpu.makeComputePipelineState(function: lib.makeFunction(name: "finish")!)
func tex(_ f: MTLPixelFormat, _ mode: MTLStorageMode) -> MTLTexture { let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: W, height: H, mipmapped: false); d.usage = [.shaderRead, .shaderWrite]; d.storageMode = mode; return gpu.makeTexture(descriptor: d)! }
try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for (name, look) in all where only.isEmpty || only.contains(name) {
    let sum = tex(.rgba32Float, .shared), out = tex(.rgba8Unorm, .shared)
    sum.replace(region: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0, withBytes: [Float](repeating: 0, count: W * H * 4), bytesPerRow: W * 16)
    func run(_ s: MTLComputePipelineState, _ t: [MTLTexture], _ p: P) {
        var p = p; let b = queue.makeCommandBuffer()!, e = b.makeComputeCommandEncoder()!
        e.setComputePipelineState(s); e.setTextures(t, range: 0..<t.count); e.setBytes(&p, length: MemoryLayout<P>.stride, index: 0)
        e.dispatchThreads(MTLSize(width: W, height: H, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1)); e.endEncoding(); b.commit(); b.waitUntilCompleted()
        if let x = b.error { print(name, x); exit(1) }
    }
    var p = look; p.size = SIMD2(Float(W), Float(H))
    for y in 0..<3 { for x in 0..<3 { p.jitter = SIMD2((Float(x) + 0.5) / 3, (Float(y) + 0.5) / 3); run(draw, [sum], p) } }
    run(finish, [sum, out], p)
    var bytes = [UInt8](repeating: 0, count: W * H * 4)
    out.getBytes(&bytes, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
    let image = CGContext(data: &bytes, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
    let file = folder.appending(path: name.replacingOccurrences(of: " ", with: "-") + ".jpg")
    let d = CGImageDestinationCreateWithURL(file as CFURL, "public.jpeg" as CFString, 1, nil)!
    CGImageDestinationAddImage(d, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary); CGImageDestinationFinalize(d)
    print(name)
}
