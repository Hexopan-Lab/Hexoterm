import Darwin
import Foundation
import HexotermKit

/// Adds up CPU and memory for each terminal's whole process tree, and reads git branches, away from the main thread.
actor ProcessSampler {
    private struct Key: Hashable {
        var pid: pid_t
        var started: UInt64
    }

    private var lastTimes: [Key: UInt64] = [:]
    private var lastSample: UInt64 = 0

    func sample(roots: [pid_t]) -> [pid_t: ProcessUsage] {
        var parents: [pid_t: pid_t] = [:]
        for pid in Self.allPIDs() {
            var info = proc_bsdshortinfo()
            let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
            if proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size { parents[pid] = pid_t(info.pbsi_ppid) }
        }
        // The kernel reports CPU times in mach ticks, the unit of this clock, so their ratio needs no conversion.
        let now = mach_absolute_time()
        let elapsed = lastSample == 0 ? 0 : Double(now - lastSample)
        var times: [Key: UInt64] = [:]
        var result: [pid_t: ProcessUsage] = [:]
        for (root, members) in ProcessTree.members(of: roots, parents: parents) {
            var total = ProcessUsage()
            for pid in members {
                var usage = rusage_info_v2()
                let status = withUnsafeMutablePointer(to: &usage) { pointer in
                    pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
                }
                guard status == 0 else { continue }
                let key = Key(pid: pid, started: usage.ri_proc_start_abstime)
                let time = usage.ri_user_time + usage.ri_system_time
                times[key] = time
                total.memory += usage.ri_phys_footprint
                // Compared process by process, so one that exits never makes the total go backwards.
                if elapsed > 0, let last = lastTimes[key], time > last { total.cpu += Double(time - last) / elapsed }
            }
            result[root] = total
        }
        lastTimes = times
        lastSample = now
        return result
    }

    func branches(at paths: [String]) -> [String: String] {
        var result: [String: String] = [:]
        for path in paths { result[path] = GitHead.branch(at: path) }
        return result
    }

    private static func allPIDs() -> [pid_t] {
        let capacity = Int(proc_listallpids(nil, 0)) + 64
        guard capacity > 64 else { return [] }
        var pids = [pid_t](repeating: 0, count: capacity)
        let count = proc_listallpids(&pids, Int32(capacity * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(max(0, Int(count))))
    }
}
