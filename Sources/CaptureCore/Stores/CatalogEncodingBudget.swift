import Foundation

enum CatalogEncodingBudget {
    static let maximumBytes = 32 * 1024 * 1024

    /// Conservative bounds for this schema's compact JSON, including numbers,
    /// keys, UUIDs and worst-case string escaping. Check before JSONEncoder allocates.
    static func validate(_ records: [CaptureRecord]) throws {
        var remaining = maximumBytes
        func consume(_ count: Int, bytesEach: Int = 1) throws {
            guard count >= 0, count <= remaining / bytesEach else { throw CaptureError.invalidData }
            remaining -= count * bytesEach
        }
        func consumeString(_ text: String) throws {
            for byte in text.utf8 {
                let bytes = byte < 0x20 || byte >= 0x80 ? 6 : byte == 0x22 || byte == 0x5C ? 2 : 1
                try consume(bytes)
            }
        }
        try consume(128)
        try consume(records.count, bytesEach: 512)
        for record in records {
            try consumeString(record.title)
            try consume(record.annotations.count, bytesEach: 256)
            for annotation in record.annotations {
                try consume(annotation.points.count, bytesEach: 80)
                try consumeString(annotation.text)
            }
        }
    }
}
