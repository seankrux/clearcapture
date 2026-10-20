import AppKit
import SwiftUI

@MainActor
final class WindowContext { weak var window: NSWindow? }

@MainActor
struct WindowAttachment: NSViewRepresentable {
    let context: WindowContext
    func makeNSView(context: Context) -> AttachmentView {
        let view = AttachmentView(); view.owner = self.context; return view
    }
    func updateNSView(_ nsView: AttachmentView, context: Context) { nsView.owner = self.context }
    final class AttachmentView: NSView {
        var owner: WindowContext?
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); owner?.window = window }
    }
}
