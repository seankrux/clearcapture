import XCTest
@testable import CaptureCore

final class CaptureCoreTests: XCTestCase {
    private var folder: URL!
    private let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jvXkAAAAASUVORK5CYII=")!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }
    private func arrow() -> Annotation {
        Annotation(tool: .arrow, points: [UnitPoint(x: 0.1, y: 0.2), UnitPoint(x: 0.8, y: 0.9)])
    }

    func testLibraryReopensExactOriginalAndEdits() throws {
        var library: CaptureLibrary? = try CaptureLibrary(root: folder)
        var record = try XCTUnwrap(library).add(png: png, title: "Client A", width: 1, height: 1)
        record.annotations = [arrow()]
        let saved = try XCTUnwrap(library).update(record, expectedRevision: 0)
        library = nil
        let reopened = try CaptureLibrary(root: folder)
        XCTAssertEqual(reopened.records, [saved])
        XCTAssertEqual(try Data(contentsOf: reopened.sourceURL(for: saved)), png)
        XCTAssertEqual(saved.revision, 1)
    }

    func testStaleWindowCannotOverwriteNewerEdits() throws {
        let library = try CaptureLibrary(root: folder)
        var a = try library.add(png: png, title: "First", width: 1, height: 1)
        let stale = a
        a.annotations = [arrow()]
        _ = try library.update(a, expectedRevision: 0)
        XCTAssertThrowsError(try library.update(stale, expectedRevision: 0)) {
            XCTAssertEqual($0 as? CaptureError, .staleRevision)
        }
        XCTAssertEqual(library.records[0].annotations.count, 1)
    }

    func testEditsCannotChangeOriginalDimensions() throws {
        let library = try CaptureLibrary(root: folder)
        let record = try library.add(png: png, title: "First", width: 1, height: 1)
        let altered = CaptureRecord(id: record.id, title: record.title, createdAt: record.createdAt,
                                    pixelWidth: 2, pixelHeight: 2)
        XCTAssertThrowsError(try library.update(altered, expectedRevision: 0))
        XCTAssertEqual(try Data(contentsOf: library.sourceURL(for: record)), png)
    }

    func testCorruptCatalogIsPreservedAndNotSilentlyReset() throws {
        let url = folder.appendingPathComponent("catalog.json")
        let bytes = Data("corrupt library".utf8)
        try bytes.write(to: url)
        XCTAssertThrowsError(try CaptureLibrary(root: folder))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    func testUnknownSchemaAndDuplicateRecordsAreRejected() throws {
        var library: CaptureLibrary? = try CaptureLibrary(root: folder)
        _ = try XCTUnwrap(library).add(png: png, title: "A", width: 1, height: 1)
        library = nil
        let url = folder.appendingPathComponent("catalog.json")
        let original = try Data(contentsOf: url)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
        object["schemaVersion"] = 2
        try JSONSerialization.data(withJSONObject: object).write(to: url)
        XCTAssertThrowsError(try CaptureLibrary(root: folder))
        object["schemaVersion"] = 1
        let records = try XCTUnwrap(object["records"] as? [[String: Any]])
        object["records"] = records + records
        try JSONSerialization.data(withJSONObject: object).write(to: url)
        XCTAssertThrowsError(try CaptureLibrary(root: folder))
    }

    func testInvalidAndOverflowingDimensionsAreRejected() throws {
        let library = try CaptureLibrary(root: folder)
        for (w, h) in [(0, 1), (1, -1), (Int.max, Int.max), (32_000, 32_000)] {
            XCTAssertThrowsError(try library.add(png: png, title: "A", width: w, height: h))
        }
        XCTAssertTrue(library.records.isEmpty)
    }

    func testInvalidAnnotationsAreRejected() {
        var annotation = arrow()
        annotation.points[0].x = .nan
        XCTAssertFalse(annotation.isValid)
        annotation = arrow(); annotation.points[0].y = 2
        XCTAssertFalse(annotation.isValid)
        annotation = arrow(); annotation.width = .infinity
        XCTAssertFalse(annotation.isValid)
        annotation = arrow(); annotation.text = String(repeating: "x", count: 4097)
        XCTAssertFalse(annotation.isValid)
    }

    func testUndoRedoAndNewBranch() {
        var history = EditHistory()
        let first = arrow(), second = arrow()
        history.append(first); history.append(second)
        history.undo(); XCTAssertEqual(history.annotations, [first])
        history.redo(); XCTAssertEqual(history.annotations, [first, second])
        history.undo(); history.set([])
        XCTAssertFalse(history.canRedo)
        history.undo(); XCTAssertEqual(history.annotations, [first])
    }

    func testHistoryBoundKeepsRecentUndo() {
        var history = EditHistory()
        for _ in 0..<110 { history.append(arrow()) }
        for _ in 0..<100 { history.undo() }
        XCTAssertFalse(history.canUndo)
        XCTAssertEqual(history.annotations.count, 10)
    }

    func testSearchIncludesTitleAndAuthoredLabels() {
        let record = CaptureRecord(title: "Client ALPHA", pixelWidth: 1, pixelHeight: 1,
            annotations: [Annotation(tool: .text, points: [UnitPoint(x: 0, y: 0)], text: "Invoice 42")])
        XCTAssertTrue(record.matches("alpha")); XCTAssertTrue(record.matches("invoice"))
        XCTAssertTrue(record.matches("")); XCTAssertFalse(record.matches("missing"))
    }

    func testLegacyHiddenDrawingLabelsAreNotSearchable() {
        let hidden = Annotation(tool: .arrow,
            points: [UnitPoint(x: 0.1, y: 0.1), UnitPoint(x: 0.9, y: 0.9)], text: "Invisible label")
        let record = CaptureRecord(title: "Geometry", pixelWidth: 10, pixelHeight: 10, annotations: [hidden])
        XCTAssertFalse(record.matches("Invisible"))
        XCTAssertTrue(record.matches("geometry"))
    }

    func testEmptyTextDoesNotCommitButLegacyEmptyTextRemainsReadable() {
        for text in ["", " \n\t"] {
            let annotation = Annotation(tool: .text, points: [UnitPoint(x: 0.5, y: 0.5)], text: text)
            XCTAssertTrue(annotation.isValid)
            XCTAssertFalse(annotation.canCommitGesture)
        }
        XCTAssertTrue(Annotation(tool: .text, points: [UnitPoint(x: 0.5, y: 0.5)], text: "Visible").canCommitGesture)
    }

    func testVerifiedWriterReopensExactBytesAndCleansStaging() throws {
        let url = try VerifiedFileWriter.write(png, to: folder, filename: "export.png")
        XCTAssertEqual(try Data(contentsOf: url), png)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["export.png"])
    }

