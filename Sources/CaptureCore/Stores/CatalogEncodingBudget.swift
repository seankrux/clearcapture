import Foundation

enum CatalogEncodingBudget {
    static let maximumBytes = 32 * 1024 * 1024

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    /// Encode only bounded metadata, then reserve a conservative 64 bytes per
    /// normalized point. Never materialize the full catalog to check its budget.
    static func validate(_ records: [CaptureRecord]) throws {
        // Even an empty schema-v1 record needs more than 128 encoded bytes.
        guard records.count <= maximumBytes / 128 else { throw CaptureError.invalidData }
        var remaining = maximumBytes
        func consume(_ count: Int, bytesEach: Int = 1) throws {
            guard count >= 0, count <= remaining / bytesEach else { throw CaptureError.invalidData }
            remaining -= count * bytesEach
        }
        let encoder = makeEncoder()
        try consume(64)
        for record in records {
            var recordHeader = record; recordHeader.annotations = []
            try consume((try encoder.encode(recordHeader)).count + 1)
            for annotation in record.annotations {
                var annotationHeader = annotation; annotationHeader.points = []
                try consume((try encoder.encode(annotationHeader)).count + 1)
                try consume(annotation.points.count, bytesEach: 64)
            }
        }
    }
}
