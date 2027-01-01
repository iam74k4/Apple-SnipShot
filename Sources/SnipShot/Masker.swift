import AppKit
import Observation

/// 隠す所を選んでいる1枚
@MainActor
@Observable
final class MaskEditor {
    let item: ScreenshotItem
    /// 元の画像
    let picture: ShotFiles.Picture
    var edit: MaskEdit
    /// 文字を読んでいる途中
    var isReading = false
    var isSaving = false

    init(item: ScreenshotItem, picture: ShotFiles.Picture, edit: MaskEdit) { (self.item, self.picture, self.edit) = (item, picture, edit) }
}

/// マスクしてコピー: 隠したほうがよい文字を見つけて塗っておき、選び直してもらってから、隠した写しをコピーする。
/// 写しは元のファイルの隣に作り、トレイの1枚と入れ替える（次にコピーしても、隠したままになるように）。
/// 読むのは、選ぶ画面を開いたときだけ。読んだ文字は持たない（場所と種類だけを使う）
@MainActor
final class Masker {
    private let shelf: ShelfController

    /// 隠した写しの、元のファイルと塗った所（直すときに、元の画像から塗り直す）
    private struct Source {
        let original: URL
        let marks: [CGRect]
        let words: [SecretReader.Word]
    }

    private var sources: [URL: Source] = [:]
    private(set) var editor: MaskEditor?
    private var isOpening = false
    private var work: Task<Void, Never>?

    /// 選ぶ画面を出す・閉じる
    var present: (MaskEditor) -> Void = { _ in }
    var dismiss: () -> Void = {}
    var say: (String) -> Void = { _ in }
    // 差し替えられるもの（テスト）
    var open: @Sendable (URL) -> ShotFiles.Picture? = { ShotFiles.picture(at: $0) }
    var read: @Sendable (ShotFiles.Picture) -> SecretReader.Reading? = { try? SecretReader.read($0.image, scale: $0.scale) }
    var save: @Sendable (ShotFiles.Picture, [CGRect], URL, URL?) throws -> URL = { try ShotFiles.saveMasked($0, $1, of: $2, replacing: $3) }

    init(shelf: ShelfController) { self.shelf = shelf }

    /// 選ぶ画面を出す。もう出していれば、前に出す（塗った所を無くさない）
    func edit(_ item: ScreenshotItem) {
        if let editor {
            present(editor)
            return
        }
        guard !item.isVideo, !isOpening else { return }
        isOpening = true
        let source = sources[item.url]
        work = Task { [open, read] in
            // 元のファイルが無くなっていれば、隠した写しの上に塗り足す
            let (picture, isOriginal) = await Task.detached(priority: .userInitiated) { () -> (ShotFiles.Picture?, Bool) in
                if let source, let picture = open(source.original) { return (picture, true) }
                return (open(item.url), false)
            }.value
            isOpening = false
            guard let picture else {
                say(tr("ファイルを読めませんでした"))
                return
            }
            let size = CGSize(width: picture.image.width, height: picture.image.height)
            let editor = MaskEditor(item: item, picture: picture, edit: MaskEdit(size: size))
            self.editor = editor
            if let source, isOriginal {
                editor.edit = MaskEdit(size: size, words: source.words, marks: source.marks)
                present(editor)
                return
            }
            sources[item.url] = nil
            editor.isReading = true
            present(editor)
            let reading = await Task.detached(priority: .userInitiated) { read(picture) }.value
            editor.edit = MaskEdit(size: size, words: reading?.words ?? [], marks: reading?.found.map(\.rect) ?? [])
            editor.isReading = false
        }
    }

    func cancel() {
        guard let editor, !editor.isSaving else { return }
        close()
    }

    private func close() {
        editor = nil
        dismiss()
    }

    /// 隠した写しを作ってトレイの1枚と入れ替え、コピーする
    func finish() {
        guard let editor, !editor.isSaving, !editor.isReading else { return }
        editor.isSaving = true
        work = Task {
            guard let item = await replace(editor) else {
                editor.isSaving = false
                say(tr("保存できませんでした"))
                return
            }
            close()
            shelf.copy([item])
        }
    }

    /// 開く・読む・保存が済むまで待つ（テスト用）
    func waitUntilDone() async { await work?.value }

    /// 塗った所に合わせたファイルを作り、トレイの1枚と入れ替える。作れなければ nil
    private func replace(_ editor: MaskEditor) async -> ScreenshotItem? {
        let (item, edit, picture, save) = (editor.item, editor.edit, editor.picture, self.save), source = sources[item.url]
        if edit.marks == source?.marks ?? [] { return item }
        if edit.marks.isEmpty {
            // 全部外したら、元のファイルに戻す。隠した写しは、もう要らない
            guard let source, let original = shelf.replace(item, with: source.original) else { return nil }
            sources[item.url] = nil
            try? await shelf.moveToTrash(item.url)
            return original
        }
        let original = source?.original ?? item.url
        shelf.holdsScans = true
        defer { shelf.holdsScans = false }
        do {
            let url = try await Task.detached(priority: .userInitiated) { try save(picture, edit.marks, original, source == nil ? nil : item.url) }.value
            sources[url] = Source(original: original, marks: edit.marks, words: edit.words)
            return shelf.replace(item, with: url)
        } catch {
            Log.app.error("隠した写しを保存できない \(Log.code(error), privacy: .public)")
            return nil
        }
    }
}
