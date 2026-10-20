import AppKit
import CoreGraphics
import Foundation

enum CaptureMode: String, CaseIterable {
    case area = "Capture Area", window = "Capture Window", display = "Main Display"
    var arguments: [String] {
        switch self {
        case .area: return ["-i", "-s"]
        case .window: return ["-i", "-w"]
        case .display: return ["-m"]
        }
    }
}

@MainActor
final class ScreenCaptureService {
    private var process: Process?

    func capture(_ mode: CaptureMode) async throws -> CGImage? {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            throw NSError(domain: "ClearCapture", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "Allow ClearCapture in System Settings → Privacy & Security → Screen Recording, then relaunch the app if macOS requests it. Image import remains available."])
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let output = folder.appendingPathComponent("capture.png")
        NSApp.hide(nil)
        defer { NSApp.unhide(nil); NSApp.activate(ignoringOtherApps: true) }
        try await Task.sleep(nanoseconds: 250_000_000)
        let result: Int32 = try await withCheckedThrowingContinuation { continuation in
            let child = Process()
            child.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            child.arguments = ["-x", "-t", "png"] + mode.arguments + [output.path]
            // The system selector handles display coordinates, window choice and Escape.
            child.standardOutput = FileHandle.nullDevice
            child.standardError = FileHandle.nullDevice
            child.terminationHandler = { child in continuation.resume(returning: child.terminationStatus) }
            do { try child.run(); process = child }
            catch { continuation.resume(throwing: error) }
        }
        process = nil
        if !FileManager.default.fileExists(atPath: output.path) {
            if CGPreflightScreenCaptureAccess(), result == 0 || result == 1 { return nil }
            throw NSError(domain: "ClearCapture", code: Int(result), userInfo: [NSLocalizedDescriptionKey:
                "No image was produced. Check Screen Recording access in System Settings and retry."])
        }
        guard result == 0 else {
            throw NSError(domain: "ClearCapture", code: Int(result), userInfo: [NSLocalizedDescriptionKey:
                "The system capture did not complete. Check Screen Recording access and retry; no capture was added."])
        }
        return try ImageRenderer.load(output)
    }
}
