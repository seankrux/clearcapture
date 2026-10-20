import SwiftUI
import CaptureCore

@MainActor
struct AnnotationToolbar: View {
    @Bindable var session: EditorSession
    var body: some View {
        HStack(spacing: 12) {
            Picker("Tool", selection: $session.tool) {
                ForEach(AnnotationTool.allCases, id: \.self) { tool in
                    Label(tool.title, systemImage: tool.symbol).tag(tool)
                }
            }.pickerStyle(.segmented).frame(maxWidth: 300)
            Picker("Ink", selection: $session.color) {
                ForEach(InkColor.allCases, id: \.self) { color in Text(color.rawValue.capitalized).tag(color) }
            }.labelsHidden().frame(width: 90).disabled(session.tool == .redact)
            if session.tool == .text {
                TextField("Label text", text: $session.labelText).frame(minWidth: 80, maxWidth: 180)
            } else {
                Slider(value: $session.strokeWidth, in: 1...24, step: 1) { Text("Stroke width") }
                    .frame(width: 70).disabled(session.tool == .redact)
            }
            Spacer(minLength: 0)
            Button(action: session.undo) { Image(systemName: "arrow.uturn.backward") }
                .help("Undo annotation").disabled(!session.history.canUndo)
            Button(action: session.redo) { Image(systemName: "arrow.uturn.forward") }
                .help("Redo annotation").disabled(!session.history.canRedo)
            Button("Clear", action: session.clear).disabled(session.history.annotations.isEmpty)
        }
    }
}
