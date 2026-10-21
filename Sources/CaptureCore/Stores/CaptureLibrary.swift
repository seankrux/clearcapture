import Foundation

/// Call from one serialized owner. The app owns this repository on MainActor.
public final class CaptureLibrary {
    private struct Catalog: Codable { var schemaVersion = 1; var records: [CaptureRecord] }
    public let root: URL
    private let lease: LibraryLease
    public var originals: URL { root.appendingPathComponent("Originals", isDirectory: true) }
    public var exports: URL { root.appendingPathComponent("Exports", isDirectory: true) }
    private var catalogURL: URL { root.appendingPathComponent("catalog.json") }
    public private(set) var records: [CaptureRecord] = []

    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        lease = try LibraryLease(root: root)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: catalogURL.path) {
            do {
                let data = try Self.readCatalog(at: catalogURL)
                let catalog = try JSONDecoder().decode(Catalog.self, from: data)
                guard catalog.schemaVersion == 1, catalog.records.allSatisfy(\.isValid),
                      Set(catalog.records.map(\.id)).count == catalog.records.count else { throw CaptureError.unsupportedCatalog }
                records = catalog.records
            } catch { throw CaptureError.unsupportedCatalog }
        } else {
            let files = try FileManager.default.contentsOfDirectory(at: originals, includingPropertiesForKeys: nil)
            guard files.allSatisfy({ $0.lastPathComponent == ".DS_Store" }) else { throw CaptureError.unsupportedCatalog }
        }
    }

    public func sourceURL(for record: CaptureRecord) -> URL {
        originals.appendingPathComponent(record.sourceFilename)
    }

    @discardableResult
    public func add(png: Data, title: String, width: Int, height: Int) throws -> CaptureRecord {
        let record = CaptureRecord(title: title, pixelWidth: width, pixelHeight: height)
        guard record.isValid else { throw CaptureError.invalidData }
        _ = try VerifiedFileWriter.write(png, to: originals, filename: record.sourceFilename)
        let next = [record] + records
        // If the catalog commit fails, keep the already-saved original for recovery.
        try commit(next)
        records = next
        return record
    }

    @discardableResult
    public func update(_ record: CaptureRecord, expectedRevision: Int) throws -> CaptureRecord {
        guard let index = records.firstIndex(where: { $0.id == record.id }) else { throw CaptureError.missingCapture }
        let previous = records[index]
        guard previous.revision == expectedRevision else { throw CaptureError.staleRevision }
        guard record.isValid, record.pixelWidth == previous.pixelWidth,
              record.pixelHeight == previous.pixelHeight, record.createdAt == previous.createdAt,
              previous.revision < Int.max else { throw CaptureError.invalidData }
        var updated = record; updated.revision = previous.revision + 1
        var next = records; next[index] = updated
        try commit(next); records = next
        return updated
    }

    private static func readCatalog(at url: URL) throws -> Data {
        let limit = CatalogEncodingBudget.maximumBytes
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while let chunk = try handle.read(upToCount: min(64 * 1024, limit + 1 - data.count)), !chunk.isEmpty {
            data.append(chunk)
            guard data.count <= limit else { throw CaptureError.unsupportedCatalog }
        }
        return data
    }

    private func commit(_ records: [CaptureRecord]) throws {
        try CatalogEncodingBudget.validate(records)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(Catalog(records: records))
        guard data.count <= CatalogEncodingBudget.maximumBytes else { throw CaptureError.invalidData }
        try data.write(to: catalogURL, options: .atomic)
        guard try Data(contentsOf: catalogURL) == data else { throw CaptureError.verificationFailed }
    }
}

// Made with 💛 by Sean Digital — www.seanguillermo.com
