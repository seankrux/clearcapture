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
    private(set) var image: CGImage?
    unowned let store: AppStore
    var tool = AnnotationTool.arrow
    var color = InkColor.red
    var strokeWidth = 6.0
    var labelText = "Label"
    var latestExport: URL?

    init(record: CaptureRecord, store: AppStore) {
        edits = CaptureEditState(record: record); self.store = store
        image = nil
        do { image = try loadOriginal() }
        catch { store.report(error) }
    }

    func reload(_ updated: CaptureRecord) {
        guard updated.revision > record.revision else { return }
        if edits.reload(updated) { saveError = nil; latestExport = nil }
        else { saveError = "A newer revision was saved elsewhere. Copy or export your draft before discarding it to load the saved version." }
    }

    func append(_ annotation: Annotation) {
        guard annotation.canCommitGesture else { return }
        mutate { $0.append(annotation) }
    }
    func undo() { mutate { $0.undo() } }
    func redo() { mutate { $0.redo() } }
    func clear() { mutate { $0.clear() } }

    func rename(_ title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        mutate { $0.title = name }
    }

    private func mutate(_ change: (inout CaptureEditState) -> Void) {
        let title = edits.title
        let annotations = edits.history.annotations
        change(&edits)
        guard edits.title != title || edits.history.annotations != annotations else { return }
        save()
    }

    func save() {
        latestExport = nil
        let persistence = store
        do {
            try edits.save { try persistence.update($0, expectedRevision: $1) }
            saveError = nil
            store.status = "Edits saved locally"
        } catch {
            saveError = error.localizedDescription
            store.status = "Edits not saved · draft kept"
        }
        store.retainDraftIfNeeded(self)
    }

    func retryOriginal() {
        do {
            image = try loadOriginal()
            latestExport = nil
            store.status = hasUnsavedChanges ? "Original reloaded · draft kept" : "Original reloaded"
        } catch {
            store.status = "Original unavailable · library entry kept"
            store.report(error)
        }
    }

    private func loadOriginal() throws -> CGImage {
        guard let url = store.library?.sourceURL(for: record) else { throw CaptureError.missingCapture }
        return try ImageRenderer.load(url)
    }

    func discardDraft() {
        let latest = store.records.first { $0.id == record.id } ?? record
        edits.discard(to: latest)
        saveError = nil; latestExport = nil
        store.status = "Saved version restored"
        store.retainDraftIfNeeded(self)
    }

    func rendered() throws -> CGImage {
        guard let image else { throw CaptureError.missingCapture }
        return try ImageRenderer.render(image, annotations: history.annotations)
    }

    func export() {
        latestExport = nil
        do { latestExport = store.export(try rendered(), title: title).first }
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
