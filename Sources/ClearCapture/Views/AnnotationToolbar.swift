import SwiftUI
import CaptureCore

@MainActor
struct AnnotationToolbar: View {
    @Bindable var session: EditorSession
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Picker("Tool", selection: $session.tool) {
                    ForEach(AnnotationTool.allCases, id: \.self) { tool in
                    Label(tool.title, systemImage: tool.symbol).tag(tool).accessibilityLabel(tool.title)
                    }
                }.pickerStyle(.segmented).frame(maxWidth: 300).accessibilityIdentifier("annotation.tool")
                Picker("Ink", selection: $session.color) {
                    ForEach(InkColor.allCases, id: \.self) { color in Text(color.rawValue.capitalized).tag(color) }
                }.labelsHidden().frame(width: 90).disabled(session.tool == .redact)
                    .accessibilityIdentifier("annotation.color")
                if session.tool == .text {
                    TextField("Label text", text: $session.labelText).frame(minWidth: 80, maxWidth: 180)
                        .accessibilityIdentifier("annotation.label")
                } else {
                    Slider(value: $session.strokeWidth, in: 1...24, step: 1) { Text("Stroke width") }
                        .frame(width: 70).disabled(session.tool == .redact)
                        .accessibilityIdentifier("annotation.width")
                }
                Spacer(minLength: 0)
                Button(action: session.undo) { Image(systemName: "arrow.uturn.backward") }
                    .help("Undo annotation").disabled(!session.history.canUndo)
                    .accessibilityLabel("Undo annotation").accessibilityIdentifier("annotation.undo")
                Button(action: session.redo) { Image(systemName: "arrow.uturn.forward") }
                    .help("Redo annotation").disabled(!session.history.canRedo)
                    .accessibilityLabel("Redo annotation").accessibilityIdentifier("annotation.redo")
                Button("Clear", action: session.clear).disabled(session.history.annotations.isEmpty)
                    .accessibilityIdentifier("annotation.clear")
            }
            if let issue = labelIssue {
                Label(issue, systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(.red)
                    .accessibilityIdentifier("annotation.label.issue")
            }
        }
    }

    private var labelIssue: String? {
        guard session.tool == .text else { return nil }
        if session.labelText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter a label before placing text."
        }
        if session.labelText.utf8.count > Annotation.maximumTextBytes {
            return "That label is too long. Shorten it before placing text."
        }
        return nil
    }
}
