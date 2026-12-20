import LumeCore
import XCTest

final class RecipeTests: XCTestCase {
    func testLooks() {
        XCTAssertEqual(Look.all.count, 32)
        XCTAssertEqual(Set(Look.all.map(\.name)).count, 32)
        XCTAssertEqual(Set(Look.all.map(\.group)).count, 8)
        XCTAssertEqual(Set(Look.all.map(\.values)).count, 32)
        XCTAssertEqual(Look.all.filter { !$0.premium }.count, 8)
    }

    func testFaceIsolationAndLimits() {
        var edit = Recipe()
        edit.set(.skin, 110)
        edit.set(.brightness, -120)
        XCTAssertEqual(edit.get(.brightness), -100)
        XCTAssertEqual(edit.get(.skin), 100)
        XCTAssertFalse(edit.needsPremium)
        edit.set(.skin, 35, face: 1)
        XCTAssertEqual(edit.get(.skin, face: 1), 35)
        XCTAssertEqual(edit.get(.skin), 100)
        XCTAssertTrue(edit.needsPremium)
    }

    func testHistoryRoundTripAndBranch() throws {
        var timeline = Timeline()
        for value in 1...50 {
            let previous = timeline.current
            timeline.current.set(.contrast, Double(value))
            timeline.commit(previous)
        }
        XCTAssertEqual(timeline.past.count, 40)
        let data = try JSONEncoder().encode(timeline)
        var restored = try JSONDecoder().decode(Timeline.self, from: data)
        restored.undo()
        XCTAssertEqual(restored.current.get(.contrast), 49)
        restored.redo()
        XCTAssertEqual(restored.current, timeline.current)
        restored.undo()
        let previous = restored.current
        restored.current.look = "Pearl"
        restored.commit(previous)
        XCTAssertTrue(restored.future.isEmpty)
        XCTAssertTrue(restored.current.needsPremium)
    }

    func testProfilesExcludeMediaSpecificProperties() {
        var source = Recipe()
        source.start = 0.3
        source.points = [CGPoint(x: 0.1, y: 0.4)]
        source.set(.eyes, 60, face: 2)
        source.set(.skin, 40)
        source.look = "Honey"
        var next = Recipe()
        next.turns = 2
        next.apply(source.style)
        XCTAssertEqual(next.turns, 2)
        XCTAssertTrue(next.points.isEmpty)
        XCTAssertEqual(next.start, 0)
        XCTAssertEqual(next.get(.skin), 40)
        XCTAssertEqual(next.get(.eyes, face: 2), 0)
        XCTAssertEqual(next.look, "Honey")
    }
}
