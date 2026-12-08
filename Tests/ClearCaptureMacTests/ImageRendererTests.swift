import XCTest
import AppKit
import ImageIO
import CaptureCore
@testable import ClearCapture

final class ImageRendererTests: XCTestCase {
    private func redImage() throws -> CGImage {
        let bytes = Data(Array(repeating: [UInt8(255), 0, 0, 255], count: 64).flatMap { $0 })
        let provider = try XCTUnwrap(CGDataProvider(data: bytes as CFData))
        return try XCTUnwrap(CGImage(width: 8, height: 8, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: 32, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }
    func testFlattenedPNGReopensAtOriginalPixelDimensions() throws {
        let source = try redImage()
        let image = try ImageRenderer.render(source, annotations: [])
        let png = try ImageRenderer.png(image)
        let decoded = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
        let reopened = try XCTUnwrap(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
        XCTAssertEqual(reopened.width, 8); XCTAssertEqual(reopened.height, 8)
    }
    func testOpaqueRedactionOverwritesUnderlyingPixels() throws {
        let annotation = Annotation(tool: .redact,
            points: [CaptureCore.UnitPoint(x: 0, y: 0), CaptureCore.UnitPoint(x: 1, y: 1)])
        let image = try ImageRenderer.render(redImage(), annotations: [annotation])
        let bytes = try XCTUnwrap(image.dataProvider?.data) as Data
        for offset in stride(from: 0, to: bytes.count, by: 4) {
            XCTAssertEqual(bytes[offset], 0); XCTAssertEqual(bytes[offset + 1], 0)
            XCTAssertEqual(bytes[offset + 2], 0); XCTAssertEqual(bytes[offset + 3], 255)
        }
    }
    func testWideGamutCaptureKeepsItsColorSpace() throws {
        let p3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let context = try XCTUnwrap(CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
            space: p3, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let source = try XCTUnwrap(context.makeImage())
        let rendered = try ImageRenderer.render(source, annotations: [])
        XCTAssertEqual(rendered.colorSpace?.name, CGColorSpace.displayP3)
    }

    func testPenRetainsIntermediatePointsWhenRendering() throws {
        let annotation = Annotation(tool: .pen, points: [
            CaptureCore.UnitPoint(x: 0.1, y: 0.1), CaptureCore.UnitPoint(x: 0.9, y: 0.5),
            CaptureCore.UnitPoint(x: 0.1, y: 0.9)
        ], color: .black, width: 1)
        let image = try ImageRenderer.render(redImage(), annotations: [annotation])
        let bytes = try XCTUnwrap(image.dataProvider?.data) as Data
        var changed = 0
        var unchanged = 0
        var rightHandStroke = false
        for y in 0..<image.height {
            for x in 0..<image.width {
                let offset = y * image.bytesPerRow + x * 4
                if bytes[offset] < 255 {
                    changed += 1
                    if x >= 6 { rightHandStroke = true }
                } else { unchanged += 1 }
                XCTAssertEqual(bytes[offset + 3], 255)
            }
        }
        XCTAssertGreaterThan(changed, 0)
        XCTAssertGreaterThan(unchanged, 0)
        XCTAssertTrue(rightHandStroke, "The path must visit its intermediate point on the right")
    }
}
