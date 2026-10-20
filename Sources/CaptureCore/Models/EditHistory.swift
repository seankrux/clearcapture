import Foundation

public struct EditHistory: Sendable {
    public private(set) var annotations: [Annotation]
    private var undoStack: [[Annotation]] = []
    private var redoStack: [[Annotation]] = []
    public init(_ annotations: [Annotation] = []) { self.annotations = annotations }
    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }
    public mutating func set(_ value: [Annotation]) {
        guard value != annotations else { return }
        undoStack.append(annotations)
        if undoStack.count > 100 { undoStack.removeFirst() }
        annotations = value; redoStack = []
    }
    public mutating func append(_ annotation: Annotation) { set(annotations + [annotation]) }
    public mutating func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(annotations); annotations = previous
    }
    public mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(annotations); annotations = next
    }
}
