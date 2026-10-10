import XCTest
@testable import DeskPalCore

final class HoverFadeTests: XCTestCase {
    private let rect = CGRect(x: 100, y: 100, width: 50, height: 50)

    func testFadesWhenCursorIsNear() {
        let fade = HoverFade()
        XCTAssertEqual(fade.targetAlpha(cursor: CGPoint(x: 120, y: 120), hitRect: rect, isDragging: false), fade.fadedAlpha)
        XCTAssertEqual(fade.targetAlpha(cursor: CGPoint(x: 160, y: 120), hitRect: rect, isDragging: false), fade.fadedAlpha,
                       "矩形の外でも margin 以内なら薄くする")
        XCTAssertEqual(fade.targetAlpha(cursor: CGPoint(x: 200, y: 120), hitRect: rect, isDragging: false), 1)
    }

    func testStaysOpaqueWhileDragging() {
        let fade = HoverFade()
        XCTAssertEqual(fade.targetAlpha(cursor: CGPoint(x: 120, y: 120), hitRect: rect, isDragging: true), 1)
    }

    func testFadesGraduallyOverDuration() {
        var fade = HoverFade()
        let near = CGPoint(x: 120, y: 120)
        let half = fade.update(cursor: near, hitRect: rect, isDragging: false, dt: fade.duration / 2)
        XCTAssertEqual(half, 1 - (1 - fade.fadedAlpha) / 2, accuracy: 1e-6)
        let done = fade.update(cursor: near, hitRect: rect, isDragging: false, dt: fade.duration)
        XCTAssertEqual(done, fade.fadedAlpha, "目標を通り過ぎない")
        let back = fade.update(cursor: CGPoint(x: 500, y: 500), hitRect: rect, isDragging: false, dt: 10)
        XCTAssertEqual(back, 1)
    }
}
