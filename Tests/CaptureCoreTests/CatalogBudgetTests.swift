import Foundation
import XCTest
@testable import CaptureCore

final class CatalogBudgetTests: XCTestCase {
    func testLargeSparseCatalogIsRejectedAndPreserved() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let catalog = root.appendingPathComponent("catalog.json")
        try Data().write(to: catalog)
        let handle = try FileHandle(forWritingTo: catalog)
        let size: UInt64 = 192 * 1024 * 1024
        try handle.truncate(atOffset: size)
        try handle.close()
        XCTAssertThrowsError(try CaptureLibrary(root: root)) {
            XCTAssertEqual($0 as? CaptureError, .unsupportedCatalog)
        }
        let actualSize = try FileManager.default.attributesOfItem(atPath: catalog.path)[.size] as? NSNumber
        XCTAssertEqual(actualSize?.uint64Value, size)
    }
}

// Made with 💛 by Sean Digital — www.seanguillermo.com
