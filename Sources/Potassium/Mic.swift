import CoreAudio
import Observation
import SwiftUI

/// Mutes the microphone itself, so it's quiet in every app at once.
@MainActor @Observable final class Mic {
    static let shared = Mic()
    private(set) var muted = false
    @ObservationIgnored private var device = AudioObjectID(0)
    @ObservationIgnored private var ours = false       // only undo what we did
    @ObservationIgnored private var up = false
    private static let was = "micVolume"
    private static func at(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeInput) -> AudioObjectPropertyAddress { .init(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain) }
    private static var pick = at(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
    @ObservationIgnored private lazy var swapped: AudioObjectPropertyListenerBlock = { _, _ in MainActor.assumeIsolated { Mic.shared.follow() } }
    @ObservationIgnored private lazy var heard: AudioObjectPropertyListenerBlock = { _, _ in MainActor.assumeIsolated { Mic.shared.read() } }

    var name: String { device == 0 ? "" : Audio.name(device) }

    func sync() {
        let on = Store.shared.prefs.micButton
        guard on != up else { return }
        up = on
        let sys = AudioObjectID(kAudioObjectSystemObject)
        if on { AudioObjectAddPropertyListenerBlock(sys, &Self.pick, .main, swapped); follow() }
        else { release(); AudioObjectRemovePropertyListenerBlock(sys, &Self.pick, .main, swapped); listen(false); device = 0; muted = false; Notch.shared.settle() }
    }

    private func listen(_ on: Bool) {
        guard device != 0 else { return }
        for s in [kAudioDevicePropertyMute, kAudioDevicePropertyVolumeScalar] {
            var a = Self.at(s)
            if on { AudioObjectAddPropertyListenerBlock(device, &a, .main, heard) } else { AudioObjectRemovePropertyListenerBlock(device, &a, .main, heard) }
        }
    }

    /// A new microphone was picked. If you were muted you still are.
    private func follow() {
        let d = Audio.current(input: true) ?? 0
        guard d != device else { return }
        let keep = ours && muted
        if keep { put(false) }
        listen(false)
        device = d
        listen(true)
        if keep, put(true) { ours = true }
        read()
    }

    private func read() {
        let now = Self.quiet(device)
        if !now { ours = false }
        guard now != muted else { return }
        withAnimation(Motion.wing) { muted = now }
        Notch.shared.settle()
    }

    private static func quiet(_ d: AudioObjectID) -> Bool {
        guard d != 0 else { return false }
        var a = at(kAudioDevicePropertyMute), v: UInt32 = 0, n = UInt32(4)
        if AudioObjectHasProperty(d, &a), AudioObjectGetPropertyData(d, &a, 0, nil, &n, &v) == noErr, v == 1 { return true }
        return volume(d) == 0
    }
    private static func volume(_ d: AudioObjectID) -> Float32? {
        var a = at(kAudioDevicePropertyVolumeScalar), v: Float32 = 0, n = UInt32(4)
        return AudioObjectHasProperty(d, &a) && AudioObjectGetPropertyData(d, &a, 0, nil, &n, &v) == noErr ? v : nil
    }

    @discardableResult private func put(_ on: Bool) -> Bool {
        var a = Self.at(kAudioDevicePropertyMute), can: DarwinBoolean = false
        if AudioObjectHasProperty(device, &a), AudioObjectIsPropertySettable(device, &a, &can) == noErr, can.boolValue {
            var v: UInt32 = on ? 1 : 0
            if AudioObjectSetPropertyData(device, &a, 0, nil, 4, &v) == noErr, on || Self.volume(device) != 0 { return true }
        }
        // some microphones have no mute, so they're turned all the way down
        var b = Self.at(kAudioDevicePropertyVolumeScalar)
        guard AudioObjectHasProperty(device, &b), AudioObjectIsPropertySettable(device, &b, &can) == noErr, can.boolValue else { return false }
        if on, let v = Self.volume(device), v > 0 { Home.defaults.set(v, forKey: Self.was) }
        let back = Home.defaults.float(forKey: Self.was)
        var v: Float32 = on ? 0 : back > 0 ? back : 0.7
        return AudioObjectSetPropertyData(device, &b, 0, nil, 4, &v) == noErr
    }

    func toggle() {
        if !up { sync() }
        guard device != 0 else { return HUD.show("no microphone", bad: true) }
        let want = !muted
        guard put(want) else { return HUD.show("this microphone can’t be muted", bad: true) }
        ours = want
        read()
        want ? Feedback.done() : Feedback.tap()
        if !Notch.shared.model.open { Pops.say(want ? "microphone off" : "microphone on") }
    }

    /// Never leaves you muted after potassium's gone.
    func release() { if ours, muted { put(false); ours = false } }
}

struct MicSign: View {
    var size = 13.0, off = true
    var body: some View { Image(systemName: off ? "mic.slash.fill" : "mic.fill").font(.system(size: size, weight: .medium)).foregroundStyle(off ? Theme.danger : Theme.dim).contentTransition(.symbolEffect(.replace)) }
}
