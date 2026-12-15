import Foundation

private let supportDir = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/SplashBar")

/// 一組 Splash 啟動參數，可存成 profile 快速切換。
/// 存在 ~/Library/Application Support/SplashBar/Profiles/<名稱>.json。
struct SplashProfile: Codable, Equatable, Identifiable {
    var name: String
    var executable = "/opt/homebrew/bin/splash"
    /// `splash` 之後的參數（含 `serve`，不含 --port），可含 $HOME 或 ~。
    var arguments: [String] = ["serve"]
    var port = 8000

    var id: String { name }

    static let dir = supportDir.appendingPathComponent("Profiles")

    /// 第一次執行時建立的範例：讓 Splash 從 Hugging Face 下載 Qwen3.8-27B Q4。
    static let example = SplashProfile(name: "Qwen3.8-27B (Hub, Q4)",
                                       arguments: ["serve", "--model", "unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_M"])

    var fileURL: URL {
        let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return Self.dir.appendingPathComponent(safe + ".json")
    }

    static func all() -> [SplashProfile] {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(SplashProfile.self, from: Data(contentsOf: $0)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func named(_ name: String?) -> SplashProfile? {
        all().first { $0.name == name }
    }

    func save() throws {
        try FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true)
        try encodePretty(self).write(to: fileURL, options: .atomic)
    }

    func delete() throws {
        try FileManager.default.removeItem(at: fileURL)
    }

    /// 匯入外部 profile 檔（JSON），存一份到 Profiles 資料夾。
    static func importFile(_ url: URL) throws -> SplashProfile {
        let p = try JSONDecoder().decode(SplashProfile.self, from: Data(contentsOf: url))
        try p.save()
        return p
    }
}

/// 目前套用到服務的設定。存在 ~/Library/Application Support/SplashBar/config.json。
struct SplashConfig: Codable, Equatable {
    var executable = "/opt/homebrew/bin/splash"
    var arguments: [String] = ["serve"]
    var port = 8000
    /// 登入時自動啟動 Splash（plist 的 RunAtLoad）。
    var runAtLoad = false
    /// 預設 profile：沒有 config.json 時用它當初始設定。
    var defaultProfile: String?

    static let fileURL = supportDir.appendingPathComponent("config.json")

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        executable = try c.decodeIfPresent(String.self, forKey: .executable) ?? executable
        arguments = try c.decodeIfPresent([String].self, forKey: .arguments) ?? arguments
        port = try c.decodeIfPresent(Int.self, forKey: .port) ?? port
        runAtLoad = try c.decodeIfPresent(Bool.self, forKey: .runAtLoad) ?? false
        defaultProfile = try c.decodeIfPresent(String.self, forKey: .defaultProfile)
    }

    static func load() -> SplashConfig {
        if let data = try? Data(contentsOf: fileURL),
           let c = try? JSONDecoder().decode(SplashConfig.self, from: data) {
            return c
        }
        // 第一次執行：沒有任何 profile 就建立一個範例 profile 當預設
        if SplashProfile.all().isEmpty { try? SplashProfile.example.save() }
        var c = SplashConfig()
        if let p = SplashProfile.all().first { c.apply(p); c.defaultProfile = p.name }
        return c
    }

    func save() throws {
        try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        try encodePretty(self).write(to: Self.fileURL, options: .atomic)
    }

    mutating func apply(_ p: SplashProfile) {
        executable = p.executable
        arguments = p.arguments
        port = p.port
    }

    /// 目前設定是否就是這個 profile 的內容（用來標示「使用中」）。
    func matches(_ p: SplashProfile) -> Bool {
        executable == p.executable && arguments == p.arguments && port == p.port
    }

    func profile(named name: String) -> SplashProfile {
        SplashProfile(name: name, executable: executable, arguments: arguments, port: port)
    }

    /// 設定裡的模型名稱：有 --served-model-name 用它，否則用 --model。
    var modelName: String? {
        for flag in ["--served-model-name", "--model"] {
            if let i = arguments.firstIndex(of: flag), i + 1 < arguments.count { return arguments[i + 1] }
        }
        return nil
    }

    /// Splash SSD 快取的位置：有 --cache-dir 用它，否則是 Splash 的預設目錄。
    var cacheDirectory: URL {
        if let i = arguments.firstIndex(of: "--cache-dir"), i + 1 < arguments.count {
            return URL(fileURLWithPath: Self.expand(arguments[i + 1]))
        }
        return URL(fileURLWithPath: NSHomeDirectory() + "/Library/Caches/Splash/prefix-cache")
    }

    /// 找不到或不可執行時回傳錯誤訊息。
    var executableProblem: String? {
        Self.executableProblem(executable)
    }

    static func executableProblem(_ path: String) -> String? {
        let p = expand(path)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: p, isDirectory: &isDir) else {
            return "找不到 Splash 執行檔：\(p)"
        }
        if isDir.boolValue || !FileManager.default.isExecutableFile(atPath: p) {
            return "Splash 執行檔無法執行：\(p)"
        }
        return nil
    }

    /// 給 launchd 的完整 ProgramArguments（展開 $HOME 與 ~，最後加上 --port）。
    var programArguments: [String] {
        ([executable] + arguments).map(Self.expand) + ["--port", String(port)]
    }

    // MARK: 參數文字 <-> tokens（設定視窗用，一行一個 flag 與它的值）

    var argumentsText: String {
        var lines: [String] = []
        for t in arguments.map(Self.quoteIfNeeded) {
            if !t.hasPrefix("-"), let last = lines.last, last.hasPrefix("-"), !last.contains(" ") {
                lines[lines.count - 1] = last + " " + t
            } else {
                lines.append(t)
            }
        }
        return lines.joined(separator: "\n")
    }

    static func parseArguments(_ text: String) -> [String] {
        tokenize(text.replacingOccurrences(of: "\\\n", with: " "))
    }

    // MARK: 簡易 shell 斷詞：支援空白分隔、單/雙引號

    static func tokenize(_ s: String) -> [String] {
        var out: [String] = [], cur = "", quote: Character? = nil, has = false
        for ch in s {
            if let q = quote {
                if ch == q { quote = nil } else { cur.append(ch) }
            } else if ch == "\"" || ch == "'" {
                quote = ch; has = true
            } else if ch.isWhitespace {
                if has || !cur.isEmpty { out.append(cur); cur = ""; has = false }
            } else {
                cur.append(ch); has = true
            }
        }
        if has || !cur.isEmpty { out.append(cur) }
        return out
    }

    static func quoteIfNeeded(_ t: String) -> String {
        t.isEmpty || t.contains(where: { $0.isWhitespace || $0 == "'" }) ? "\"\(t)\"" : t
    }

    static func expand(_ t: String) -> String {
        var t = t.replacingOccurrences(of: "${HOME}", with: NSHomeDirectory())
                 .replacingOccurrences(of: "$HOME", with: NSHomeDirectory())
        if t == "~" || t.hasPrefix("~/") { t = NSHomeDirectory() + t.dropFirst() }
        return t
    }
}

private func encodePretty<T: Encodable>(_ v: T) throws -> Data {
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]
    return try enc.encode(v)
}
