import AppKit
import Observation
import CaptureCore

@MainActor @Observable
final class EditorSession {
    private(set) var edits: CaptureEditState
    private(set) var saveError: String?
    var record: CaptureRecord { edits.record }
    var history: EditHistory { edits.history }
    var title: String { edits.title }
    var hasUnsavedChanges: Bool { edits.hasUnsavedChanges }
    let image: CGImage?
    unowned let store: AppStore
    var tool = AnnotationTool.arrow
    var color = InkColor.red
    var strokeWidth = 6.0
    var labelText = "Label"
    var latestExport: URL?

    init(record: CaptureRecord, store: AppStore) {
        edits = CaptureEditState(record: record); self.store = store
        if let url = store.library?.sourceURL(for: record) {
            do { image = try ImageRenderer.load(url) }
            catch { image = nil; store.report(error) }
        } else { image = nil }
    }

    func reload(_ updated: CaptureRecord) {
        guard updated.revision > record.revision else { return }
        if edits.reload(updated) { saveError = nil; latestExport = nil }
        else { saveError = "A newer revision was saved elsewhere. Copy or export your draft before discarding it to load the saved version." }
    }

    func append(_ annotation: Annotation) {
        guard annotation.isValid else { return }
        edits.append(annotation); save()
    }
    func undo() { edits.undo(); save() }
    func redo() { edits.redo(); save() }
    func clear() { edits.clear(); save() }

    func rename(_ title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        edits.title = name; save()
    }

    func save() {
        latestExport = nil
        let persistence = store
        do {
            try edits.save { try persistence.update($0, expectedRevision: $1) }
            if let latest = store.records.first(where: { $0.id == record.id }) {
                _ = edits.reload(latest)
            }
            saveError = nil
        } catch { saveError = error.localizedDescription }
        store.retainDraftIfNeeded(self)
    }

    func discardDraft() {
        let latest = store.records.first { $0.id == record.id } ?? record
        edits.discard(to: latest)
        saveError = nil; latestExport = nil
        store.retainDraftIfNeeded(self)
    }

    func rendered() throws -> CGImage {
        guard let image else { throw CaptureError.missingCapture }
        return try ImageRenderer.render(image, annotations: history.annotations)
    }

    func export() {
        latestExport = nil
        do { latestExport = store.export(try rendered()).first }
        catch { store.status = "Export failed · original kept"; store.report(error) }
    }
    func copy() {
        do {
            let png = try ImageRenderer.png(rendered())
            NSPasteboard.general.clearContents()
            guard NSPasteboard.general.setData(png, forType: .png) else { throw CaptureError.verificationFailed }
            store.status = "Flattened image copied"
        } catch { store.status = "Copy failed"; store.report(error) }
    }
}
