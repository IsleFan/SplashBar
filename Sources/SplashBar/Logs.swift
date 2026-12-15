import Foundation

/// 定時整理 Splash 的 log（launchd 寫入的 splash.out.log、splash.err.log）。
/// 每天把目前的 log 封存到 ~/Library/Logs/SplashBar/ 並清空原檔（超過 20 MB 時提前封存），
/// 封存超過 7 天的檔案刪除。Splash 執行中一直開著原檔，所以用「複製後清空」，不搬移也不刪除原檔。
enum SplashLogs {
    /// SplashBar 多久檢查一次。
    static let checkInterval: TimeInterval = 3600
    static let rotateInterval: TimeInterval = 86400
    static let maxSize: UInt64 = 20 << 20
    static let keepDays = 7
    static let archiveDir = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Logs/SplashBar")
    static var logs: [URL] { [SplashService.outLog, SplashService.errLog].map { URL(fileURLWithPath: $0) } }
    private static let rotatedKey = "logsRotatedAt"

    static func cleanUp(logs: [URL] = logs, archive: URL = archiveDir,
                        defaults: UserDefaults = .standard, now: Date = Date()) {
        // 第一次執行只記下時間，一天後才第一次封存
        let last = defaults.object(forKey: rotatedKey) as? Date
        if last == nil { defaults.set(now, forKey: rotatedKey) }
        let due = last.map { now.timeIntervalSince($0) >= rotateInterval } ?? false

        var rotated = false
        for log in logs {
            let size = (try? FileManager.default.attributesOfItem(atPath: log.path)[.size] as? UInt64) ?? 0
            if size > 0, due || size > maxSize, rotate(log, into: archive, now: now) { rotated = true }
        }
        if due || rotated { defaults.set(now, forKey: rotatedKey) }
        purge(archive, before: now.addingTimeInterval(-Double(keepDays) * 86400))
    }

    /// 複製到封存資料夾（例如 splash.out-20261215-153000.log）後清空原檔；複製失敗就不清空。
    @discardableResult
    static func rotate(_ log: URL, into archive: URL, now: Date) -> Bool {
        let fm = FileManager.default
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        let dest = archive.appendingPathComponent(
            "\(log.deletingPathExtension().lastPathComponent)-\(f.string(from: now)).\(log.pathExtension)")
        do {
            try fm.createDirectory(at: archive, withIntermediateDirectories: true)
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: log, to: dest)
            let h = try FileHandle(forWritingTo: log)
            try h.truncate(atOffset: 0)
            try h.close()
            return true
        } catch {
            return false
        }
    }

    /// 刪除封存資料夾裡修改時間早於 cutoff 的 log。
    static func purge(_ archive: URL, before cutoff: Date) {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: archive, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for url in files where url.pathExtension == "log" {
            if let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
               date < cutoff {
                try? fm.removeItem(at: url)
            }
        }
    }
}
