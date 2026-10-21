import Foundation

/// Keeps attempted edits separate from the last verified catalog commit.
public struct CaptureEditState: Sendable {
    public private(set) var record: CaptureRecord
    public private(set) var history: EditHistory
    public var title: String

    public init(record: CaptureRecord) {
        self.record = record
        history = EditHistory(record.annotations)
        title = record.title
    }

    public var hasUnsavedChanges: Bool {
        history.annotations != record.annotations || title != record.title
    }

    public mutating func append(_ annotation: Annotation) {
        guard annotation.isValid else { return }
        history.append(annotation)
    }

    public mutating func undo() { history.undo() }
    public mutating func redo() { history.redo() }
    public mutating func clear() { history.set([]) }

    public mutating func save(using persist: (CaptureRecord, Int) throws -> CaptureRecord) throws {
        guard hasUnsavedChanges else { return }
        var candidate = record
        candidate.annotations = history.annotations
        candidate.title = title
        record = try persist(candidate, record.revision)
    }

    /// Refuse to replace a local draft with another window's newer revision.
    @discardableResult
    public mutating func reload(_ updated: CaptureRecord) -> Bool {
        guard updated.id == record.id else { return false }
        guard updated.revision > record.revision else { return true }
        guard !hasUnsavedChanges else { return false }
        discard(to: updated)
        return true
    }

    public mutating func discard(to updated: CaptureRecord) {
        guard updated.id == record.id else { return }
        record = updated
        history = EditHistory(updated.annotations)
        title = updated.title
    }
}