    func testWriterNeverOverwritesExistingOutput() throws {
        let url = try VerifiedFileWriter.write(png, to: folder, filename: "export.png")
        XCTAssertThrowsError(try VerifiedFileWriter.write(Data([1, 2, 3]), to: folder, filename: "export.png"))
        XCTAssertEqual(try Data(contentsOf: url), png)
    }

    func testWriterRejectsPathsEmptyDataAndMissingDestination() {
        for filename in ["../escape.png", "/escape.png", "..", ".", "sub\\file.png"] {
            XCTAssertThrowsError(try VerifiedFileWriter.write(png, to: folder, filename: filename))
        }
        XCTAssertThrowsError(try VerifiedFileWriter.write(Data(), to: folder, filename: "empty.png"))
        XCTAssertThrowsError(try VerifiedFileWriter.write(png, to: folder.appendingPathComponent("missing"), filename: "a.png"))
    }

    func testCatalogFailureDoesNotDiscardSavedOriginalOrPublishRecord() throws {
        let library = try CaptureLibrary(root: folder)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("catalog.json"), withIntermediateDirectories: false)
        XCTAssertThrowsError(try library.add(png: png, title: "A", width: 1, height: 1))
        XCTAssertTrue(library.records.isEmpty)
        let originals = try FileManager.default.contentsOfDirectory(at: library.originals, includingPropertiesForKeys: nil)
        XCTAssertEqual(originals.count, 1)
        XCTAssertEqual(try Data(contentsOf: originals[0]), png)
    }

    func testSecondRepositoryCannotMutateAnOpenLibrary() throws {
        let library = try CaptureLibrary(root: folder)
        _ = try library.add(png: png, title: "A", width: 1, height: 1)
        XCTAssertThrowsError(try CaptureLibrary(root: folder)) {
            XCTAssertEqual($0 as? CaptureError, .libraryInUse)
        }
        XCTAssertEqual(library.records.count, 1)
    }

    func testFailedCatalogOpenReleasesItsLease() throws {
        let url = folder.appendingPathComponent("catalog.json")
        try Data("invalid".utf8).write(to: url)
        XCTAssertThrowsError(try CaptureLibrary(root: folder))
        try FileManager.default.removeItem(at: url)
        let reopened = try CaptureLibrary(root: folder)
        XCTAssertTrue(reopened.records.isEmpty)
    }
}
