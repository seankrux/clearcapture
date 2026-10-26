import Foundation

public struct UnitPoint: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
    public var isValid: Bool { x.isFinite && y.isFinite && (0...1).contains(x) && (0...1).contains(y) }
}

public enum AnnotationTool: String, CaseIterable, Codable, Sendable {
    case arrow, rectangle, pen, text, redact
    public var title: String { rawValue.capitalized }
    public var symbol: String {
        switch self {
        case .arrow: return "arrow.up.right"
        case .rectangle: return "rectangle"
        case .pen: return "pencil.tip"
        case .text: return "textformat"
        case .redact: return "rectangle.fill"
        }
    }
}

public enum InkColor: String, CaseIterable, Codable, Sendable {
    case red, orange, green, blue, black, white
    public var rgb: (Double, Double, Double) {
        switch self {
        case .red: return (0.9, 0.12, 0.15)
        case .orange: return (1, 0.5, 0)
        case .green: return (0.1, 0.65, 0.3)
        case .blue: return (0.1, 0.4, 0.95)
        case .black: return (0, 0, 0)
        case .white: return (1, 1, 1)
        }
    }
}

public struct Annotation: Identifiable, Codable, Equatable, Sendable {
    public static let maximumTextBytes = 4096
    public var id: UUID
    public var tool: AnnotationTool
    public var points: [UnitPoint]
    public var color: InkColor
    public var width: Double
    public var text: String
    public init(id: UUID = UUID(), tool: AnnotationTool, points: [UnitPoint],
                color: InkColor = .red, width: Double = 6, text: String = "") {
        self.id = id; self.tool = tool; self.points = points
        self.color = color; self.width = width; self.text = text
    }
    public var canCommitGesture: Bool {
        guard isValid else { return false }
        if tool == .text { return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard let first = points.first else { return false }
        if tool == .pen { return points.dropFirst().contains { $0 != first } }
        if tool == .rectangle || tool == .redact {
            guard let last = points.last else { return false }
            return first.x != last.x && first.y != last.y
        }
        return first != points.last
    }
    public var isValid: Bool {
        let minimum = tool == .text ? 1 : 2
        return (minimum...20_000).contains(points.count) && points.allSatisfy(\.isValid)
            && width.isFinite && (1...256).contains(width) && text.utf8.count <= Self.maximumTextBytes
    }
}

// Made with 💛 by Sean Digital — www.seanguillermo.com
