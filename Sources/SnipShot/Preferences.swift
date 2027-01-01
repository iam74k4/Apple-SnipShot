import Foundation
import Observation

/// トレイを置く隅
enum ShelfCorner: String, CaseIterable, Sendable {
    case left, right
}

/// 設定。変えたらすぐに保存する
@MainActor
@Observable
final class Preferences {
    /// トレイに残す数の選択肢
    static let limits = [3, 5]

    /// 撮ったものをトレイに残す
    var keepsShots: Bool { didSet { save(keepsShots, "keepsShots", oldValue) } }
    /// 画面の収録も残す
    var includesVideos: Bool { didSet { save(includesVideos, "includesVideos", oldValue) } }
    var corner: ShelfCorner { didSet { save(corner.rawValue, "corner", oldValue.rawValue) } }
    /// トレイに残す数
    var limit: Int { didSet { save(limit, "limit", oldValue) } }
    /// 1日たったものを、トレイから外す（ファイルはそのまま）
    var dropsOld: Bool { didSet { save(dropsOld, "dropsOld", oldValue) } }
    /// トレイの ✕ で、ファイルもゴミ箱に入れる（オフなら、トレイから外すだけ）
    var trashesOnClose: Bool { didSet { save(trashesOnClose, "trashesOnClose", oldValue) } }

    /// しばらく触らなければ、トレイを小さくする
    var shrinksWhenIdle: Bool { didSet { save(shrinksWhenIdle, "shrinksWhenIdle", oldValue) } }
    /// option と command を押したままなぞって撮る（画面収録の許可が要るので、初めはオフ）
    var tracesToCapture: Bool { didSet { save(tracesToCapture, "tracesToCapture", oldValue) } }

    /// 撮ったスクショを、トレイに積むと同時にコピーする（クリップボードの中身が入れ替わるので、初めはオフ）
    var copiesOnCapture: Bool { didSet { save(copiesOnCapture, "copiesOnCapture", oldValue) } }

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        keepsShots = defaults.object(forKey: "keepsShots") as? Bool ?? true
        includesVideos = defaults.object(forKey: "includesVideos") as? Bool ?? true
        corner = defaults.string(forKey: "corner").flatMap(ShelfCorner.init) ?? .right
        let limit = defaults.integer(forKey: "limit")
        self.limit = Self.limits.contains(limit) ? limit : 5
        dropsOld = defaults.object(forKey: "dropsOld") as? Bool ?? true
        trashesOnClose = defaults.bool(forKey: "trashesOnClose")
        shrinksWhenIdle = defaults.object(forKey: "shrinksWhenIdle") as? Bool ?? true
        tracesToCapture = defaults.bool(forKey: "tracesToCapture")
        copiesOnCapture = defaults.bool(forKey: "copiesOnCapture")
    }

    /// トレイに積んであったもの。次に開いたときに戻す（設定ではないので、変わっても onChange は呼ばない）
    var trayMemory: TrayMemory? {
        get { defaults.data(forKey: "tray").flatMap { try? JSONDecoder().decode(TrayMemory.self, from: $0) } }
        set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "tray") }
    }

    private func save<Value: Equatable>(_ value: Value, _ key: String, _ oldValue: Value) {
        guard value != oldValue else { return }
        defaults.set(value, forKey: key)
        onChange?()
    }
}
