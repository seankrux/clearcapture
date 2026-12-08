import Foundation

public struct CaptureRecord: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public let createdAt: Date
    public let pixelWidth: Int
    public let pixelHeight: Int
    public var annotations: [Annotation]
    public var revision: Int
    public var sourceFilename: String { id.uuidString + ".png" }

    public init(id: UUID = UUID(), title: String, createdAt: Date = Date(),
                pixelWidth: Int, pixelHeight: Int, annotations: [Annotation] = [], revision: Int = 0) {
        self.id = id; self.title = title; self.createdAt = createdAt
        self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight
        self.annotations = annotations; self.revision = revision
    }
    public var isValid: Bool {
        pixelWidth > 0 && pixelHeight > 0 && pixelWidth <= 32_000 && pixelHeight <= 32_000
            && pixelWidth <= 32_000_000 / pixelHeight && title.utf8.count <= 4096
            && annotations.count <= 10_000 && annotations.allSatisfy(\.isValid) && revision >= 0
    }
    public func matches(_ query: String) -> Bool {
        query.isEmpty || title.localizedCaseInsensitiveContains(query)
            || annotations.contains { $0.tool == .text && $0.text.localizedCaseInsensitiveContains(query) }
    }
}

public enum StorageMode: String, CaseIterable, Sendable {
    case local, driveFolder, both
    public var title: String {
        switch self {
        case .local: return "On this Mac"
        case .driveFolder: return "Google Drive folder"
        case .both: return "Both"
        }
    }
}
