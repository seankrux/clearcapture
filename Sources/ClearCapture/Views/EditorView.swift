import SwiftUI
import CaptureCore

@MainActor
struct EditorView: View {
    let record: CaptureRecord
    let store: AppStore
    @State private var session: EditorSession?

    init(record: CaptureRecord, store: AppStore) {
        self.record = record; self.store = store
    }
    var body: some View {
        Group {
            if let session {
                EditorContentView(record: record, session: session)
            } else {
                ProgressView("Opening capture…")
            }
        }
        .task(id: record.id) {
            guard session?.record.id != record.id else { return }
            // Decode and report failures after mounting, not while SwiftUI is
            // evaluating a view initializer on every catalog update.
            session = EditorSession(record: record, store: store)
        }
    }
}
