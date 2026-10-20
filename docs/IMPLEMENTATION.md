# ClearCapture implementation

ClearCapture is an independent SwiftUI macOS screenshot application. Vendor CleanShot files are retained as research evidence only and are never used as application code or build inputs.

The first implementation targets macOS 14+, Swift 5.10+, and a regular Dock app with `WindowGroup(id: "library")`, `MenuBarExtra`, and a dedicated `Settings` scene. App-wide state owns the library and capture service; each window owns its selection and editor drafts. Value models and library persistence live in the portable `CaptureCore` library. AppKit bridges handle system capture, file panels, canvas drawing, clipboard and destination bookmarks. Source files are split into App, Views, Stores, Services and Support.

The complete first flow is native area/window/main-display capture or image import, local library persistence, editable annotations with undo/redo, flattened PNG export, clipboard and file drag, and search. Originals remain local and immutable. Save destinations can be On this Mac, a Google Drive for desktop folder, or both; destination writes are read back before success is reported. The app does not claim cloud upload completion from a local write, expose sharing controls, or remove the last local copy.

Direct Drive API/OAuth delivery, resumable transfers, remote access verification, recording, OCR, project archive interchange, advanced video, and proprietary CleanShot format compatibility remain later milestones. Google Drive folder delivery requires Google Drive for desktop and a user-selected sync folder. Its synchronization and account quota are managed by Google Drive, outside ClearCapture's verification boundary.

Local builds are deliberately not sandboxed. Destination bookmarks preserve user selection across restarts and a stable bundle identity preserves app identity. A future sandboxed distribution must add and validate the precise capabilities/bookmark entitlements it needs. Development uses ad hoc signing; Developer ID signing and notarization are separate release gates.
