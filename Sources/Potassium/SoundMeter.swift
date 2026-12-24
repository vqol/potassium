import Accelerate
import AppKit
import CoreAudio
import os

/// Listens to the player, and only the player, to move the bars with the music.
/// Each moment of sound is turned into five numbers and thrown away.
final class SoundMeter: @unchecked Sendable {
    static let shared = SoundMeter()
    private let queue = DispatchQueue(label: "potassium.sound", qos: .userInteractive)
    private let shelf = OSAllocatedUnfairLock(initialState: (bands: [Float](repeating: 0, count: 5), heard: false))

    // only touched on the queue
    private var wanted: String?
    private var running: String?
    private var tap = AudioObjectID(0), device = AudioObjectID(0)
    private var proc: AudioDeviceIOProcID?
    private var samples: [Float] = []
    private var peaks = [Float](repeating: 0.02, count: 5)
    private var smooth = [Float](repeating: 0, count: 5)
    private var rate = 48000.0
    private let size = 1024
    private lazy var fft = vDSP.FFT(log2n: 10, radix: .radix2, ofType: DSPSplitComplex.self)!
    private lazy var window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
    private var listening = false

    /// Five levels from 0 to 1, low notes first. Nil until there's real sound to go by.
    var bands: [Float]? { shelf.withLock { $0.heard ? $0.bands : nil } }

    /// The player's bundle id, or nil to stop.
    func follow(_ app: String?) {
        queue.async { [self] in
            wanted = app
            guard running != wanted else { return }
            stop()
            if let wanted { start(wanted) }
        }
    }

    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress { .init(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain) }
    private static func text(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> String? {
        var a = address(s), v: Unmanaged<CFString>?, n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v?.takeRetainedValue() as String? : nil
    }

    private func start(_ app: String) {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var a = Self.address(kAudioHardwarePropertyProcessObjectList), n = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &n) == noErr else { return }
        var all = [AudioObjectID](repeating: 0, count: Int(n) / 4)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &n, &all) == noErr else { return }
        let ours = all.filter { Self.text($0, kAudioProcessPropertyBundleID)?.hasPrefix(app) == true }
        guard !ours.isEmpty else { return }

        let what = CATapDescription(stereoMixdownOfProcesses: ours)
        what.isPrivate = true
        what.muteBehavior = .unmuted
        what.name = "potassium visualiser"
        guard AudioHardwareCreateProcessTap(what, &tap) == noErr, tap != 0 else { tap = 0; return }

        var out = AudioObjectID(0), size = UInt32(4)
        a = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectGetPropertyData(system, &a, 0, nil, &size, &out)
        guard let uid = Self.text(out, kAudioDevicePropertyDeviceUID) else { return stop() }
        let made: [String: Any] = [
            kAudioAggregateDeviceNameKey: "potassium visualiser", kAudioAggregateDeviceUIDKey: UUID().uuidString, kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceMainSubDeviceKey: uid, kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: uid]], kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: what.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        guard AudioHardwareCreateAggregateDevice(made as CFDictionary, &device) == noErr else { device = 0; return stop() }
        var f = AudioStreamBasicDescription()
        size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        a = Self.address(kAudioTapPropertyFormat)
        if AudioObjectGetPropertyData(tap, &a, 0, nil, &size, &f) == noErr, f.mSampleRate > 0 { rate = f.mSampleRate }
        guard AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue, { [weak self] _, input, _, _, _ in self?.take(input) }) == noErr, let proc, AudioDeviceStart(device, proc) == noErr else { return stop() }
        running = app
        listen()
    }

    private func stop() {
        if device != 0 {
            if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc) }
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != 0 { AudioHardwareDestroyProcessTap(tap) }
        proc = nil; device = 0; tap = 0; running = nil
        samples = []
        smooth = .init(repeating: 0, count: 5)
        shelf.withLock { $0 = (.init(repeating: 0, count: 5), false) }
    }

    /// Starts over when the sound moves to other speakers.
    private func listen() {
        guard !listening else { return }
        listening = true
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, queue) { [weak self] _, _ in
            guard let self, let app = running else { return }
            stop()
            start(app)
        }
    }

    private func take(_ list: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        guard let b = buffers.last, let raw = b.mData else { return }
        let across = max(1, Int(b.mNumberChannels)), frames = Int(b.mDataByteSize) / 4 / across, p = raw.assumingMemoryBound(to: Float.self)
        samples.reserveCapacity(size * 2 + frames)
        for i in 0..<frames { samples.append(across > 1 ? (p[i * across] + p[i * across + 1]) / 2 : p[i]) }
        if samples.count > size * 8 { samples.removeFirst(samples.count - size * 2) }
        while samples.count >= size {
            measure(Array(samples[0..<size]))
            // about as often as the bars are drawn
            samples.removeFirst(min(samples.count, max(size, Int(rate / 24))))
        }
    }

    func measure(_ s: [Float]) {
        let half = size / 2, shaped = vDSP.multiply(s, window)
        var real = [Float](repeating: 0, count: half), imag = real, power = real
        real.withUnsafeMutableBufferPointer { r in imag.withUnsafeMutableBufferPointer { i in
            var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
            shaped.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half)) }
            fft.forward(input: split, output: &split)
            vDSP.squareMagnitudes(split, result: &power)
        } }
        let edges = [40.0, 130, 380, 1100, 3600, 12000], step = rate / Double(size)
        for n in 0..<5 {
            let from = max(1, Int(edges[n] / step)), to = min(half - 1, max(from + 1, Int(edges[n + 1] / step)))
            let loud = sqrt(vDSP.mean(power[from..<to])) / Float(size)
            // measured against the loudest it's been lately, so quiet songs move too
            peaks[n] = max(loud, peaks[n] * 0.994, 0.0004)
            let to1 = pow(min(1, loud / peaks[n]), 0.75)
            smooth[n] += (to1 - smooth[n]) * (to1 > smooth[n] ? 0.8 : 0.5)
        }
        let quiet = vDSP.maximumMagnitude(s) == 0, now = smooth
        shelf.withLock { $0.bands = now; if !quiet { $0.heard = true } }
    }
}
