import XCTest
import AppKit
import CaptureCore
@testable import ClearCapture

final class AnnotationViewTests: XCTestCase {
    func testCanvasUndoActionsValidateAndRespectHistoryAvailability() async {
        await MainActor.run {
            let view = AnnotationView()
            let undo = NSMenuItem(title: "Undo", action: #selector(AnnotationView.undo(_:)), keyEquivalent: "z")
            let redo = NSMenuItem(title: "Redo", action: #selector(AnnotationView.redo(_:)), keyEquivalent: "Z")
            var actions: [String] = []
            view.onUndo = { actions.append("undo") }
            view.onRedo = { actions.append("redo") }
            XCTAssertFalse(view.validateMenuItem(undo))
            XCTAssertFalse(view.validateMenuItem(redo))
            view.undo(nil); view.redo(nil)
            XCTAssertTrue(actions.isEmpty)
            view.canUndo = true
            XCTAssertTrue(view.validateMenuItem(undo))
            view.undo(nil)
            view.canUndo = false; view.canRedo = true
            XCTAssertFalse(view.validateMenuItem(undo))
            XCTAssertTrue(view.validateMenuItem(redo))
            view.redo(nil)
            XCTAssertEqual(actions, ["undo", "redo"])
        }
    }

    func testGeometryToolsIgnoreAnOversizedHiddenLabel() async throws {
        try await MainActor.run {
            let view = AnnotationView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
            view.labelText = String(repeating: "界", count: 2_000)
            var committed: [Annotation] = []
            view.onCommit = { committed.append($0) }
            for tool in AnnotationTool.allCases where tool != .text {
                view.tool = tool
                let down = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDown,
                    location: NSPoint(x: 20, y: 20), modifierFlags: [], timestamp: 0,
                    windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                let up = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseUp,
                    location: NSPoint(x: 180, y: 180), modifierFlags: [], timestamp: 1,
                    windowNumber: 0, context: nil, eventNumber: 2, clickCount: 1, pressure: 0))
                view.mouseDown(with: down)
                view.mouseUp(with: up)
                XCTAssertEqual(committed.last?.tool, tool)
                XCTAssertEqual(committed.last?.text, "")
            }
            XCTAssertEqual(committed.count, 4)
        }
    }
}
