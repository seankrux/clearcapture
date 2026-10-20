import SwiftUI
import AppKit
import CaptureCore

@MainActor
struct EditorContentView: View {
    let record: CaptureRecord
    let session: EditorSession
    @State private var renaming = false
    @State private var draftTitle = ""
    var body: some View {
        VStack(spacing: 0) {
            AnnotationToolbar(session: session).padding(12)
            Divider()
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
                ContentUnavailableView("Original unavailable", systemImage: "photo.badge.exclamationmark",
                    description: Text("The library entry has been kept. Restore its original file to continue editing."))
            }
            Divider()
            HStack {
                Text("\(record.pixelWidth) × \(record.pixelHeight) px · Edits saved locally")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let url = session.latestExport {
                    Label("Drag PNG", systemImage: "hand.draw")
                        .font(.callout).onDrag { NSItemProvider(object: url as NSURL) }
                    Button("Show Export") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
            }.padding(12)
        }
        .navigationTitle(record.title)
        .alert("Rename capture", isPresented: $renaming) {
            TextField("Name", text: $draftTitle)
            Button("Save") { session.rename(draftTitle) }
            Button("Cancel", role: .cancel) {}
        }
        .focusedSceneValue(\.captureEditor, session)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { draftTitle = record.title; renaming = true } label: {
                    Label("Rename", systemImage: "pencil")
                }
                Button(action: session.copy) { Label("Copy", systemImage: "doc.on.doc") }.disabled(session.image == nil)
                Button(action: session.export) { Label("Export PNG", systemImage: "square.and.arrow.up") }
                    .disabled(session.image == nil)
            }
        }
        .onChange(of: record.revision) { _, _ in session.reload(record) }
    }
}
