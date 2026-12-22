import Darwin
import Foundation
import IOKit

struct SystemStats {
    /// Share of all cores that was busy since the previous sample, 0...1.
    var cpu = 0.0
    /// How busy the graphics chip is, 0...1, for the whole Mac. Nil if the driver does not say.
    var gpu: Double?
    var memoryUsed: UInt64 = 0
    var memoryTotal = ProcessInfo.processInfo.physicalMemory
    /// Bytes per second over Wi-Fi, Ethernet and cellular.
    var download = 0.0
    var upload = 0.0

    var memoryFraction: Double { memoryTotal > 0 ? Double(memoryUsed) / Double(memoryTotal) : 0 }
}

/// Whole-system load, read from the kernel's counters. One sample costs a few microseconds.
final class SystemMonitor {
    private(set) var stats = SystemStats()
    /// The last two minutes, oldest first, for the overview's graphs.
    private(set) var cpuHistory: [Double] = []
    private(set) var gpuHistory: [Double] = []
    private(set) var memoryHistory: [Double] = []
    private static let historyLength = 60
    private var lastTicks: (busy: UInt64, total: UInt64)?
    private var lastCounters: [String: (received: UInt32, sent: UInt32)] = [:]
    private var lastTime: TimeInterval?

    func sample() {
        sampleCPU()
        sampleMemory()
        sampleNetwork()
        stats.gpu = Self.gpuLoad()
        func record(_ value: Double, in history: inout [Double]) {
            history.append(value)
            if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
        }
        record(stats.cpu, in: &cpuHistory)
        record(stats.gpu ?? 0, in: &gpuHistory)
        record(stats.memoryFraction, in: &memoryHistory)
    }

    private static func gpuLoad() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var busiest: Double?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let statistics = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
                  let percent = (statistics["Device Utilization %"] as? NSNumber)?.doubleValue else { continue }
            busiest = max(busiest ?? 0, percent / 100)
        }
        return busiest.map { min(1, $0) }
    }

    private func sampleCPU() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        // cpu_ticks is (user, system, idle, nice).
        let busy = UInt64(info.cpu_ticks.0) + UInt64(info.cpu_ticks.1) + UInt64(info.cpu_ticks.3)
        let total = busy + UInt64(info.cpu_ticks.2)
        if let last = lastTicks, total > last.total, busy >= last.busy {
            stats.cpu = min(1, Double(busy - last.busy) / Double(total - last.total))
        }
        lastTicks = (busy, total)
    }

    private func sampleMemory() {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        // Activity Monitor's "Memory Used": app memory + wired + compressed.
        let app = UInt64(info.internal_page_count) - min(UInt64(info.internal_page_count), UInt64(info.purgeable_count))
        let pages = app + UInt64(info.wire_count) + UInt64(info.compressor_page_count)
        stats.memoryUsed = min(pages * UInt64(sysconf(_SC_PAGESIZE)), stats.memoryTotal)
    }

    private func sampleNetwork() {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return }
        defer { freeifaddrs(list) }
        var counters: [String: (received: UInt32, sent: UInt32)] = [:]
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            guard let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK), let data = entry.pointee.ifa_data else { continue }
            let name = String(cString: entry.pointee.ifa_name)
            // Physical links only: tunnels would count the same traffic twice.
            guard name.hasPrefix("en") || name.hasPrefix("pdp_ip") else { continue }
            let link = data.assumingMemoryBound(to: if_data.self).pointee
            counters[name] = (link.ifi_ibytes, link.ifi_obytes)
        }
        let now = ProcessInfo.processInfo.systemUptime
        if let lastTime, now > lastTime {
            var received: UInt64 = 0, sent: UInt64 = 0
            for (name, current) in counters {
                guard let previous = lastCounters[name] else { continue }
                // The counters are 32 bits wide and wrap; wrapping subtraction keeps the delta right.
                received += UInt64(current.received &- previous.received)
                sent += UInt64(current.sent &- previous.sent)
            }
            let elapsed = now - lastTime
            stats.download = Double(received) / elapsed
            stats.upload = Double(sent) / elapsed
        }
        lastCounters = counters
        lastTime = now
    }
}
