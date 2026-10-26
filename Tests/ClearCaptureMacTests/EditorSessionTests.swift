import XCTest
import AppKit
import CaptureCore
@testable import ClearCapture

final class EditorSessionTests: XCTestCase {
    func testMissingOriginalClearsStaleExportAndReportsTerminalFailureStatuses() async throws {
        try await MainActor.run {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            let store = AppStore(libraryRoot: root)
            let library = try XCTUnwrap(store.library)
            let record = try library.add(png: fixturePNG(), title: "Fixture", width: 1, height: 1)
            try FileManager.default.removeItem(at: library.sourceURL(for: record))
            let session = store.editor(for: record)
            XCTAssertNil(session.image)
            session.latestExport = root.appendingPathComponent("earlier-export.png")
            store.status = "Export saved and checked"
            store.errorMessage = nil
            session.export()
            XCTAssertNil(session.latestExport)
            XCTAssertEqual(store.status, "Export failed · original kept")
            XCTAssertNotNil(store.errorMessage)
            store.errorMessage = nil
            store.status = "Flattened image copied"
            session.copy()
            XCTAssertEqual(store.status, "Copy failed")
            XCTAssertNotNil(store.errorMessage)
            XCTAssertEqual(library.records.count, 1)
        }
    }

    func testUnsavedSessionSurvivesSelectionAndCanRetry() async throws {
        try await MainActor.run {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            let store = AppStore(libraryRoot: root)
            let library = try XCTUnwrap(store.library)
            let record = try library.add(png: fixturePNG(), title: "Fixture", width: 1, height: 1)
            let catalog = root.appendingPathComponent("catalog.json")
            let backup = root.appendingPathComponent("catalog.backup")
            try FileManager.default.moveItem(at: catalog, to: backup)
            try FileManager.default.createDirectory(at: catalog, withIntermediateDirectories: false)
            weak var retained: EditorSession?
            do {
                let session = store.editor(for: record)
                retained = session
                session.append(Annotation(tool: .redact, points: [UnitPoint(x: 0, y: 0), UnitPoint(x: 1, y: 1)]))
                XCTAssertTrue(session.hasUnsavedChanges)
                XCTAssertNotNil(session.saveError)
                XCTAssertEqual(store.unsavedCaptureCount, 1)
                XCTAssertEqual(try session.rendered().width, 1)
            }
            let reopened = store.editor(for: record)
            XCTAssertTrue(reopened === retained)
            XCTAssertEqual(reopened.history.annotations.count, 1)
            try FileManager.default.removeItem(at: catalog)
            try FileManager.default.moveItem(at: backup, to: catalog)
            reopened.save()
            XCTAssertFalse(reopened.hasUnsavedChanges)
            XCTAssertNil(reopened.saveError)
            XCTAssertEqual(store.unsavedCaptureCount, 0)
            XCTAssertEqual(library.records.first?.annotations.count, 1)
            XCTAssertEqual(store.status, "Edits saved locally")
        }
    }

    func testChangedEditsReplaceOutputStatusButNoOpsPreserveIt() async throws {
        try await MainActor.run {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            let store = AppStore(libraryRoot: root)
            let library = try XCTUnwrap(store.library)
            let record = try library.add(png: fixturePNG(), title: "Fixture", width: 1, height: 1)
            let session = store.editor(for: record)
            let previous = root.appendingPathComponent("earlier-export.png")
            session.latestExport = previous
            store.status = "Export saved and checked"
            session.undo()
            session.redo()
            session.clear()
            session.rename(" Fixture ")
            session.append(Annotation(tool: .redact, points: [UnitPoint(x: 0, y: 0), UnitPoint(x: 0, y: 1)]))
            XCTAssertEqual(session.latestExport, previous)
            XCTAssertEqual(store.status, "Export saved and checked")
            XCTAssertEqual(session.record.revision, record.revision)
            session.append(Annotation(tool: .arrow, points: [UnitPoint(x: 0, y: 0), UnitPoint(x: 0, y: 1)]))
            XCTAssertNil(session.latestExport)
            XCTAssertEqual(store.status, "Edits saved locally")
            XCTAssertEqual(session.history.annotations.count, 1)
            let actions: [@MainActor () -> Void] = [session.undo, session.redo, session.clear, { session.rename("Renamed") }]
            for action in actions {
                store.status = "Flattened image copied"
                session.latestExport = previous
                action()
                XCTAssertEqual(store.status, "Edits saved locally")
                XCTAssertNil(session.latestExport)
            }
        }
    }

