import AppKit
import Observation
import UniformTypeIdentifiers
import CaptureCore
import OSLog

@MainActor @Observable
final class AppStore {
    private(set) var records: [CaptureRecord] = []
    private(set) var busy = false
    private(set) var library: CaptureLibrary?
    var errorMessage: String?
    var status = "Ready to capture"
    var latestCaptureID: UUID?
    private let captureService = ScreenCaptureService()
    private let logger = Logger(subsystem: "com.seankrux.ClearCapture", category: "library")

    init() {
        do {
            let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true)
            let library = try CaptureLibrary(root: support.appendingPathComponent("com.seankrux.ClearCapture", isDirectory: true))
            self.library = library; records = library.records
        } catch { errorMessage = error.localizedDescription; status = "Library needs attention" }
    }

    func capture(_ mode: CaptureMode) async {
        guard !busy, library != nil else { return }
        busy = true; status = "Choose what to capture…"
        logger.info("System capture requested")
        defer { busy = false }
        do {
            guard let image = try await captureService.capture(mode) else { status = "Capture cancelled"; return }
            try add(image, title: "Capture " + Date.now.formatted(date: .abbreviated, time: .shortened))
        } catch { report(error) }
    }

    func importImage() {
        guard !busy, library != nil else { return }
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do { try add(ImageRenderer.load(url), title: url.deletingPathExtension().lastPathComponent) }
        catch { report(error) }
    }

    private func add(_ image: CGImage, title: String) throws {
        guard let library else { throw CaptureError.unsupportedCatalog }
        let record = try library.add(png: ImageRenderer.png(image), title: title, width: image.width, height: image.height)
        records = library.records; latestCaptureID = record.id
        status = "Original saved on this Mac"
        logger.info("Capture committed to local library")
    }

    func update(_ record: CaptureRecord, expectedRevision: Int) throws -> CaptureRecord {
        guard let library else { throw CaptureError.unsupportedCatalog }
        let updated = try library.update(record, expectedRevision: expectedRevision)
        records = library.records
        return updated
    }

    func export(_ image: CGImage) -> [URL] {
        guard let library else { return [] }
        var saved: [URL] = []
        do {
            let data = try ImageRenderer.png(image)
            let filename = "ClearCapture-" + UUID().uuidString + ".png"
            let mode = StorageMode(rawValue: UserDefaults.standard.string(forKey: "storageMode") ?? "local") ?? .local
            let slots: [DestinationSlot] = mode == .both ? [.local, .drive]
                : mode == .driveFolder ? [.drive] : [.local]
            var problems: [String] = []
            for slot in slots {
                do {
                    let url = try DestinationBookmarks.withAccess(slot, fallback: slot == .local ? library.exports : nil) { folder in
                        let target = folder.appendingPathComponent(filename).standardizedFileURL.resolvingSymlinksInPath()
                        // Both can point to the same directory; do not overwrite the first export.
                        if let existing = saved.first(where: { $0.standardizedFileURL.resolvingSymlinksInPath() == target }) {
                            return existing
                        }
                        return try VerifiedFileWriter.write(data, to: folder, filename: filename)
                    }
                    if !saved.contains(url) { saved.append(url) }
                } catch {
                    problems.append((slot == .drive ? "Google Drive folder: " : "On this Mac: ") + error.localizedDescription)
                }
            }
            if problems.isEmpty {
                status = mode == .local ? "Export saved and checked" : "Saved locally · Drive sync managed by Google Drive"
                logger.info("Local export read-back completed")
            } else {
                status = saved.isEmpty ? "Export failed · original kept" : "Partially saved · original kept"
                errorMessage = problems.joined(separator: "\n")
            }
        } catch {
            status = saved.isEmpty ? "Export failed · original kept" : "Partially saved · original kept"
            report(error)
        }
        return saved
    }

    func report(_ error: Error) { errorMessage = error.localizedDescription }
}
