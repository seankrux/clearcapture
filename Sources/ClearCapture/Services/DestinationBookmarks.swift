import AppKit
import CaptureCore

enum DestinationSlot: String { case local, drive }

@MainActor
enum DestinationBookmarks {
    private static func key(_ slot: DestinationSlot) -> String { "destination." + slot.rawValue }

    static func choose(_ slot: DestinationSlot) throws -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.allowsMultipleSelection = false; panel.canCreateDirectories = true
        panel.prompt = "Choose Folder"
        panel.message = slot == .drive ? "Choose a folder managed by Google Drive for desktop." : "Choose a folder for exported captures."
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        try remember(url, slot: slot)
        return true
    }

    static func remember(_ url: URL, slot: DestinationSlot) throws {
        let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: key(slot))
        UserDefaults.standard.set(url.lastPathComponent, forKey: key(slot) + ".label")
    }

    static func label(_ slot: DestinationSlot) -> String {
        UserDefaults.standard.string(forKey: key(slot) + ".label") ?? "No folder selected"
    }

    static func withAccess<T>(_ slot: DestinationSlot, fallback: URL? = nil,
                              operation: (URL) throws -> T) throws -> T {
        guard let bookmark = UserDefaults.standard.data(forKey: key(slot)) else {
            if let fallback { return try operation(fallback) }
            throw CaptureError.destinationUnavailable
        }
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark, options: .withSecurityScope,
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CaptureError.destinationUnavailable
        }
        if stale { try? remember(url, slot: slot) }
        return try operation(url)
    }
}
