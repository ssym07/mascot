import XCTest
@testable import DeskPalCore

final class PhysicsTests: XCTestCase {
    private let bounds = WorldBounds(platforms: [Platform(minX: 0, maxX: 1000, y: 100)],
                                     minX: 0, maxX: 1000, maxFootY: 800)
    private let physics = Physics()

    func testFallsAndLandsOnFloor() {
        var foot = CGPoint(x: 500, y: 400)
        var velocity = CGVector.zero
        for _ in 0..<300 {
            let r = physics.fall(foot: foot, velocity: velocity, dt: 1.0 / 30, bounds: bounds, halfWidth: 32)
            foot = r.foot
            velocity = r.velocity
            if r.landed {
                XCTAssertEqual(foot.y, 100)
                XCTAssertEqual(velocity, .zero)
                return
            }
        }
        XCTFail("着地しなかった")
    }

    func testReleasedOnFloorLandsImmediately() {
        let r = physics.fall(foot: CGPoint(x: 500, y: 100), velocity: .zero, dt: 1.0 / 30, bounds: bounds, halfWidth: 32)
        XCTAssertTrue(r.landed)
        XCTAssertEqual(r.foot.y, 100)
    }

    func testFallSpeedIsCapped() {
        let r = physics.fall(foot: CGPoint(x: 500, y: 700), velocity: CGVector(dx: 0, dy: -5000),
                             dt: 0.01, bounds: bounds, halfWidth: 32)
        XCTAssertEqual(r.velocity.dy, -physics.params.maxFallSpeed)
    }

    func testThrowUpwardStopsAtCeiling() {
        let r = physics.fall(foot: CGPoint(x: 500, y: 790), velocity: CGVector(dx: 0, dy: 3000),
                             dt: 0.1, bounds: bounds, halfWidth: 32)
        XCTAssertEqual(r.foot.y, 800)
        XCTAssertLessThanOrEqual(r.velocity.dy, 0)
    }

    func testWallStopsHorizontalMotion() {
        let r = physics.fall(foot: CGPoint(x: 960, y: 500), velocity: CGVector(dx: 2000, dy: 0),
                             dt: 0.1, bounds: bounds, halfWidth: 50)
        XCTAssertEqual(r.foot.x, 950)
        XCTAssertEqual(r.velocity.dx, 0)
    }

    func testWalkTurnsAroundAtWall() {
        let r = physics.walk(footX: 948, direction: .right, speed: 60, dt: 0.1, bounds: bounds, halfWidth: 50)
        XCTAssertEqual(r.x, 950)
        XCTAssertEqual(r.direction, .left)
        let l = physics.walk(footX: 52, direction: .left, speed: 60, dt: 0.1, bounds: bounds, halfWidth: 50)
        XCTAssertEqual(l.x, 50)
        XCTAssertEqual(l.direction, .right)
    }

    func testDeltaTimeIsClamped() {
        XCTAssertEqual(Physics.clampDeltaTime(5), Physics.maxDeltaTime)
        XCTAssertEqual(Physics.clampDeltaTime(-1), 0)
        XCTAssertEqual(Physics.clampDeltaTime(0.03), 0.03)
    }

    func testVelocityTrackerUsesRecentSamples() {
        var tracker = VelocityTracker(window: 0.1)
        tracker.add(CGPoint(x: 0, y: 0), at: 0.00)
        tracker.add(CGPoint(x: 100, y: 0), at: 0.50)   // 0.0 のサンプルは捨てられる
        tracker.add(CGPoint(x: 110, y: 5), at: 0.55)
        tracker.add(CGPoint(x: 120, y: 10), at: 0.60)
        let v = tracker.velocity(at: 0.60)
        XCTAssertEqual(v.dx, 200, accuracy: 0.001)
        XCTAssertEqual(v.dy, 100, accuracy: 0.001)
    }

    func testVelocityIsZeroWhenHeldStillBeforeRelease() {
        var tracker = VelocityTracker(window: 0.1)
        tracker.add(CGPoint(x: 0, y: 0), at: 0.0)
        tracker.add(CGPoint(x: 50, y: 0), at: 0.05)
        XCTAssertEqual(tracker.velocity(at: 1.0), .zero)
    }
}
