import SwiftUI
import AppKit
import CaptureCore

private struct EditorFocusKey: FocusedValueKey { typealias Value = EditorSession }
extension FocusedValues {
    var captureEditor: EditorSession? {
        get { self[EditorFocusKey.self] }
        set { self[EditorFocusKey.self] = newValue }
    }
}

@MainActor
struct CaptureCommands: Commands {
    let store: AppStore
    @FocusedValue(\.captureEditor) private var editor
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Capture Area") { Task { await store.capture(.area) } }
                .keyboardShortcut("1", modifiers: [.command, .option])
                .disabled(store.busy || store.library == nil)
            Button("Capture Window") { Task { await store.capture(.window) } }
                .keyboardShortcut("2", modifiers: [.command, .option])
                .disabled(store.busy || store.library == nil)
            Button("Capture Main Display") { Task { await store.capture(.display) } }
                .keyboardShortcut("3", modifiers: [.command, .option])
                .disabled(store.busy || store.library == nil)
            Divider()
            Button("Import Image…") { store.importImage() }.keyboardShortcut("o")
                .disabled(store.busy || store.library == nil)
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { route(Selector(("undo:")), when: \EditHistory.canUndo) { $0.undo() } }.keyboardShortcut("z")
            Button("Redo") { route(Selector(("redo:")), when: \EditHistory.canRedo) { $0.redo() } }
                .keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandMenu("Capture") {
            Button("Export PNG") { editor?.export() }.keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(editor?.image == nil)
            Button("Copy Flattened Image") { editor?.copy() }.keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(editor?.image == nil)
        }
    }

    /// Text editing (label, rename, search) keeps its own undo; otherwise undo annotations.
    private func route(_ action: Selector, when available: KeyPath<EditHistory, Bool>,
                       annotation: (EditorSession) -> Void) {
        if let editor, !(NSApp.keyWindow?.firstResponder is NSText) {
            if editor.history[keyPath: available] { annotation(editor) }
        } else { NSApp.sendAction(action, to: nil, from: nil) }
    }
}

@MainActor
struct CaptureMenu: View {
    let store: AppStore
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Open Library") { showLibrary() }
        Divider()
        ForEach(CaptureMode.allCases, id: \.self) { mode in
            Button(mode.rawValue) { showLibrary(); Task { await store.capture(mode) } }
                .disabled(store.busy || store.library == nil)
        }
        Button("Import Image…") { showLibrary(); store.importImage() }
            .disabled(store.busy || store.library == nil)
        Divider()
        SettingsLink()
        Button("Quit ClearCapture") { NSApplication.shared.terminate(nil) }
    }
    private func showLibrary() {
        openWindow(id: "library")
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}
