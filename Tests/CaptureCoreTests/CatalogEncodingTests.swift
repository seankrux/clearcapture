import XCTest
@testable import CaptureCore

final class CatalogEncodingTests: XCTestCase {
    private struct Catalog: Codable { var schemaVersion = 1; var records: [CaptureRecord] }

    func testAggregatePointBudgetRejectsBeforeReplacingCatalog() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try CaptureLibrary(root: root)
        let saved = try library.add(png: Data([1]), title: "Original", width: 1, height: 1)
        let before = try Data(contentsOf: root.appendingPathComponent("catalog.json"))
        let points = Array(repeating: UnitPoint(x: 0.25, y: 0.75), count: 20_000)
        var attempted = saved
        attempted.annotations = (0..<40).map { _ in Annotation(tool: .pen, points: points) }
        XCTAssertTrue(attempted.isValid)
        XCTAssertThrowsError(try library.update(attempted, expectedRevision: 0)) {
            XCTAssertEqual($0 as? CaptureError, .invalidData)
        }
        XCTAssertEqual(library.records, [saved])
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("catalog.json")), before)
    }

    func testTextAndRecordBudgetsAreAggregate() {
        let annotation = Annotation(tool: .text, points: [UnitPoint(x: 0.5, y: 0.5)],
                                    text: String(repeating: "\u{0000}", count: 4096))
        let record = CaptureRecord(title: "Notes", pixelWidth: 1, pixelHeight: 1,
                                   annotations: Array(repeating: annotation, count: 1500))
        XCTAssertTrue(record.isValid)
        XCTAssertThrowsError(try CatalogEncodingBudget.validate([record]))
        let empty = CaptureRecord(title: "", pixelWidth: 1, pixelHeight: 1)
        XCTAssertThrowsError(try CatalogEncodingBudget.validate(Array(repeating: empty, count: 300_000)))
    }

    func testCompactCatalogReopensAndKeepsEscapedUnicodeText() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let text = "Quote \" slash / backslash \\ newline\n null\u{0000} 漢字 😀 \u{2028}\u{2029}"
        var saved: CaptureRecord
        do {
            let library = try CaptureLibrary(root: root)
            var draft = try library.add(png: Data([1, 2]), title: text, width: 1, height: 1)
            draft.annotations = [Annotation(tool: .text, points: [UnitPoint(x: .leastNonzeroMagnitude, y: 1)], text: text)]
            saved = try library.update(draft, expectedRevision: 0)
        }
        let data = try Data(contentsOf: root.appendingPathComponent("catalog.json"))
        XCTAssertFalse(data.contains(0x0A))
        let pretty = JSONEncoder(); pretty.outputFormatting = [.prettyPrinted, .sortedKeys]
        XCTAssertLessThan(data.count, try pretty.encode(Catalog(records: [saved])).count)
        let reopened = try CaptureLibrary(root: root)
        XCTAssertEqual(reopened.records, [saved])
        XCTAssertEqual(reopened.records.first?.annotations.first?.text, text)
    }

    func testLegacyPrettyCatalogIsReadableAndPreservedUntilWrite() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let saved = CaptureRecord(title: "Legacy", pixelWidth: 10, pixelHeight: 20)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let original = try encoder.encode(Catalog(records: [saved]))
        let catalog = root.appendingPathComponent("catalog.json")
        try original.write(to: catalog)
        let library = try CaptureLibrary(root: root)
        XCTAssertEqual(library.records, [saved])
        XCTAssertEqual(try Data(contentsOf: catalog), original)
        var draft = saved; draft.title = "Edited"
        let updated = try library.update(draft, expectedRevision: 0)
        let decoded = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: catalog))
        XCTAssertEqual(decoded.records, [updated])
    }

    func testLegacyUnicodeLibraryRemainsEditable() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let title = String(repeating: "漢", count: 1365)
        let records = (0..<1400).map { _ in CaptureRecord(title: title, pixelWidth: 1, pixelHeight: 1) }
        XCTAssertTrue(records.allSatisfy(\.isValid))
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let original = try encoder.encode(Catalog(records: records))
        XCTAssertLessThan(original.count, 8 * 1024 * 1024)
        let catalog = root.appendingPathComponent("catalog.json")
        try original.write(to: catalog)
        let library = try CaptureLibrary(root: root)
        var edited = records[0]; edited.title = "Renamed"
        let updated = try library.update(edited, expectedRevision: 0)
        XCTAssertEqual(updated.title, "Renamed")
        let reopened = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: catalog))
        XCTAssertEqual(reopened.records.count, records.count)
        XCTAssertEqual(reopened.records[0], updated)
        XCTAssertEqual(Array(reopened.records.dropFirst()), Array(records.dropFirst()))
    }

    func testMissingCatalogWithOriginalsRefusesEmptyLibraryAndPreservesFiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        var originalURL: URL
        do {
            let library = try CaptureLibrary(root: root)
            let saved = try library.add(png: Data([1, 2, 3]), title: "Kept", width: 1, height: 1)
            originalURL = library.sourceURL(for: saved)
        }
        try FileManager.default.removeItem(at: root.appendingPathComponent("catalog.json"))
        XCTAssertThrowsError(try CaptureLibrary(root: root)) {
            XCTAssertEqual($0 as? CaptureError, .unsupportedCatalog)
        }
        XCTAssertEqual(try Data(contentsOf: originalURL), Data([1, 2, 3]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("catalog.json").path))
    }

    func testFinderMetadataDoesNotBlockNewLibrary() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let originals = root.appendingPathComponent("Originals")
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try Data([0]).write(to: originals.appendingPathComponent(".DS_Store"))
        let library = try CaptureLibrary(root: root)
        XCTAssertTrue(library.records.isEmpty)
        XCTAssertNoThrow(try library.add(png: Data([1]), title: "New", width: 1, height: 1))
    }
}
