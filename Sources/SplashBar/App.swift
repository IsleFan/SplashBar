import SwiftUI

@MainActor
final class Monitor: ObservableObject {
    @Published var state: SplashService.State = .notLoaded
    @Published var apiReady = false
    /// API 回報的模型名稱（執行中才有）。
    @Published var runningModel: String?
    @Published var memory = MemorySnapshot.read()
    @Published var splashFootprint: UInt64?
    /// Splash SSD 快取佔用的磁碟空間。
    @Published var cacheSize: UInt64 = 0
    @Published var busy = false
    @Published var config = SplashConfig.load()
    /// 已註冊的 plist 與目前設定不同，需「套用」才生效。
    @Published var needsApply = false
    @Published var serviceError: String?
    /// 啟動時與每次刷新都檢查 splash 執行檔是否存在。
    @Published var executableProblem: String?
    /// Profiles 資料夾裡的所有 profile（面板下拉選單用）。
    @Published var profiles: [SplashProfile] = []
    private var lastLogCleanup = Date.distantPast

    init() {
        if !FileManager.default.fileExists(atPath: SplashConfig.fileURL.path) { try? config.save() }
        Task { await loop() }
    }

    private func loop() async {
        await refresh()
        if let problem = executableProblem {
            // 程式啟動時找不到 splash：跳出提示，面板也會持續顯示紅字
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "找不到 Splash"
            alert.informativeText = problem + "\n\n請確認 Splash 已安裝（brew install splash），或在 SplashBar 的「服務設定…」修改執行檔路徑。"
            alert.runModal()
        }
        while true {
            try? await Task.sleep(for: .seconds(2))
            await refresh()
        }
    }

    func refresh() async {
        state = SplashService.state()
        needsApply = state != .unregistered && !SplashService.installedMatches(config)
        executableProblem = config.executableProblem
        profiles = SplashProfile.all()
        if Date().timeIntervalSince(lastLogCleanup) > SplashLogs.checkInterval {
            lastLogCleanup = Date()
            Task.detached { SplashLogs.cleanUp() }
        }
        memory = MemorySnapshot.read()
        let cacheDir = config.cacheDirectory
        cacheSize = await Task.detached { SplashCache.size(of: cacheDir) }.value
        if case .running(let pid) = state {
            splashFootprint = MemorySnapshot.treeFootprint(pid: pid)
            let api = await SplashService.apiStatus(port: config.port)
            apiReady = api.ready
            runningModel = api.model
        } else {
            splashFootprint = nil
            apiReady = false
            runningModel = nil
        }
    }

    func toggle() {
        let port = config.port
        let c = config
        if isRunning {
            perform { SplashService.stop() }
        } else {
            perform {
                try SplashService.checkExecutable(c)
                try SplashService.checkPortFree(port)
                SplashService.start()
            }
        }
    }

    /// 在背景執行會卡住的 launchctl 操作，完成後刷新狀態。
    private func perform(_ work: @escaping @Sendable () throws -> Void) {
        busy = true
        serviceError = nil
        Task.detached {
            var message: String?
            do { try work() } catch { message = error.localizedDescription }
            try? await Task.sleep(for: .seconds(1))
            await MainActor.run { self.busy = false; self.serviceError = message }
            await self.refresh()
        }
    }

    /// 依目前設定註冊（或重新註冊）服務。
    func register() {
        let c = config
        perform {
            try SplashService.checkExecutable(c)
            try SplashService.checkPortFree(c.port)
            try SplashService.register(c)
        }
    }

    func unregister() {
        perform { try SplashService.unregister() }
    }

    /// 儲存設定；apply 為 true 時一併重新註冊服務。
    func save(_ c: SplashConfig, apply: Bool) {
        do { try c.save() } catch { serviceError = "儲存設定失敗：\(error.localizedDescription)"; return }
        config = c
        if apply { register() } else { Task { await refresh() } }
    }

