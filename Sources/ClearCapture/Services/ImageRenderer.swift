import AppKit
import ImageIO
import UniformTypeIdentifiers
import CaptureCore

enum ImageRenderer {
    static func load(_ url: URL) throws -> CGImage {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= 256 * 1024 * 1024,
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 32_000, height <= 32_000,
              width <= 32_000_000 / height,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(width, height)
              ] as CFDictionary) else { throw CaptureError.invalidData }
        return image
    }

    static func png(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw CaptureError.invalidData
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CaptureError.invalidData }
        return data as Data
    }

    static func render(_ image: CGImage, annotations: [Annotation]) throws -> CGImage {
        // Keep wide-gamut (e.g. Display P3) captures in their own color space.
        let space = image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil }
            ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: image.width, height: image.height,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
            throw CaptureError.invalidData
        }
        draw(image, annotations: annotations, in: context)
        guard let result = context.makeImage() else { throw CaptureError.invalidData }
        return result
    }

    // One drawing path is shared by the editor canvas and flattened exports.
    static func draw(_ image: CGImage, annotations: [Annotation], in context: CGContext) {
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        drawAnnotations(annotations, width: CGFloat(image.width), height: CGFloat(image.height), in: context)
    }

    static func drawAnnotations(_ annotations: [Annotation], width: CGFloat, height: CGFloat, in context: CGContext) {
        for annotation in annotations where annotation.isValid {
            let points = annotation.points.lazy.map { CGPoint(x: CGFloat($0.x) * width, y: CGFloat(1 - $0.y) * height) }
            guard let first = points.first, let last = points.last else { continue }
            let rgb = annotation.color.rgb
            let color = NSColor(srgbRed: CGFloat(rgb.0), green: CGFloat(rgb.1), blue: CGFloat(rgb.2), alpha: 1)
            context.saveGState()
            context.setStrokeColor(color.cgColor); context.setFillColor(color.cgColor)
            context.setLineWidth(CGFloat(annotation.width)); context.setLineCap(.round); context.setLineJoin(.round)
            let rect = CGRect(x: min(first.x, last.x), y: min(first.y, last.y),
                              width: abs(first.x - last.x), height: abs(first.y - last.y))
            switch annotation.tool {
            case .redact:
                context.setShouldAntialias(false)
                context.setFillColor(NSColor.black.cgColor)
                context.fill(rect.integral)
            case .rectangle:
                context.stroke(rect)
            case .pen:
                context.beginPath(); context.move(to: first)
                for point in points.dropFirst() { context.addLine(to: point) }
                context.strokePath()
            case .arrow:
                context.beginPath(); context.move(to: first); context.addLine(to: last); context.strokePath()
                let angle = atan2(last.y - first.y, last.x - first.x)
                let length = CGFloat(max(annotation.width * 3.5, 12))
                context.beginPath(); context.move(to: last)
                context.addLine(to: CGPoint(x: last.x - length * cos(angle - .pi / 6), y: last.y - length * sin(angle - .pi / 6)))
                context.move(to: last)
                context.addLine(to: CGPoint(x: last.x - length * cos(angle + .pi / 6), y: last.y - length * sin(angle + .pi / 6)))
                context.strokePath()
            case .text:
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                let font = NSFont.systemFont(ofSize: CGFloat(max(18, annotation.width * 4)), weight: .semibold)
                (annotation.text as NSString).draw(at: CGPoint(x: first.x, y: first.y - font.pointSize),
                    withAttributes: [.font: font, .foregroundColor: color])
                NSGraphicsContext.restoreGraphicsState()
            }
            context.restoreGState()
        }
    }
}
