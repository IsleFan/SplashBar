import ServiceManagement
import SwiftUI

/// 登入時自動開啟 SplashBar。狀態由系統（登入項目）保存，每次都從 SMAppService 讀回，不另存一份。
@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var enabled = SMAppService.mainApp.status == .enabled
    @Published private(set) var error: String?

    func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        refresh()
    }

    func refresh() {
        let status = SMAppService.mainApp.status
        enabled = status == .enabled
        if status == .requiresApproval { error = "請到「系統設定 › 一般 › 登入項目」允許 SplashBar" }
    }
}
