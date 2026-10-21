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
