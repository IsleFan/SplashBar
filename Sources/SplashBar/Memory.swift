import Darwin
import Foundation

struct MemorySnapshot {
    enum Pressure: String { case normal = "正常", warning = "警告", critical = "嚴重", unknown = "未知" }

    var total: UInt64
    var used: UInt64        // 同「活動監視器」的「已使用記憶體」：App + 聯動 + 已壓縮
    var wired: UInt64
    var compressed: UInt64
    var pressure: Pressure

    var usedFraction: Double { total == 0 ? 0 : Double(used) / Double(total) }

    static func read() -> MemorySnapshot {
        let page = UInt64(getpagesize())
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        let total = ProcessInfo.processInfo.physicalMemory
        guard kr == KERN_SUCCESS else {
            return MemorySnapshot(total: total, used: 0, wired: 0, compressed: 0, pressure: .unknown)
        }
        let app = (UInt64(stats.internal_page_count) - UInt64(stats.purgeable_count)) * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        return MemorySnapshot(total: total, used: app + wired + compressed,
                              wired: wired, compressed: compressed, pressure: readPressure())
    }

    /// kern.memorystatus_vm_pressure_level：1 正常、2 警告、4 嚴重（與 memory_pressure 指令相同來源）。
    private static func readPressure() -> Pressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .unknown }
        switch level {
        case 1: return .normal
        case 2: return .warning
        case 4: return .critical
        default: return .unknown
        }
    }

    /// 程序的實體記憶體占用（phys_footprint，與活動監視器「記憶體」欄相同，含 Metal/GPU 配置）。
    static func footprint(pid: Int32) -> UInt64? {
        var info = rusage_info_v4()
        let rc = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return rc == 0 ? info.ri_phys_footprint : nil
    }

    /// Splash 由 python 主程序 fork 出 serve-native 引擎，模型實際在子程序，所以整棵程序樹加總。
    static func treeFootprint(pid: Int32) -> UInt64? {
        guard var sum = footprint(pid: pid) else { return nil }
        var kids = [pid_t](repeating: 0, count: 64)
        let n = proc_listchildpids(pid, &kids, Int32(kids.count * MemoryLayout<pid_t>.size))
        for child in kids.prefix(Int(max(n, 0))) where child > 0 {
            sum += treeFootprint(pid: child) ?? 0
        }
        return sum
    }
}

func formatGB(_ bytes: UInt64) -> String {
    String(format: "%.1f GB", Double(bytes) / 1_073_741_824)
}
