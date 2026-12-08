import SwiftUI
import AppKit
import CaptureCore

@MainActor
struct CaptureCanvas: NSViewRepresentable {
    let session: EditorSession
    func makeNSView(context: Context) -> CanvasView { CanvasView() }
    func updateNSView(_ view: CanvasView, context: Context) {
        view.image = session.image
        let overlay = view.overlay
        overlay.imageSize = session.image.map { CGSize(width: $0.width, height: $0.height) } ?? .zero
        overlay.annotations = session.history.annotations
        overlay.tool = session.tool; overlay.ink = session.color
        overlay.strokeWidth = session.strokeWidth; overlay.labelText = session.labelText
        overlay.onCommit = { session.append($0) }
        overlay.canUndo = session.history.canUndo; overlay.canRedo = session.history.canRedo
        overlay.onUndo = session.undo; overlay.onRedo = session.redo
    }
}

/// Shows the original as GPU-scaled layer contents so annotation edits only redraw the overlay.
@MainActor
final class CanvasView: NSView {
    let overlay = AnnotationView()
    var image: CGImage? { didSet { if image !== oldValue { needsDisplay = true } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        overlay.frame = bounds
        overlay.autoresizingMask = [.width, .height]
        addSubview(overlay)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        guard let layer else { return }
        layer.contents = image
        layer.contentsGravity = .resize
        layer.minificationFilter = .trilinear
        layer.magnificationFilter = .linear
    }
}

@MainActor
final class AnnotationView: NSView, NSMenuItemValidation {
    var imageSize = CGSize.zero { didSet { if imageSize != oldValue { needsDisplay = true } } }
    var annotations: [Annotation] = [] { didSet { if annotations != oldValue { needsDisplay = true } } }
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
    override var isOpaque: Bool { false }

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
        guard imageSize.width > 0, imageSize.height > 0, let context = NSGraphicsContext.current?.cgContext,
              bounds.width > 0, bounds.height > 0 else { return }
        context.saveGState()
        context.clip(to: bounds)
        context.scaleBy(x: bounds.width / imageSize.width, y: bounds.height / imageSize.height)
        ImageRenderer.drawAnnotations(annotations + (draft.map { [$0] } ?? []),
                                      width: imageSize.width, height: imageSize.height, in: context)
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
        guard let tool = draft?.tool, tool != .text else { return }
        let p = point(event)
        // Mutate in place so long pen strokes do not copy their point array on every event.
        if tool == .pen {
            if draft!.points.count < 20_000 { draft!.points.append(p) }
        } else { draft!.points[draft!.points.count - 1] = p }
        needsDisplay = true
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
