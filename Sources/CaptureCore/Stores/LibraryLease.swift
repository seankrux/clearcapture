import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Hold one repository writer per library across application processes.
final class LibraryLease {
    private let descriptor: Int32
    init(root: URL) throws {
        descriptor = open(root.appendingPathComponent(".library.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw CaptureError.destinationUnavailable }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            throw CaptureError.libraryInUse
        }
    }
    deinit { _ = flock(descriptor, LOCK_UN); close(descriptor) }
}
