import Darwin
import Foundation
import IOKit
import IOKit.ps
import Observation

/// How the Mac is doing. Only reads while something on screen is showing it.
@MainActor @Observable final class Stats {
    static let shared = Stats()

    private(set) var cpu = 0.0                  // 0...1
    private(set) var cores: [Double] = []
    private(set) var gpu: Double?
    private(set) var memory = 0.0
    private(set) var memoryUsed: UInt64 = 0
    private(set) var temperature: Double?       // °C, the warmest part of the chip
    private(set) var down = 0.0                 // bytes a second
    private(set) var up = 0.0
    private(set) var diskFree: Int64 = 0
    private(set) var diskTotal: Int64 = 0
    private(set) var battery: (level: Double, charging: Bool, plugged: Bool)?
    private(set) var cpuHistory: [Double] = []
    private(set) var gpuHistory: [Double] = []
    private(set) var netHistory: [Double] = []

    let memoryTotal = ProcessInfo.processInfo.physicalMemory

    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastTicks: [(busy: UInt64, all: UInt64)] = []
    @ObservationIgnored private var lastNet: (in: UInt64, out: UInt64, at: Date)?

    func watch() {
        watchers += 1
        guard timer == nil else { return }
        read()
        // a second reading soon after, so the first picture isn't empty
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.read() }
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in MainActor.assumeIsolated { Stats.shared.read() } }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func unwatch() {
        watchers = max(0, watchers - 1)
        if watchers == 0 { timer?.invalidate(); timer = nil; lastTicks = []; lastNet = nil }
    }

    var heat: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "cool"
        case .fair: "warm"
        case .serious: "hot"
        case .critical: "very hot"
        @unknown default: "?"
        }
    }

    var uptime: String {
        var t = timeval(), size = MemoryLayout<timeval>.stride
        sysctlbyname("kern.boottime", &t, &size, nil, 0)
        let s = max(0, Int(Date().timeIntervalSince1970) - t.tv_sec)
        let d = s / 86400, h = s % 86400 / 3600, m = s % 3600 / 60
        return d > 0 ? "\(d)d \(h)h" : h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    private func read() {
        readCPU()
        readMemory()
        gpu = Self.readGPU()
        temperature = Thermometer.hottest()
        readNet()
        if let v = try? URL(filePath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) {
            diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0
            diskTotal = Int64(v.volumeTotalCapacity ?? 0)
        }
        battery = Self.readBattery()
        func keep(_ a: inout [Double], _ v: Double) { a.append(v); if a.count > 48 { a.removeFirst(a.count - 48) } }
        keep(&cpuHistory, cpu)
        keep(&gpuHistory, gpu ?? 0)
        keep(&netHistory, down + up)
    }

    private func readCPU() {
        var count: natural_t = 0, info: processor_info_array_t?, n: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &n) == KERN_SUCCESS, let info else { return }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(n) * MemoryLayout<integer_t>.stride)) }
        let ticks = (0..<Int(count)).map { i -> (busy: UInt64, all: UInt64) in
            let at = { (s: Int32) in UInt64(UInt32(bitPattern: info[i * Int(CPU_STATE_MAX) + Int(s)])) }
            let busy = at(CPU_STATE_USER) + at(CPU_STATE_SYSTEM) + at(CPU_STATE_NICE)
            return (busy, busy + at(CPU_STATE_IDLE))
        }
        if lastTicks.count == ticks.count {
            cores = zip(ticks, lastTicks).map { now, was in now.all > was.all ? Double(now.busy &- was.busy) / Double(now.all - was.all) : 0 }
            cpu = cores.reduce(0, +) / Double(max(cores.count, 1))
        }
        lastTicks = ticks
    }

    private func readMemory() {
        var s = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &s) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) } }
        guard ok == KERN_SUCCESS else { return }
        // what Activity Monitor calls "memory used": apps, wired and compressed
        let pages = UInt64(s.internal_page_count) - UInt64(s.purgeable_count) + UInt64(s.wire_count) + UInt64(s.compressor_page_count)
        memoryUsed = pages * UInt64(vm_kernel_page_size)
        memory = min(1, Double(memoryUsed) / Double(memoryTotal))
    }

    private static func readGPU() -> Double? {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &it) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(it) }
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            if let p = IORegistryEntryCreateCFProperty(s, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
               let u = p["Device Utilization %"] as? Int { return Double(u) / 100 }
        }
        return nil
    }

    private func readNet() {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return }
        defer { freeifaddrs(list) }
        var got: UInt64 = 0, sent: UInt64 = 0, p = list
        while let i = p {
            // real network ports only, so a vpn isn't counted twice
            if String(cString: i.pointee.ifa_name).hasPrefix("en"), i.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), let d = i.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                got += UInt64(d.pointee.ifi_ibytes)
                sent += UInt64(d.pointee.ifi_obytes)
            }
            p = i.pointee.ifa_next
        }
        let now = Date()
        if let l = lastNet, got >= l.in, sent >= l.out {
            let t = max(0.1, now.timeIntervalSince(l.at))
            down = Double(got - l.in) / t
            up = Double(sent - l.out) / t
        }
        lastNet = (got, sent, now)
    }

    static func readBattery() -> (level: Double, charging: Bool, plugged: Bool)? {
        let blob = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        for s in IOPSCopyPowerSourcesList(blob).takeRetainedValue() as [CFTypeRef] {
            guard let d = IOPSGetPowerSourceDescription(blob, s)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = d[kIOPSCurrentCapacityKey] as? Int, let full = d[kIOPSMaxCapacityKey] as? Int, full > 0 else { continue }
            return (Double(now) / Double(full), d[kIOPSIsChargingKey] as? Bool ?? false, d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}

/// The chip's own temperature sensors. Apple has no public way to read them, so if this
/// stops working the number just disappears and the cool/warm/hot word stays.
enum Thermometer {
    private typealias Make = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias Match = @convention(c) (CFTypeRef, CFDictionary) -> Int32
    private typealias List = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias Event = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias Value = @convention(c) (CFTypeRef, Int32) -> Double
    private typealias Property = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?

    private static func symbol<T>(_ name: String) -> T? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: T.self) }
    }

    nonisolated(unsafe) private static var client: CFTypeRef?
    nonisolated(unsafe) private static var sensors: [CFTypeRef] = []

    @MainActor static func hottest() -> Double? {
        guard let event: Event = symbol("IOHIDServiceClientCopyEvent"), let value: Value = symbol("IOHIDEventGetFloatValue") else { return nil }
        if client == nil {
            guard let make: Make = symbol("IOHIDEventSystemClientCreate"), let match: Match = symbol("IOHIDEventSystemClientSetMatching"),
                  let list: List = symbol("IOHIDEventSystemClientCopyServices"), let property: Property = symbol("IOHIDServiceClientCopyProperty"),
                  let c = make(kCFAllocatorDefault)?.takeRetainedValue() else { return nil }
            _ = match(c, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
            client = c
            let all = (list(c)?.takeRetainedValue() as? [CFTypeRef]) ?? []
            sensors = all.filter { (property($0, "Product" as CFString)?.takeRetainedValue() as? String)?.contains("tdie") == true }
            if sensors.isEmpty { sensors = all }
        }
        let read = sensors.compactMap { event($0, 15, 0, 0)?.takeRetainedValue() }.map { value($0, 15 << 16) }.filter { $0 > 10 && $0 < 130 }
        return read.max()
    }
}