    func testUndoToSavedContentClearsFailureWithoutLosingRedo() async throws {
        try await MainActor.run {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            let store = AppStore(libraryRoot: root)
            let library = try XCTUnwrap(store.library)
            let record = try library.add(png: fixturePNG(), title: "Fixture", width: 1, height: 1)
            let session = store.editor(for: record)
            try FileManager.default.removeItem(at: root.appendingPathComponent("catalog.json"))
            try FileManager.default.createDirectory(at: root.appendingPathComponent("catalog.json"), withIntermediateDirectories: false)
            store.status = "Flattened image copied"
            session.append(Annotation(tool: .pen, points: [UnitPoint(x: 0, y: 0), UnitPoint(x: 1, y: 1)]))
            XCTAssertEqual(store.status, "Edits not saved · draft kept")
            XCTAssertNotNil(session.saveError)
            XCTAssertEqual(store.unsavedCaptureCount, 1)
            session.undo()
            XCTAssertFalse(session.hasUnsavedChanges)
            XCTAssertNil(session.saveError)
            XCTAssertEqual(store.status, "Edits saved locally")
            XCTAssertEqual(store.unsavedCaptureCount, 0)
            XCTAssertTrue(session.history.canRedo)
            session.redo()
            XCTAssertTrue(session.hasUnsavedChanges)
            XCTAssertNotNil(session.saveError)
            XCTAssertEqual(store.unsavedCaptureCount, 1)
        }
    }

    func testRetryOriginalPreservesFailedDraftAndHistoryInTheSameSession() async throws {
        try await MainActor.run {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            let store = AppStore(libraryRoot: root)
            let library = try XCTUnwrap(store.library)
            let png = try fixturePNG()
            let record = try library.add(png: png, title: "Fixture", width: 1, height: 1)
            let original = library.sourceURL(for: record)
            try FileManager.default.removeItem(at: original)
            let session = store.editor(for: record)
            XCTAssertNil(session.image)
            try FileManager.default.removeItem(at: root.appendingPathComponent("catalog.json"))
            try FileManager.default.createDirectory(at: root.appendingPathComponent("catalog.json"), withIntermediateDirectories: false)
            session.rename("Draft title")
            session.append(Annotation(tool: .rectangle, points: [UnitPoint(x: 0, y: 0), UnitPoint(x: 1, y: 1)]))
            session.append(Annotation(tool: .arrow, points: [UnitPoint(x: 0, y: 0), UnitPoint(x: 0, y: 1)]))
            session.undo()
            XCTAssertTrue(session.history.canRedo)
            session.tool = .pen
            let saveError = try XCTUnwrap(session.saveError)
            try Data("corrupt image".utf8).write(to: original)
            session.retryOriginal()
            XCTAssertNil(session.image)
            XCTAssertEqual(store.status, "Original unavailable · library entry kept")
            XCTAssertEqual(session.saveError, saveError)
            XCTAssertTrue(session.history.canRedo)
            try png.write(to: original)
            session.latestExport = root.appendingPathComponent("earlier-export.png")
            session.retryOriginal()
            XCTAssertNotNil(session.image)
            XCTAssertNil(session.latestExport)
            XCTAssertTrue(store.editor(for: record) === session)
            XCTAssertEqual(session.title, "Draft title")
            XCTAssertEqual(session.tool, .pen)
            XCTAssertEqual(session.record.revision, record.revision)
            XCTAssertEqual(session.saveError, saveError)
            XCTAssertTrue(session.hasUnsavedChanges)
            XCTAssertEqual(store.unsavedCaptureCount, 1)
            XCTAssertEqual(session.history.annotations.count, 1)
            XCTAssertTrue(session.history.canUndo)
            XCTAssertTrue(session.history.canRedo)
            XCTAssertEqual(try session.rendered().width, 1)
            session.undo()
            XCTAssertTrue(session.history.canRedo)
        }
    }

    func testDiscardRestoresSavedRecordAndReleasesDraftRetention() async throws {
        try await MainActor.run {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            let store = AppStore(libraryRoot: root)
            let library = try XCTUnwrap(store.library)
            let record = try library.add(png: fixturePNG(), title: "Fixture", width: 1, height: 1)
            try FileManager.default.removeItem(at: root.appendingPathComponent("catalog.json"))
            try FileManager.default.createDirectory(at: root.appendingPathComponent("catalog.json"), withIntermediateDirectories: false)
            weak var retained: EditorSession?
            do {
                let session = store.editor(for: record)
                retained = session
                session.rename("Unsaved name")
                XCTAssertTrue(session.hasUnsavedChanges)
                session.discardDraft()
                XCTAssertFalse(session.hasUnsavedChanges)
                XCTAssertEqual(session.title, "Fixture")
                XCTAssertEqual(store.unsavedCaptureCount, 0)
                XCTAssertEqual(store.status, "Saved version restored")
            }
            XCTAssertNil(retained)
        }
    }

    private func fixturePNG() throws -> Data {
        let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
            bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        return try ImageRenderer.png(XCTUnwrap(context.makeImage()))
    }
}
