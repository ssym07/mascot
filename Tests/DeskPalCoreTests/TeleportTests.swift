import CoreGraphics
import XCTest
@testable import DeskPalCore

final class TeleportTests: XCTestCase {
    func testTeleportMovesBetweenAnimationPhasesOnlyOnCompletion() {
        var rng = SeededRandomSource(seed: 1)
        var params = BehaviorParams()
        params.poseProbability = 1
        let engine = BehaviorEngine(params: params, poses: [PoseSpec(name: "teleport", path: "pose/teleport", fps: 24, loop: false)])
        let start = engine.step(.idle(remaining: 0), dt: 0.1, animationFinished: false, rng: &rng)
        XCTAssertEqual(start, .teleport(.disappearing))
        XCTAssertEqual(engine.step(start, dt: 10, animationFinished: false, rng: &rng), start)
        let arrival = engine.step(start, dt: 0.1, animationFinished: true, rng: &rng)
        XCTAssertEqual(arrival, .teleport(.appearing))
        XCTAssertEqual(arrival.animationKey, AnimationKey.teleportIn)
        guard case .idle = engine.step(arrival, dt: 0.1, animationFinished: true, rng: &rng) else {
            return XCTFail("出現終了後は待機に戻る")
        }
        let dragged = PetState.dragged(grabOffset: .zero)
        XCTAssertEqual(engine.step(dragged, dt: 1, animationFinished: true, rng: &rng), dragged)
    }

    func testDestinationStaysOnCurrentScreenAndAwayFromOrigin() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let manifest = try CharacterRepository.validate(packageURL: root.appendingPathComponent("DeskPal/Resources/Characters/kitsune.deskpal"))
        let geometry = SpriteGeometry(manifest: manifest, backingScale: 2)
        let screen = CGRect(x: -1600, y: 80, width: 1440, height: 900)
        var rng = SeededRandomSource(seed: 42)
        for facing in [Facing.left, .right] {
            for x in stride(from: screen.minX + 160, to: screen.maxX - 160, by: 80) {
                let origin = CGPoint(x: x, y: screen.minY)
                let target = try XCTUnwrap(TeleportDestination.pick(from: origin, visibleFrame: screen, geometry: geometry, facing: facing, rng: &rng))
                XCTAssertGreaterThanOrEqual(abs(target.x - x), 119.99)
                XCTAssertEqual(target.y, screen.minY)
                let rect = CGRect(origin: geometry.windowOrigin(foot: target, facing: facing), size: geometry.windowSize)
                XCTAssertGreaterThanOrEqual(rect.minX, screen.minX - 0.001)
                XCTAssertLessThanOrEqual(rect.maxX, screen.maxX + 0.001)
            }
        }
        XCTAssertNil(TeleportDestination.pick(from: .zero, visibleFrame: CGRect(x: 0, y: 0, width: 100, height: 100), geometry: geometry, facing: .right, rng: &rng))
    }
}
