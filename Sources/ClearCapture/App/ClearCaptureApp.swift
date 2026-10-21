import SwiftUI
import AppKit

@main
@MainActor
struct ClearCaptureApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup("ClearCapture", id: "library") {
            LibraryView(store: store)
                .onAppear { delegate.store = store }
        }
        .defaultSize(width: 1100, height: 760)
        .commands { CaptureCommands(store: store) }

        MenuBarExtra("ClearCapture", systemImage: "viewfinder") {
            CaptureMenu(store: store)
        }

        Settings { StorageSettingsView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var store: AppStore?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let store, store.unsavedCaptureCount > 0 else { return .terminateNow }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Quit with unsaved changes?"
        alert.informativeText = "\(store.unsavedCaptureCount) capture draft(s) have not been saved. Open the library to retry saving or export them. Quitting will discard these drafts."
        alert.addButton(withTitle: "Keep Editing")
        alert.addButton(withTitle: "Quit and Discard")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { sender.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil) }
        return true
    }
}
