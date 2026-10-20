import Foundation
import XCTest
@testable import CaptureCore

final class ReviewRegressionTests: XCTestCase {
    func testClosedPenLoopCommitsWhenItContainsMovement() {
        let a = UnitPoint(x: 0.1, y: 0.1)
        let loop = Annotation(tool: .pen, points: [a, UnitPoint(x: 0.8, y: 0.1), UnitPoint(x: 0.8, y: 0.8), a])
        XCTAssertTrue(loop.isValid)
        XCTAssertTrue(loop.canCommitGesture)
    }

    func testUnmovedAndInvalidGesturesDoNotCommit() {
        let a = UnitPoint(x: 0.5, y: 0.5)
        XCTAssertFalse(Annotation(tool: .pen, points: [a, a, a]).canCommitGesture)
        XCTAssertFalse(Annotation(tool: .arrow, points: [a, a]).canCommitGesture)
        XCTAssertFalse(Annotation(tool: .pen, points: [a, UnitPoint(x: .nan, y: 0)]).canCommitGesture)
        XCTAssertTrue(Annotation(tool: .text, points: [a], text: "note").canCommitGesture)
    }

    func testNullFilenameFailsBeforeCreatingAnyOutput() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertThrowsError(try VerifiedFileWriter.write(Data([1]), to: root, filename: "a\0b.png")) {
            XCTAssertEqual($0 as? CaptureError, .invalidData)
        }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    func testConcurrentPublicationDoesNotReplaceAnotherWinner() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for round in 0..<30 {
            let destination = root.appendingPathComponent(String(round))
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            let lock = NSLock()
            var winners: [Data] = []
            DispatchQueue.concurrentPerform(iterations: 16) { index in
                let bytes = Data(repeating: UInt8(index + 1), count: 8192)
                do {
                    _ = try VerifiedFileWriter.write(bytes, to: destination, filename: "same.png")
                    lock.lock(); winners.append(bytes); lock.unlock()
                } catch { }
            }
            XCTAssertEqual(winners.count, 1, "round \(round)")
            XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent("same.png")), try XCTUnwrap(winners.first))
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: destination.path), ["same.png"])
        }
    }
}

// Made with 💛 by Sean Digital — www.seanguillermo.com
