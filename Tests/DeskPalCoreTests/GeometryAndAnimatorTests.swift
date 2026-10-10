import XCTest
@testable import DeskPalCore

final class SpriteGeometryTests: XCTestCase {
    private func geometry(displayScale: Double = 1, backingScale: Double) -> SpriteGeometry {
        SpriteGeometry(manifest: CharacterManifest(
            formatVersion: 1, id: "a", name: "a",
            spriteSize: Size(width: 128, height: 128), displayScale: displayScale,
            anchor: Point(x: 40, y: 2), facing: .right,
            hitInset: Insets(top: 10, left: 20, bottom: 0, right: 30),
            animations: [:]), backingScale: backingScale)
    }

    func testRetinaHalvesPointSize() {
        XCTAssertEqual(geometry(backingScale: 2).windowSize, CGSize(width: 64, height: 64))
        XCTAssertEqual(geometry(backingScale: 1).windowSize, CGSize(width: 128, height: 128))
        XCTAssertEqual(geometry(displayScale: 2, backingScale: 2).windowSize, CGSize(width: 128, height: 128))
    }

    func testOriginFacingAssetDirection() {
        let origin = geometry(backingScale: 2).windowOrigin(foot: CGPoint(x: 500, y: 100), facing: .right)
        XCTAssertEqual(origin, CGPoint(x: 500 - 20, y: 100 - 1))
    }

    /// 左右反転しているときはアンカーの x も反転する
    func testOriginWhenMirrored() {
        let origin = geometry(backingScale: 2).windowOrigin(foot: CGPoint(x: 500, y: 100), facing: .left)
        XCTAssertEqual(origin, CGPoint(x: 500 - (128 - 40) / 2, y: 100 - 1))
    }

    func testHitRectSwapsInsetsWhenMirrored() {
        let g = geometry(backingScale: 1)
        XCTAssertEqual(g.hitRect(facing: .right), CGRect(x: 20, y: 0, width: 78, height: 118))
        XCTAssertEqual(g.hitRect(facing: .left), CGRect(x: 30, y: 0, width: 78, height: 118))
    }
}

final class SpriteAnimatorTests: XCTestCase {
    func testLoopWrapsAround() {
        var animator = SpriteAnimator(key: "walk")
        let spec = AnimationSpec(path: "", fps: 10, loop: true)
        XCTAssertEqual(animator.update(dt: 0.05, spec: spec, frameCount: 4).frameIndex, 0)
        XCTAssertEqual(animator.update(dt: 0.10, spec: spec, frameCount: 4).frameIndex, 1)
        let r = animator.update(dt: 0.30, spec: spec, frameCount: 4)
        XCTAssertEqual(r.frameIndex, 0)
        XCTAssertFalse(r.finished)
    }

    func testOneShotStopsOnLastFrame() {
        var animator = SpriteAnimator(key: "land")
        let spec = AnimationSpec(path: "", fps: 10, loop: false)
        XCTAssertFalse(animator.update(dt: 0.25, spec: spec, frameCount: 3).finished)
        let r = animator.update(dt: 0.10, spec: spec, frameCount: 3)
        XCTAssertEqual(r.frameIndex, 2)
        XCTAssertTrue(r.finished)
    }

    func testElapsedResetsOnlyWhenKeyChanges() {
        var animator = SpriteAnimator(key: "walk")
        _ = animator.update(dt: 0.3, spec: AnimationSpec(path: "", fps: 10, loop: true), frameCount: 4)
        animator.setKey("walk")
        XCTAssertEqual(animator.elapsed, 0.3, accuracy: 1e-9)
        animator.setKey("idle")
        XCTAssertEqual(animator.elapsed, 0)
    }
}