    /// 清除 SSD 快取。Splash 執行中時先停止、清除後再啟動（執行中刪檔不會釋放空間）。
    func clearCache() {
        let dir = config.cacheDirectory
        let wasRunning = isRunning
        perform {
            if wasRunning {
                do { try SplashService.stopAndWait() } catch {
                    throw SplashService.ServiceError(message: "Splash 沒有停止，快取未清除。")
                }
            }
            try SplashCache.clear(dir)
            if wasRunning { SplashService.start() }
        }
    }

    /// 切換到另一個 profile：存成目前設定，停止舊的 Splash（釋放記憶體）後用新設定註冊並啟動。
    func switchTo(_ p: SplashProfile) {
        var new = config
        new.apply(p)
        let c = new
        do { try c.save() } catch { serviceError = "儲存設定失敗：\(error.localizedDescription)"; return }
        config = c
        perform {
            try SplashService.checkExecutable(c)
            do { try SplashService.stopAndWait() } catch {
                throw SplashService.ServiceError(message: "舊的 Splash 沒有停止，沒有切換。")
            }
            try SplashService.checkPortFree(c.port)
            try SplashService.register(c)
            SplashService.start()
        }
    }

    /// 與目前設定相同的 profile 名稱。
    var currentProfile: String? { profiles.first { config.matches($0) }?.name }

    var isRegistered: Bool { state != .unregistered }

    var statusText: String {
        switch state {
        case .unregistered: return "未註冊"
        case .notLoaded: return "未載入"
        case .stopped: return "已停止"
        case .running: return apiReady ? "執行中（API 就緒）" : "啟動中（載入模型）"
        }
    }

    var statusColor: Color {
        switch state {
        case .running: return apiReady ? .green : .orange
        default: return .secondary
        }
    }

    var isRunning: Bool { if case .running = state { return true }; return false }
}

/// 從 Finder／Launchpad 再次打開已在執行的 SplashBar 時，不要自動開出設定視窗。
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { false }
}

@main
struct SplashBarApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @StateObject private var monitor = Monitor()
    @AppStorage("memoryDisplay") private var display: MemoryDisplay = .percent

    var body: some Scene {
        Window("Splash 服務設定", id: "settings") {
            SettingsView().environmentObject(monitor)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        // 上次結束時設定視窗開著，macOS 會在下次啟動時把它還原；狀態列程式不需要這個行為
        .restorationBehavior(.disabled)

        MenuBarExtra {
            PanelView().environmentObject(monitor)
        } label: {
            Image(nsImage: StatusIcon.image(fraction: monitor.memory.usedFraction,
                                            running: monitor.isRunning, ready: monitor.apiReady))
            Text(display.text(monitor.memory)).monospacedDigit()
        }
        .menuBarExtraStyle(.window)
    }
}

