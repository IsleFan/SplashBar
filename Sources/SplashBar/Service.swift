import Foundation

/// 管理 LaunchAgent `local.splash`：由 SplashBar 依 SplashConfig 產生 plist，
/// 並用 launchctl 註冊（bootstrap）、解除註冊（bootout）、啟動（kickstart）、停止（SIGTERM）。
enum SplashService {
    static let label = "local.splash"
    static let plistURL = URL(fileURLWithPath: NSHomeDirectory() + "/Library/LaunchAgents/local.splash.plist")
    static let outLog = NSHomeDirectory() + "/Library/Logs/splash.out.log"
    static let errLog = NSHomeDirectory() + "/Library/Logs/splash.err.log"
    static var domain: String { "gui/\(getuid())" }
    static var target: String { "\(domain)/\(label)" }

    enum State: Equatable {
        case unregistered       // 沒有 plist
        case notLoaded          // 有 plist 但 launchd 沒載入
        case stopped
        case running(pid: Int32)
    }

    static func state() -> State {
        let (code, out) = run(["print", target])
        guard code == 0 else {
            return FileManager.default.fileExists(atPath: plistURL.path) ? .notLoaded : .unregistered
        }
        if let pid = value(of: "pid", in: out).flatMap(Int32.init), pid > 0 {
            return .running(pid: pid)
        }
        return .stopped
    }

    // MARK: 註冊

    static func plist(for c: SplashConfig) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": c.programArguments,
            "RunAtLoad": c.runAtLoad,
            "ProcessType": "Interactive",
            "StandardOutPath": outLog,
            "StandardErrorPath": errLog,
        ]
    }

    /// 已安裝的 plist 是否與目前設定一致（不一致代表需要重新註冊才會生效）。
    static func installedMatches(_ c: SplashConfig) -> Bool {
        guard let data = try? Data(contentsOf: plistURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return false }
        return (dict["ProgramArguments"] as? [String]) == c.programArguments
            && (dict["RunAtLoad"] as? Bool ?? false) == c.runAtLoad
    }

    /// 寫入 plist 並載入。已載入的會先 bootout（會停止正在跑的 Splash），
    /// 原本在跑的話重新註冊後再啟動。第一次覆寫舊 plist 時留一份 .bak。
    static func register(_ c: SplashConfig) throws {
        let wasRunning: Bool = { if case .running = state() { return true }; return false }()
        let fm = FileManager.default
        let backup = plistURL.appendingPathExtension("bak")
        if fm.fileExists(atPath: plistURL.path), !fm.fileExists(atPath: backup.path),
           let data = try? Data(contentsOf: plistURL),
           let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
           (dict["ProgramArguments"] as? [String])?.first?.hasSuffix(".sh") == true {
            try fm.copyItem(at: plistURL, to: backup)
        }
        let data = try PropertyListSerialization.data(fromPropertyList: plist(for: c), format: .xml, options: 0)
        try fm.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: plistURL, options: .atomic)

        if state() != .notLoaded { bootout() }
        let (code, out) = run(["bootstrap", domain, plistURL.path])
        guard code == 0 else { throw ServiceError(message: "launchctl bootstrap 失敗：\(out)") }
        if wasRunning { start() }
    }

    /// 停止並卸載服務，刪除 plist。
    static func unregister() throws {
        bootout()
        if FileManager.default.fileExists(atPath: plistURL.path) {
            try FileManager.default.removeItem(at: plistURL)
        }
    }

    private static func bootout() {
        _ = run(["bootout", target])
        // bootout 是非同步的，等它真的卸載，避免緊接著 bootstrap 失敗
        for _ in 0..<50 where run(["print", target]).0 == 0 { usleep(100_000) }
    }

    // MARK: 啟停

    static func start() {
        if state() == .notLoaded {
            _ = run(["bootstrap", domain, plistURL.path])
        }
        _ = run(["kickstart", target])
    }

    /// 送 SIGTERM，Splash 會讓進行中的請求最多再跑 5 秒後結束。plist 沒設 KeepAlive，不會自動重啟。
    static func stop() {
        _ = run(["kill", "SIGTERM", target])
    }

    /// 停止 Splash 並等它真的結束（記憶體釋放），最多 15 秒；沒停下來就丟錯。
    static func stopAndWait() throws {
        guard case .running = state() else { return }
        stop()
        for _ in 0..<150 {
            if case .running = state() { usleep(100_000) } else { return }
        }
        throw ServiceError(message: "Splash 沒有停止。")
    }

    /// 查 /v1/models：有回應才算就緒（模型載入期間程序已在跑，但 API 還沒起來），
    /// 並取第一個模型 id（即 API 對外的模型名稱）。
    static func apiStatus(port: Int) async -> (ready: Bool, model: String?) {
        var req = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/v1/models")!)
        req.timeoutInterval = 1
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return (false, nil) }
        struct Models: Decodable { struct M: Decodable { let id: String }; let data: [M] }
        return (true, (try? JSONDecoder().decode(Models.self, from: data))?.data.first?.id)
    }

    /// 目前在 port 上 LISTEN 的程序（pid, 名稱）；沒有則回 nil。
    static func portOwner(_ port: Int) -> (pid: Int32, name: String)? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        p.arguments = ["-nP", "-iTCP:\(port)", "-sTCP:LISTEN", "-Fpc"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        var pid: Int32?, name = "?"
        for line in out.split(separator: "\n") {
            if line.hasPrefix("p"), pid == nil { pid = Int32(line.dropFirst()) }
            else if line.hasPrefix("c"), name == "?" { name = String(line.dropFirst()) }
        }
        guard let pid else { return nil }
        return (pid, processTitle(pid) ?? name)
    }

    /// ps 顯示的程序名稱（例如 omlx-server 會改自己的 title，lsof 只看得到 python3.11）。
    private static func processTitle(_ pid: Int32) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-o", "command=", "-p", String(pid)]
        let pipe = Pipe()
        p.standardOutput = pipe
        guard (try? p.run()) != nil else { return nil }
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return out.split(separator: " ").first.map { URL(fileURLWithPath: String($0)).lastPathComponent }
    }

    static func checkExecutable(_ c: SplashConfig) throws {
        if let msg = c.executableProblem { throw ServiceError(message: msg + "，請到「服務設定」修正。") }
    }

    /// 要啟動前確認 port 沒被別的程序佔用（Splash 自己佔用不算）。
    static func checkPortFree(_ port: Int) throws {
        guard let owner = portOwner(port) else { return }
        if case .running(let pid) = state(), owner.pid == pid { return }
        throw ServiceError(message: "Port \(port) 已被 \(owner.name)（PID \(owner.pid)）使用，請到「服務設定」換一個 port。")
    }

    struct ServiceError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static func value(of key: String, in text: String) -> String? {
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, parts[0] == key { return parts[1] }
        }
        return nil
    }

    @discardableResult
    private static func run(_ args: [String]) -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, "\(error)") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
