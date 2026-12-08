import XCTest
import AppKit
import CaptureCore
@testable import ClearCapture

final class ExportTests: XCTestCase {
    func testRepeatedExportsUseTitleAndNeverOverwrite() async throws {
        try await MainActor.run {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            let defaults = UserDefaults.standard
            let savedMode = defaults.object(forKey: "storageMode")
            let savedBookmark = defaults.object(forKey: "destination.local")
            defaults.removeObject(forKey: "storageMode"); defaults.removeObject(forKey: "destination.local")
            defer {
                defaults.set(savedMode, forKey: "storageMode"); defaults.set(savedBookmark, forKey: "destination.local")
            }
            let store = AppStore(libraryRoot: root)
            let library = try XCTUnwrap(store.library)
            let context = try XCTUnwrap(CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            let image = try XCTUnwrap(context.makeImage())
            let first = try XCTUnwrap(store.export(image, title: "Bug: login").first)
            let second = try XCTUnwrap(store.export(image, title: "Bug: login").first)
            XCTAssertEqual(first.lastPathComponent, "Bug login.png")
            XCTAssertEqual(second.lastPathComponent, "Bug login 2.png")
            XCTAssertEqual(first.deletingLastPathComponent().standardizedFileURL, library.exports.standardizedFileURL)
            XCTAssertNil(store.errorMessage)
        }
    }
}
