import AppKit
import Observation
import CaptureCore

@MainActor @Observable
final class EditorSession {
    private(set) var record: CaptureRecord
    private(set) var history: EditHistory
    let image: CGImage?
    let store: AppStore
    var tool = AnnotationTool.arrow
    var color = InkColor.red
    var strokeWidth = 6.0
    var labelText = "Label"
    var latestExport: URL?

    init(record: CaptureRecord, store: AppStore) {
        self.record = record; history = EditHistory(record.annotations); self.store = store
        if let url = store.library?.sourceURL(for: record) {
            do { image = try ImageRenderer.load(url) }
            catch { image = nil; store.report(error) }
        } else { image = nil }
    }

    func reload(_ updated: CaptureRecord) {
        guard updated.revision != record.revision else { return }
        record = updated; history = EditHistory(updated.annotations); latestExport = nil
    }

    func append(_ annotation: Annotation) {
        guard annotation.isValid else { return }
        var next = history; next.append(annotation); commit(next)
    }
    func undo() { var next = history; next.undo(); commit(next) }
    func redo() { var next = history; next.redo(); commit(next) }
    func clear() { var next = history; next.set([]); commit(next) }

    func rename(_ title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var updated = record; updated.title = name
        do { record = try store.update(updated, expectedRevision: record.revision) }
        catch { store.report(error) }
    }

    private func commit(_ next: EditHistory) {
        guard next.annotations != record.annotations else { return }
        var updated = record; updated.annotations = next.annotations
        do {
            record = try store.update(updated, expectedRevision: record.revision)
            history = next; latestExport = nil
        } catch { store.report(error) }
    }

    func rendered() throws -> CGImage {
        guard let image else { throw CaptureError.missingCapture }
        return try ImageRenderer.render(image, annotations: history.annotations)
    }

    func export() {
        do { latestExport = store.export(try rendered()).first }
        catch { store.report(error) }
    }
    func copy() {
        do {
            let png = try ImageRenderer.png(rendered())
            NSPasteboard.general.clearContents()
            guard NSPasteboard.general.setData(png, forType: .png) else { throw CaptureError.verificationFailed }
            store.status = "Flattened image copied"
        } catch { store.report(error) }
    }
}