struct PanelView: View {
    @EnvironmentObject var m: Monitor
    @AppStorage("memoryDisplay") private var display: MemoryDisplay = .percent
    @StateObject private var login = LoginItem()
    @Environment(\.openWindow) private var openWindow
    @State private var pick = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle().fill(m.statusColor).frame(width: 10, height: 10)
                Text("Splash").font(.headline)
                Text(m.statusText).foregroundStyle(.secondary)
                Spacer()
                Toggle("", isOn: Binding(get: { m.isRunning }, set: { _ in m.toggle() }))
                    .toggleStyle(.switch).labelsHidden().disabled(m.busy || !m.isRegistered)
            }
            if !m.isRegistered {
                Button("註冊服務") { m.register() }.disabled(m.busy)
            } else if m.needsApply {
                Text(m.isRunning ? "服務設定已變更，套用時會重新啟動 Splash" : "服務設定已變更，尚未套用")
                    .font(.caption).foregroundStyle(.orange)
                Button("套用設定") { m.register() }.disabled(m.busy)
            }
            if let problem = m.executableProblem {
                Label(problem + "，請到「服務設定」修正。", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.red).lineLimit(4)
            }
            if let err = m.serviceError {
                Text(err).font(.caption).foregroundStyle(.red).lineLimit(4)
            }
            if !m.profiles.isEmpty {
                HStack {
                    Picker("", selection: Binding(get: { selectedProfile }, set: { pick = $0 })) {
                        ForEach(m.profiles) { p in
                            Text(p.name == m.currentProfile ? "\(p.name)（使用中）" : p.name).tag(p.name)
                        }
                    }
                    .labelsHidden()
                    Button(m.isRunning ? "切換" : "啟動") { confirmSwitch() }
                        .disabled(m.busy || (m.isRunning && selectedProfile == m.currentProfile))
                }
            }
            if let model = m.runningModel ?? m.config.modelName {
                row("模型", model)
            }
            if m.isRunning {
                row("Port", "\(m.config.port)")
                row("Splash 占用", m.splashFootprint.map(formatGB) ?? "—")
            }
            HStack {
                Text("SSD 快取").foregroundStyle(.secondary)
                Spacer()
                Text(formatGB(m.cacheSize)).monospacedDigit()
                Button("清除") { confirmClearCache() }
                    .controlSize(.small).disabled(m.busy || m.cacheSize == 0)
                    .help(m.config.cacheDirectory.path)
            }

            Divider()

            Text("統一記憶體").font(.subheadline.bold())
            ProgressView(value: m.memory.usedFraction).tint(Color(nsColor: usageNSColor(m.memory.usedFraction)))
            row("已使用", "\(formatGB(m.memory.used)) / \(formatGB(m.memory.total))")
            row("聯動 / 已壓縮", "\(formatGB(m.memory.wired)) / \(formatGB(m.memory.compressed))")
            HStack {
                Text("記憶體壓力").foregroundStyle(.secondary)
                Spacer()
                Text(m.memory.pressure.rawValue).foregroundStyle(pressureColor).bold()
            }

            HStack {
                Text("狀態列顯示").foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: $display) {
                    ForEach(MemoryDisplay.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }

            HStack {
                Text("登入時自動開啟").foregroundStyle(.secondary)
                Spacer()
                Toggle("", isOn: Binding(get: { login.enabled }, set: { login.set($0) }))
                    .toggleStyle(.switch).labelsHidden()
            }
            if let err = login.error {
                Text(err).font(.caption).foregroundStyle(.red)
            }

            Divider()

            HStack {
                Button("服務設定…") {
                    openWindow(id: "settings")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Button("開啟 Log") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: SplashService.outLog))
                }
                Spacer()
                Button("結束") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 300)
        .onAppear { login.refresh() }
    }

    private var pressureColor: Color { m.memory.pressure.color }

    /// 下拉選單選中的 profile：沒選過就顯示使用中的那個。
    private var selectedProfile: String {
        m.profiles.contains { $0.name == pick } ? pick : (m.currentProfile ?? m.profiles.first?.name ?? "")
    }

    /// Splash 執行中時切換會中斷進行中的請求並重新載入模型，先確認。
    private func confirmSwitch() {
        guard let p = m.profiles.first(where: { $0.name == selectedProfile }) else { return }
        if m.isRunning {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "切換到「\(p.name)」？"
            alert.informativeText = "目前的 Splash 會停止並釋放記憶體，再用新的 profile 啟動並載入模型；進行中的請求會中斷。"
            alert.addButton(withTitle: "切換")
            alert.addButton(withTitle: "取消")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        m.switchTo(p)
    }

    /// Splash 執行中時清除快取會重啟服務、中斷進行中的請求，先確認。
    private func confirmClearCache() {
        if m.isRunning {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "清除 Splash 快取？"
            alert.informativeText = "Splash 正在執行，清除時會重新啟動服務，進行中的請求會中斷。"
            alert.addButton(withTitle: "清除並重新啟動")
            alert.addButton(withTitle: "取消")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        m.clearCache()
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).foregroundStyle(.secondary)
            Spacer()
            Text(v).monospacedDigit().lineLimit(1).truncationMode(.middle).textSelection(.enabled)
        }
    }
}
