import Observation
import ServiceManagement

/// ログイン時に開く（SMAppService）。利用者がオンにしたときだけ登録する
@MainActor
@Observable
final class LaunchAtLogin {
    private(set) var isOn = false
    /// システム設定で許可してもらう必要がある
    private(set) var needsApproval = false
    private(set) var hasFailed = false

    init() { refresh() }

    func refresh() {
        let status = SMAppService.mainApp.status
        isOn = status == .enabled || status == .requiresApproval
        needsApproval = status == .requiresApproval
    }

    func set(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            hasFailed = false
        } catch {
            Log.app.error("ログイン項目を変えられない \(Log.code(error), privacy: .public)")
            hasFailed = true
        }
        refresh()
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
