import Foundation

/// Splash 的 SSD 快取（--persistent-cache 的 KV 與 state 檔）。
enum SplashCache {
    /// 目錄內所有檔案實際佔用的磁碟空間。
    static func size(of dir: URL) -> UInt64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey]
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: keys) else { return 0 }
        var total: UInt64 = 0
        for case let url as URL in e {
            total += UInt64((try? url.resourceValues(forKeys: Set(keys)))?.totalFileAllocatedSize ?? 0)
        }
        return total
    }

    /// 刪除目錄內的所有項目，保留目錄本身。
    static func clear(_ dir: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir.path) else { return }
        for item in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            try fm.removeItem(at: item)
        }
    }
}
