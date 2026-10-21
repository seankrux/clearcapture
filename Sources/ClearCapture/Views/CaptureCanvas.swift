import SwiftUI
import AppKit
import CaptureCore

@MainActor
struct CaptureCanvas: NSViewRepresentable {
    let session: EditorSession
    func makeNSView(context: Context) -> AnnotationView { AnnotationView() }
    func updateNSView(_ view: AnnotationView, context: Context) {
        view.image = session.image; view.annotations = session.history.annotations
        view.tool = session.tool; view.ink = session.color
        view.strokeWidth = session.strokeWidth; view.labelText = session.labelText
        view.onCommit = { session.append($0) }
        view.canUndo = session.history.canUndo; view.canRedo = session.history.canRedo
        view.onUndo = session.undo; view.onRedo = session.redo
        view.needsDisplay = true
    }
}

@MainActor
final class AnnotationView: NSView, NSMenuItemValidation {
    var image: CGImage?
    var annotations: [Annotation] = []
    var tool = AnnotationTool.arrow
    var ink = InkColor.red
    var strokeWidth = 6.0
    var labelText = "Label"
    var onCommit: (@MainActor (Annotation) -> Void)?
    var canUndo = false
    var canRedo = false
    var onUndo: (@MainActor () -> Void)?
    var onRedo: (@MainActor () -> Void)?
    private var draft: Annotation?
    override var acceptsFirstResponder: Bool { true }

    @objc func undo(_ sender: Any?) { if canUndo { onUndo?() } }
    @objc func redo(_ sender: Any?) { if canRedo { onRedo?() } }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(undo(_:)): return canUndo
        case #selector(redo(_:)): return canRedo
        default: return true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image, let context = NSGraphicsContext.current?.cgContext,
              bounds.width > 0, bounds.height > 0 else { return }
        context.saveGState()
        context.scaleBy(x: bounds.width / CGFloat(image.width), y: bounds.height / CGFloat(image.height))
        ImageRenderer.draw(image, annotations: annotations + (draft.map { [$0] } ?? []), in: context)
        context.restoreGState()
    }

    private func point(_ event: NSEvent) -> CaptureCore.UnitPoint {
        let local = convert(event.locationInWindow, from: nil)
        return CaptureCore.UnitPoint(x: Double(min(1, max(0, local.x / max(bounds.width, 1)))),
                         y: Double(min(1, max(0, 1 - local.y / max(bounds.height, 1)))))
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = point(event)
        draft = Annotation(tool: tool, points: tool == .text ? [p] : [p, p],
                           color: ink, width: strokeWidth, text: tool == .text ? labelText : "")
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        guard var next = draft, next.tool != .text else { return }
        if next.tool == .pen {
            if next.points.count < 20_000 { next.points.append(point(event)) }
        } else { next.points[next.points.count - 1] = point(event) }
        draft = next; needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        if let next = draft, next.canCommitGesture { onCommit?(next) }
        draft = nil; needsDisplay = true
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { draft = nil; needsDisplay = true }
        else { super.keyDown(with: event) }
    }
}

// Made with 💛 by Sean Digital — www.seanguillermo.com
