import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 編輯 Splash 啟動設定、管理 profile，以及服務註冊。
struct SettingsView: View {
    @EnvironmentObject var m: Monitor
    @State private var executable = ""
    @State private var argsText = ""
    @State private var port = 8000
    @State private var runAtLoad = false
    @State private var defaultProfile: String?

    @State private var profiles: [SplashProfile] = []
    @State private var selected = ""
    @State private var newName = ""
    @State private var askName = false
    @State private var confirmUnregister = false
    @State private var profileError: String?

    private var draft: SplashConfig {
        var c = SplashConfig()
        c.executable = executable
        c.arguments = SplashConfig.parseArguments(argsText)
        c.port = port
        c.runAtLoad = runAtLoad
        c.defaultProfile = defaultProfile
        return c
    }
    private var dirty: Bool { draft != m.config }
    private var argsHavePort: Bool { draft.arguments.contains { $0 == "--port" || $0.hasPrefix("--port=") } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            profileSection
            Divider()

            LabeledContent("執行檔") {
                VStack(alignment: .leading, spacing: 2) {
                    TextField("/opt/homebrew/bin/splash", text: $executable)
                        .textFieldStyle(.roundedBorder).font(.system(.body, design: .monospaced))
                    if let problem = SplashConfig.executableProblem(executable) {
                        Text(problem).font(.caption).foregroundStyle(.red)
                    }
                }
            }
            LabeledContent("Port") {
                HStack {
                    TextField("8000", value: $port, format: .number.grouping(.never))
                        .textFieldStyle(.roundedBorder).frame(width: 90)
                    Spacer()
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("參數（一行一個，可用 $HOME 或 ~；含空白的值請加引號；port 請用上面的欄位）")
                    .font(.caption).foregroundStyle(.secondary)
                TextEditor(text: $argsText)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 280)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(.separator))
                if argsHavePort {
                    Text("參數裡有 --port，請刪掉改用 Port 欄位，否則會重複。")
                        .font(.caption).foregroundStyle(.orange)
                }
            }

            Toggle("登入時自動啟動 Splash（RunAtLoad）", isOn: $runAtLoad)

            Divider()

            HStack(spacing: 6) {
                Circle().fill(m.statusColor).frame(width: 8, height: 8)
                Text("服務狀態：\(m.statusText)")
                if m.isRegistered && m.needsApply && !dirty {
                    Text("· 已儲存但尚未套用").foregroundStyle(.orange)
                }
                Spacer()
            }
            .font(.callout)

            if let err = m.serviceError ?? profileError {
                Text(err).font(.caption).foregroundStyle(.red)
            }

            HStack {
                if m.isRegistered {
                    Button("解除註冊…", role: .destructive) { confirmUnregister = true }
                }
                Spacer()
                Button("還原") { load(m.config) }.disabled(!dirty)
                Button("儲存") { m.save(draft, apply: false) }.disabled(!dirty)
                Button(m.isRegistered ? "儲存並套用" : "儲存並註冊") { m.save(draft, apply: true) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(m.busy || (!dirty && m.isRegistered && !m.needsApply))
            }
            if m.isRunning && m.isRegistered {
                Text("套用會停止並重新啟動 Splash（重新載入模型）。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 640)
        .onAppear { load(m.config); reloadProfiles() }
        .confirmationDialog("解除註冊 Splash 服務？", isPresented: $confirmUnregister) {
            Button("解除註冊", role: .destructive) { m.unregister() }
        } message: {
            Text("會停止 Splash 並刪除 ~/Library/LaunchAgents/local.splash.plist。設定仍保留在 SplashBar，可以隨時再註冊。")
        }
        .alert("另存為 profile", isPresented: $askName) {
            TextField("名稱", text: $newName)
            Button("儲存") { saveProfile(named: newName) }
            Button("取消", role: .cancel) {}
        } message: {
            Text("同名的 profile 會被覆蓋。")
        }
    }

    private var profileSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Profile").font(.headline)
                Picker("", selection: $selected) {
                    ForEach(profiles) { p in
                        Text(p.name == defaultProfile ? "\(p.name)（預設）" : p.name).tag(p.name)
                    }
                }
                .labelsHidden().frame(maxWidth: 280).disabled(profiles.isEmpty)
                Button("載入") {
                    if let p = profiles.first(where: { $0.name == selected }) { loadProfile(p) }
                }
                .disabled(selected.isEmpty)
                Button("設為預設") { defaultProfile = selected }
                    .disabled(selected.isEmpty || selected == defaultProfile)
                Button("刪除") { deleteProfile(selected) }
                    .disabled(selected.isEmpty)
                Spacer()
            }
            HStack {
                Button("另存為 profile…") { newName = selected; askName = true }
                Button("匯入 profile…") { importProfile() }
                Button("在 Finder 顯示") {
                    try? FileManager.default.createDirectory(at: SplashProfile.dir, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(SplashProfile.dir)
                }
                Spacer()
                Text("載入或設為預設後，按「儲存並套用」才會生效").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func load(_ c: SplashConfig) {
        executable = c.executable
        argsText = c.argumentsText
        port = c.port
        runAtLoad = c.runAtLoad
        defaultProfile = c.defaultProfile
    }

    private func loadProfile(_ p: SplashProfile) {
        var c = draft
        c.apply(p)
        executable = c.executable
        argsText = c.argumentsText
        port = c.port
    }

    private func reloadProfiles() {
        profiles = SplashProfile.all()
        if !profiles.contains(where: { $0.name == selected }) {
            selected = profiles.first(where: { $0.name == defaultProfile })?.name ?? profiles.first?.name ?? ""
        }
    }

    private func saveProfile(named raw: String) {
        let name = raw.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        do {
            try draft.profile(named: name).save()
            profileError = nil
            selected = name
        } catch {
            profileError = "儲存 profile 失敗：\(error.localizedDescription)"
        }
        reloadProfiles()
    }

    private func deleteProfile(_ name: String) {
        guard let p = profiles.first(where: { $0.name == name }) else { return }
        do { try p.delete(); profileError = nil } catch { profileError = "刪除失敗：\(error.localizedDescription)" }
        if defaultProfile == name { defaultProfile = nil }
        selected = ""
        reloadProfiles()
    }

    private func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let p = try SplashProfile.importFile(url)
            profileError = nil
            reloadProfiles()
            selected = p.name
        } catch {
            profileError = "匯入失敗：檔案不是有效的 SplashBar profile（\(error.localizedDescription)）"
        }
    }
}
