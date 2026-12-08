import XCTest
import AppKit
import CaptureCore
@testable import ClearCapture

final class CanvasClippingTests: XCTestCase {
    @MainActor
    func testTextAnnotationIsClippedToCanvasBounds() throws {
        let canvasSide = 60
        let inset = 30
        let imageSide = canvasSide + inset * 2
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: imageSide, pixelsHigh: imageSide,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let view = AnnotationView(frame: NSRect(x: 0, y: 0, width: canvasSide, height: canvasSide))
        view.imageSize = CGSize(width: canvasSide, height: canvasSide)
        view.annotations = [Annotation(tool: .text,
                                       points: [CaptureCore.UnitPoint(x: 0.5, y: 0.5)],
                                       width: 8,
                                       text: "A very long annotation that extends beyond the canvas")]

        NSGraphicsContext.saveGraphicsState()
        let graphics = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
        NSGraphicsContext.current = graphics
        graphics.cgContext.translateBy(x: CGFloat(inset), y: CGFloat(inset))
        view.draw(NSRect(x: 0, y: 0, width: canvasSide, height: canvasSide))
        NSGraphicsContext.restoreGraphicsState()

        let bytes = try XCTUnwrap(bitmap.bitmapData)
        var insideRed = 0
        var outsideRed = 0
        for y in 0..<imageSide {
            for x in 0..<imageSide {
                let offset = y * bitmap.bytesPerRow + x * 4
                let red = bytes[offset]
                let green = bytes[offset + 1]
                let blue = bytes[offset + 2]
                let alpha = bytes[offset + 3]
                guard alpha > 0, red > 100, green < 120, blue < 120 else { continue }
                if (inset..<(inset + canvasSide)).contains(x), (inset..<(inset + canvasSide)).contains(y) {
                    insideRed += 1
                } else {
                    outsideRed += 1
                }
            }
        }
        XCTAssertGreaterThan(insideRed, 0, "The text should render inside the canvas")
        XCTAssertEqual(outsideRed, 0, "No text pixels may escape the canvas bounds")
    }
}
