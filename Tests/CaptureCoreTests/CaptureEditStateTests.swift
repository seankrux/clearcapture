import XCTest
@testable import CaptureCore

final class CaptureEditStateTests: XCTestCase {
    private enum Failure: Error { case unavailable }
    private let annotationID = UUID()
    private func annotation() -> Annotation {
        Annotation(id: annotationID, tool: .arrow, points: [UnitPoint(x: 0.1, y: 0.2), UnitPoint(x: 0.8, y: 0.7)])
    }
    private func record() -> CaptureRecord {
        CaptureRecord(title: "Capture", pixelWidth: 100, pixelHeight: 100)
    }

    func testFailedSaveRetainsDraftAndUndoHistory() throws {
        let original = record()
        var state = CaptureEditState(record: original)
        state.append(annotation())
        XCTAssertThrowsError(try state.save { _, _ in throw Failure.unavailable })
        XCTAssertEqual(state.record, original)
        XCTAssertEqual(state.history.annotations, [annotation()])
        XCTAssertTrue(state.hasUnsavedChanges)
        XCTAssertTrue(state.history.canUndo)
        state.undo()
        XCTAssertFalse(state.hasUnsavedChanges)
        XCTAssertTrue(state.history.canRedo)
        var writes = 0
        try state.save { candidate, _ in writes += 1; return candidate }
        XCTAssertEqual(writes, 0)
        state.redo()
        XCTAssertTrue(state.hasUnsavedChanges)
    }

    func testRetryUsesOriginalRevisionAndCommitsLatestDraft() throws {
        var state = CaptureEditState(record: record())
        state.append(annotation())
        XCTAssertThrowsError(try state.save { _, _ in throw Failure.unavailable })
        state.title = "Renamed draft"
        try state.save { candidate, expected in
            XCTAssertEqual(expected, 0)
            XCTAssertEqual(candidate.annotations, [annotation()])
            XCTAssertEqual(candidate.title, "Renamed draft")
            var saved = candidate; saved.revision = 1; return saved
        }
        XCTAssertFalse(state.hasUnsavedChanges)
        XCTAssertEqual(state.record.revision, 1)
        XCTAssertEqual(state.title, "Renamed draft")
        state.undo()
        XCTAssertTrue(state.hasUnsavedChanges)
        XCTAssertTrue(state.history.annotations.isEmpty)
    }

    func testFailedRenameRemainsUnsaved() {
        var state = CaptureEditState(record: record())
        state.title = "Attempted rename"
        XCTAssertThrowsError(try state.save { _, _ in throw Failure.unavailable })
        XCTAssertEqual(state.record.title, "Capture")
        XCTAssertEqual(state.title, "Attempted rename")
        XCTAssertTrue(state.hasUnsavedChanges)
    }

    func testExternalRevisionCannotEraseUnsavedDraft() throws {
        let original = record()
        var state = CaptureEditState(record: original)
        state.append(annotation())
        var external = original; external.revision = 1; external.title = "Other window"
        XCTAssertFalse(state.reload(external))
        XCTAssertEqual(state.record, original)
        XCTAssertEqual(state.history.annotations, [annotation()])
        XCTAssertThrowsError(try state.save { _, revision in
            XCTAssertEqual(revision, 0)
            throw CaptureError.staleRevision
        })
        state.discard(to: external)
        XCTAssertEqual(state.record, external)
        XCTAssertEqual(state.title, "Other window")
        XCTAssertFalse(state.hasUnsavedChanges)
        XCTAssertFalse(state.history.canUndo)
    }

    func testCleanStateReloadsNewerSavedRevision() {
        let original = record()
        var state = CaptureEditState(record: original)
        var external = original; external.revision = 1; external.annotations = [annotation()]
        XCTAssertTrue(state.reload(external))
        XCTAssertEqual(state.record, external)
        XCTAssertEqual(state.history.annotations, external.annotations)
        XCTAssertFalse(state.hasUnsavedChanges)
        XCTAssertTrue(state.reload(original))
        XCTAssertEqual(state.record, external)
        XCTAssertFalse(state.reload(record()))
        state.discard(to: record())
        XCTAssertEqual(state.record, external)
    }

    func testActualCatalogFailureCanBeRetriedWithoutLosingDrawing() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try CaptureLibrary(root: root)
        let original = try library.add(png: Data([1, 2, 3]), title: "Capture", width: 100, height: 100)
        let catalog = root.appendingPathComponent("catalog.json")
        let backup = root.appendingPathComponent("catalog.backup")
        try FileManager.default.moveItem(at: catalog, to: backup)
        try FileManager.default.createDirectory(at: catalog, withIntermediateDirectories: false)
        var state = CaptureEditState(record: original)
        state.append(annotation())
        XCTAssertThrowsError(try state.save { try library.update($0, expectedRevision: $1) })
        XCTAssertEqual(library.records, [original])
        XCTAssertTrue(state.hasUnsavedChanges)
        XCTAssertEqual(state.history.annotations, [annotation()])
        try FileManager.default.removeItem(at: catalog)
        try FileManager.default.moveItem(at: backup, to: catalog)
        try state.save { try library.update($0, expectedRevision: $1) }
        XCTAssertFalse(state.hasUnsavedChanges)
        XCTAssertEqual(library.records.first?.annotations, [annotation()])
        XCTAssertEqual(library.records.first?.revision, 1)
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: catalog)) as? [String: Any]
        let records = try XCTUnwrap(json?["records"] as? [[String: Any]])
        XCTAssertEqual(records.first?["revision"] as? Int, 1)
        XCTAssertEqual((records.first?["annotations"] as? [[String: Any]])?.count, 1)
    }
}
