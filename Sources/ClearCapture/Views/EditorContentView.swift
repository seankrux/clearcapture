import SwiftUI
import AppKit
import CaptureCore

@MainActor
struct EditorContentView: View {
    let record: CaptureRecord
    let session: EditorSession
    @State private var renaming = false
    @State private var draftTitle = ""
    @State private var confirmingDiscard = false
    var body: some View {
        VStack(spacing: 0) {
            AnnotationToolbar(session: session).padding(12)
            Divider()
            if session.hasUnsavedChanges {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Changes haven’t been saved", systemImage: "exclamationmark.triangle")
                        .font(.headline)
                    Text(session.saveError ?? "Your draft is kept in memory while ClearCapture is open.")
                        .font(.callout).textSelection(.enabled)
                    HStack {
                        Button("Retry Save", action: session.save).buttonStyle(.borderedProminent)
                        Button("Discard Draft", role: .destructive) { confirmingDiscard = true }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12).background(Color.orange.opacity(0.12))
                Divider()
            }
            if let image = session.image {
                GeometryReader { geometry in
                    let scale = max(0, min((geometry.size.width - 40) / CGFloat(image.width),
                                         (geometry.size.height - 40) / CGFloat(image.height)))
                    CaptureCanvas(session: session)
                        .frame(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                        .accessibilityLabel("Annotation canvas. Choose a tool, then drag to draw. Text is placed with a click.")
                }
            } else {
                VStack(spacing: 12) {
                    ContentUnavailableView("Original unavailable", systemImage: "photo.badge.exclamationmark",
                        description: Text("The library entry and draft have been kept. Restore its original file, then retry to continue editing."))
                    Button("Retry Original", action: session.retryOriginal)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("editor.retryOriginal")
                        .padding(.bottom, 24)
                }
            }
            Divider()
            HStack {
                Text("\(record.pixelWidth) × \(record.pixelHeight) px · \(session.hasUnsavedChanges ? "Unsaved draft" : "Edits saved locally")")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let url = session.latestExport {
                    Label("Drag PNG", systemImage: "hand.draw")
                        .font(.callout).onDrag { NSItemProvider(object: url as NSURL) }
                    Button("Show Export") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
            }.padding(12)
        }
        .navigationTitle(session.title)
        .alert("Rename capture", isPresented: $renaming) {
            TextField("Name", text: $draftTitle)
            Button("Save") { session.rename(draftTitle) }
            Button("Cancel", role: .cancel) {}
        }
        .focusedSceneValue(\.captureEditor, session)
        .confirmationDialog("Discard unsaved changes?", isPresented: $confirmingDiscard) {
            Button("Discard Draft", role: .destructive, action: session.discardDraft)
        } message: { Text("The draft will be replaced with the last saved version. Your original image is kept.") }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { draftTitle = session.title; renaming = true } label: {
                    Label("Rename", systemImage: "pencil")
                }.accessibilityLabel("Rename capture").accessibilityIdentifier("editor.rename")
                Button(action: session.copy) { Label("Copy", systemImage: "doc.on.doc") }.disabled(session.image == nil)
                    .accessibilityLabel("Copy flattened image").accessibilityIdentifier("editor.copy")
                Button(action: session.export) { Label("Export PNG", systemImage: "square.and.arrow.up") }
                    .disabled(session.image == nil)
                    .accessibilityLabel("Export PNG").accessibilityIdentifier("editor.export")
            }
        }
        .onChange(of: record.revision) { _, _ in session.reload(record) }
    }
}
