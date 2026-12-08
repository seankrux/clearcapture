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
    private(set) var unsavedCaptureCount = 0
    @ObservationIgnored private var editorSessions: [UUID: WeakEditorSession] = [:]
    @ObservationIgnored private var unsavedSessions: [UUID: EditorSession] = [:]
    private let captureService = ScreenCaptureService()
    private let logger = Logger(subsystem: "com.seankrux.ClearCapture", category: "library")

    init(libraryRoot: URL? = nil) {
        do {
            let root: URL
            if let libraryRoot { root = libraryRoot }
            else {
                let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                          appropriateFor: nil, create: true)
                root = support.appendingPathComponent("com.seankrux.ClearCapture", isDirectory: true)
            }
            let library = try CaptureLibrary(root: root)
            self.library = library; records = library.records
        } catch { errorMessage = error.localizedDescription; status = "Library needs attention" }
    }

    func editor(for record: CaptureRecord) -> EditorSession {
        if let existing = editorSessions[record.id]?.value {
            existing.reload(record)
            return existing
        }
        editorSessions = editorSessions.filter { $0.value.value != nil }
        let session = EditorSession(record: record, store: self)
        editorSessions[record.id] = WeakEditorSession(session)
        return session
    }

    func retainDraftIfNeeded(_ session: EditorSession) {
        if session.hasUnsavedChanges { unsavedSessions[session.record.id] = session }
        else { unsavedSessions.removeValue(forKey: session.record.id) }
        unsavedCaptureCount = unsavedSessions.count
    }

    func capture(_ mode: CaptureMode) async {
        guard !busy, library != nil else { return }
        busy = true; status = "Choose what to capture…"
        logger.info("System capture requested")
        defer { busy = false }
        do {
            guard let image = try await captureService.capture(mode) else { status = "Capture cancelled"; return }
            try add(image, title: "Capture " + Date.now.formatted(date: .abbreviated, time: .shortened))
        } catch { status = "Capture failed"; report(error) }
    }

    func importImage() {
        guard !busy, library != nil else { return }
        busy = true; status = "Choose an image to import…"
        defer { busy = false }
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { status = "Import cancelled"; return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do { try add(ImageRenderer.load(url), title: url.deletingPathExtension().lastPathComponent) }
        catch { status = "Import failed · library kept"; report(error) }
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

    func export(_ image: CGImage, title: String) -> [URL] {
        guard let library else { return [] }
        var saved: [URL] = []
        do {
            let data = try ImageRenderer.png(image)
            let mode = StorageMode(rawValue: UserDefaults.standard.string(forKey: "storageMode") ?? "local") ?? .local
            let slots: [DestinationSlot] = mode == .both ? [.local, .drive]
                : mode == .driveFolder ? [.drive] : [.local]
            var problems: [String] = []
            for slot in slots {
                do {
                    let url = try DestinationBookmarks.withAccess(slot, fallback: slot == .local ? library.exports : nil) { folder in
                        let directory = folder.standardizedFileURL.resolvingSymlinksInPath()
                        // Both can point to the same directory; do not write a duplicate.
                        if let existing = saved.first(where: {
                            $0.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath() == directory
                        }) { return existing }
                        return try Self.writeUnique(data, to: folder, title: title)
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

    private static func writeUnique(_ data: Data, to folder: URL, title: String) throws -> URL {
        for attempt in 0..<1000 {
            do {
                return try VerifiedFileWriter.write(data, to: folder,
                                                    filename: ExportNaming.filename(for: title, attempt: attempt))
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                continue
            }
        }
        return try VerifiedFileWriter.write(data, to: folder, filename: ExportNaming.filename(for: UUID().uuidString))
    }

    func report(_ error: Error) { errorMessage = error.localizedDescription }
}

@MainActor
private final class WeakEditorSession {
    weak var value: EditorSession?
    init(_ value: EditorSession) { self.value = value }
}
