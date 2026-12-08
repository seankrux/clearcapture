import XCTest
@testable import CaptureCore

final class ExportNamingTests: XCTestCase {
    func testTitleBecomesReadableFilename() {
        XCTAssertEqual(ExportNaming.filename(for: "Capture Oct 21, 2026 at 9:54 AM"), "Capture Oct 21, 2026 at 9 54 AM.png")
        XCTAssertEqual(ExportNaming.filename(for: "Design review", attempt: 2), "Design review 3.png")
    }

    func testUnsafeCharactersAndEmptyTitlesAreNormalized() {
        XCTAssertEqual(ExportNaming.filename(for: "../a/b\\c\n\td"), "a b c d.png")
        XCTAssertEqual(ExportNaming.filename(for: "  ...  "), "ClearCapture.png")
        XCTAssertEqual(ExportNaming.filename(for: ""), "ClearCapture.png")
    }

    func testLongTitlesStayWithinFilenameLimit() {
        let name = ExportNaming.filename(for: String(repeating: "é", count: 500), attempt: 999)
        XCTAssertLessThanOrEqual(name.utf8.count, 255)
        XCTAssertTrue(name.hasSuffix(" 1000.png"))
    }
}
