import XCTest
@testable import DeskPalCore

final class ScreenLayoutTests: XCTestCase {
    /// メイン（Dockで床が70上がっている）と、その右に下端をそろえて置いた外部ディスプレイ
    private let main = ScreenArea(frame: CGRect(x: 0, y: 0, width: 1000, height: 800),
                                  visibleFrame: CGRect(x: 0, y: 70, width: 1000, height: 705),
                                  backingScale: 2)
    private let external = ScreenArea(frame: CGRect(x: 1000, y: 0, width: 1200, height: 900),
                                      visibleFrame: CGRect(x: 1000, y: 0, width: 1200, height: 875),
                                      backingScale: 1)
    private let physics = Physics()

    func testSingleScreenIsTheVisibleFrame() {
        let bounds = ScreenLayout.bounds(current: 0, in: [main], characterHeight: 100)
        XCTAssertEqual(bounds.platforms, [Platform(minX: 0, maxX: 1000, y: 70)])
        XCTAssertEqual(bounds.minX, 0)
        XCTAssertEqual(bounds.maxX, 1000)
        XCTAssertEqual(bounds.maxFootY, 675)
    }

    func testAdjacentScreenIsIncluded() {
        let bounds = ScreenLayout.bounds(current: 0, in: [main, external], characterHeight: 100)
        XCTAssertEqual(bounds.maxX, 2200)
        XCTAssertEqual(bounds.floorY(atX: 500), 70)
        XCTAssertEqual(bounds.floorY(atX: 1500), 0)
    }

    func testScreenTooHighIsNotIncluded() {
        var high = external
        high.frame.origin.y = 500
        high.visibleFrame.origin.y = 500
        let bounds = ScreenLayout.bounds(current: 0, in: [main, high], characterHeight: 100)
        XCTAssertEqual(bounds.maxX, 1000)
    }

    func testDetachedScreenIsNotIncluded() {
        var far = external
        far.frame.origin.x = 1300
        far.visibleFrame.origin.x = 1300
        let bounds = ScreenLayout.bounds(current: 0, in: [main, far], characterHeight: 100)
        XCTAssertEqual(bounds.maxX, 1000)
    }

    func testScreenIndexPrefersCurrentScreen() {
        let screens = [main, external]
        XCTAssertEqual(ScreenLayout.screenIndex(containing: CGPoint(x: 999, y: 70), in: screens, current: 1), 0)
        XCTAssertEqual(ScreenLayout.screenIndex(containing: CGPoint(x: 1000, y: 70), in: screens, current: 0), 1)
        XCTAssertNil(ScreenLayout.screenIndex(containing: CGPoint(x: 500, y: 2000), in: screens, current: nil))
    }

    func testWalkingOffTheEdgeIsALedge() {
        let bounds = ScreenLayout.bounds(current: 0, in: [main, external], characterHeight: 100)
        XCTAssertEqual(physics.footing(atX: 999, footY: 70, bounds: bounds), .ground)
        XCTAssertEqual(physics.footing(atX: 1001, footY: 70, bounds: bounds), .ledge)
    }

    func testWalkingTowardAHigherFloorIsAStep() {
        let bounds = ScreenLayout.bounds(current: 1, in: [main, external], characterHeight: 100)
        XCTAssertEqual(physics.footing(atX: 999, footY: 0, bounds: bounds), .step(height: 70))
    }

    /// 外部ディスプレイからDockの段差を跳んでメインに戻れる
    func testStepJumpLandsOnTheHigherFloor() {
        let bounds = ScreenLayout.bounds(current: 1, in: [main, external], characterHeight: 100)
        var foot = CGPoint(x: 1001, y: 0)
        var velocity = physics.stepJumpVelocity(height: 70, direction: .left)
        for _ in 0..<300 {
            let r = physics.fall(foot: foot, velocity: velocity, dt: 1.0 / 30, bounds: bounds, halfWidth: 32)
            foot = r.foot
            velocity = r.velocity
            if r.landed {
                XCTAssertEqual(foot.y, 70)
                XCTAssertLessThan(foot.x, 1000)
                return
            }
        }
        XCTFail("着地しなかった")
    }

    /// 低い床の上で投げられても、段差の側面を抜けて高い床の下に入り込まない
    func testFallDoesNotPassThroughTheStepSide() {
        let bounds = ScreenLayout.bounds(current: 1, in: [main, external], characterHeight: 100)
        let r = physics.fall(foot: CGPoint(x: 1005, y: 10), velocity: CGVector(dx: -600, dy: 0),
                             dt: 1.0 / 30, bounds: bounds, halfWidth: 32)
        XCTAssertGreaterThanOrEqual(r.foot.x, 1000)
    }
}
