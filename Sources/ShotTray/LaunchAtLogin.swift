import Observation
import ServiceManagement

/// ログイン時に開く（SMAppService）。利用者がオンにしたときだけ登録する
@MainActor
@Observable
final class LaunchAtLogin {
    private(set) var isOn = false
    /// システム設定で許可してもらう必要がある
    private(set) var needsApproval = false
    /// 頼んだとおりにならなかった
    private(set) var hasFailed = false
    @ObservationIgnored private let service: LoginItem

    init(service: LoginItem = .main) {
        self.service = service
        refresh()
    }

    /// システム設定で変わっているかもしれないので、読み直す。変わっていたら、前の失敗の知らせは古いので消す
    func refresh() {
        let before = (isOn, needsApproval)
        let status = service.status()
        isOn = status == .enabled || status == .requiresApproval
        needsApproval = status == .requiresApproval
        if before != (isOn, needsApproval) { hasFailed = false }
    }

    func set(_ enabled: Bool) {
        do {
            try enabled ? service.register() : service.unregister()
        } catch {
            Log.app.error("ログイン項目を変えられない \(Log.code(error), privacy: .public)")
        }
        refresh()
        // 許可を待っているだけのとき（register は誤りを返す）は、失敗とは言わず、許可の案内だけを出す
        hasFailed = isOn != enabled
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// macOS のログイン項目（テストで差し替える）
struct LoginItem {
    var status: () -> SMAppService.Status
    var register: () throws -> Void
    var unregister: () throws -> Void

    static let main = LoginItem(
        status: { SMAppService.mainApp.status },
        register: { try SMAppService.mainApp.register() },
        unregister: { try SMAppService.mainApp.unregister() }
    )
}
