import Foundation

public enum CaptureError: Error, LocalizedError, Equatable {
    case invalidData, unsupportedCatalog, staleRevision, missingCapture, destinationUnavailable, verificationFailed, libraryInUse
    public var errorDescription: String? {
        switch self {
        case .invalidData: return "The image or project data is invalid or exceeds the supported size."
        case .unsupportedCatalog: return "The library could not be read. Its files have been preserved; restore the catalog before making changes."
        case .staleRevision: return "This capture changed in another window. Keep this draft and reopen the capture before saving."
        case .missingCapture: return "The original capture is unavailable. Its library entry has been preserved."
        case .destinationUnavailable: return "The destination is unavailable or cannot be written. Choose it again in Settings."
        case .verificationFailed: return "The saved bytes did not match. Your original capture has been kept."
        case .libraryInUse: return "Another ClearCapture process is using this library. Use its window or quit it before opening another copy."
        }
    }
}

public enum VerifiedFileWriter {
    /// Stage a complete file in the destination directory, move it to a unique
    /// name and read it back. No existing destination is deliberately replaced.
    /// Remote durability/synchronization is outside this local-write contract.
    public static func write(_ data: Data, to directory: URL, filename: String) throws -> URL {
        guard !data.isEmpty, data.count <= 256 * 1024 * 1024,
              !filename.isEmpty, filename == (filename as NSString).lastPathComponent,
              filename != ".", filename != "..", !filename.contains("\\") else { throw CaptureError.invalidData }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { throw CaptureError.destinationUnavailable }
        let target = directory.appendingPathComponent(filename)
        guard !FileManager.default.fileExists(atPath: target.path) else {
            throw CocoaError(.fileWriteFileExists)
        }
        let staged = directory.appendingPathComponent(".clearcapture-" + UUID().uuidString + ".partial")
        defer { try? FileManager.default.removeItem(at: staged) }
        try data.write(to: staged, options: .withoutOverwriting)
        guard try Data(contentsOf: staged) == data else { throw CaptureError.verificationFailed }
        try FileManager.default.moveItem(at: staged, to: target)
        guard try Data(contentsOf: target) == data else { throw CaptureError.verificationFailed }
        return target
    }
}
