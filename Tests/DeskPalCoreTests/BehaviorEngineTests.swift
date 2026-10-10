import XCTest
@testable import DeskPalCore

final class BehaviorEngineTests: XCTestCase {
    private let wave = PoseSpec(name: "wave", path: "p", fps: 8, loop: false, weight: 3)
    private let sit = PoseSpec(name: "sit", path: "p", fps: 4, loop: true, weight: 1, duration: 3...8)

    private func engine(poseProbability: Double, poses: [PoseSpec]) -> BehaviorEngine {
        var params = BehaviorParams.default
        params.poseProbability = poseProbability
        return BehaviorEngine(params: params, poses: poses)
    }

    func testIdleCountsDown() {
        var rng = SeededRandomSource(seed: 1)
        let next = engine(poseProbability: 0, poses: []).step(.idle(remaining: 1), dt: 0.25, animationFinished: false, rng: &rng)
        XCTAssertEqual(next, .idle(remaining: 0.75))
    }

    func testIdleEndsInWalkWithoutPoses() {
        var rng = SeededRandomSource(seed: 1)
        let next = engine(poseProbability: 1, poses: []).step(.idle(remaining: 0.1), dt: 0.2, animationFinished: false, rng: &rng)
        guard case .walk(_, let distance, .walk) = next else { return XCTFail("\(next)") }
        XCTAssertTrue(BehaviorParams.default.walkDistance.contains(Double(distance)))
    }

    func testNeverRunsWithoutRunAnimation() {
        var rng = SeededRandomSource(seed: 3)
        var params = BehaviorParams.default
        params.poseProbability = 0
        params.runProbability = 1
        let e = BehaviorEngine(params: params, poses: [], canRun: false)
        for _ in 0..<50 {
            guard case .walk(_, _, .walk) = e.step(.idle(remaining: 0), dt: 0.1, animationFinished: false, rng: &rng) else {
                return XCTFail()
            }
        }
    }

    func testRunsWhenAllowed() {
        var rng = SeededRandomSource(seed: 3)
        var params = BehaviorParams.default
        params.poseProbability = 0
        params.runProbability = 1
        let e = BehaviorEngine(params: params, poses: [], canRun: true)
        let next = e.step(.idle(remaining: 0), dt: 0.1, animationFinished: false, rng: &rng)
        guard case .walk(_, let distance, .run) = next else { return XCTFail("\(next)") }
        XCTAssertTrue(params.runDistance.contains(Double(distance)))
        XCTAssertEqual(next.animationKey, "run")
    }

    func testRunUsesRunSpeed() {
        var rng = SeededRandomSource(seed: 1)
        var params = BehaviorParams.default
        params.runSpeed = 150
        let e = BehaviorEngine(params: params, poses: [], canRun: true)
        let next = e.step(.walk(direction: .right, remainingDistance: 400, gait: .run), dt: 1, animationFinished: false, rng: &rng)
        XCTAssertEqual(next, .walk(direction: .right, remainingDistance: 250, gait: .run))
    }

    func testIdleEndsInPoseWhenProbabilityIsOne() {
        var rng = SeededRandomSource(seed: 1)
        let next = engine(poseProbability: 1, poses: [wave, sit]).step(.idle(remaining: 0), dt: 0.1, animationFinished: false, rng: &rng)
        switch next {
        case .pose("wave", nil): break
        case .pose("sit", let remaining?): XCTAssertTrue((3...8).contains(remaining))
        default: XCTFail("\(next)")
        }
    }

    func testWeightedPickFollowsWeights() {
        var rng = SeededRandomSource(seed: 42)
        let e = engine(poseProbability: 1, poses: [wave, sit])
        var counts: [String: Int] = [:]
        for _ in 0..<4000 {
            counts[e.pickPose(rng: &rng)!.name, default: 0] += 1
        }
        let ratio = Double(counts["wave", default: 0]) / 4000
        XCTAssertEqual(ratio, 0.75, accuracy: 0.03)
    }

    func testZeroWeightPoseIsNeverPicked() {
        var rng = SeededRandomSource(seed: 7)
        var never = wave
        never.weight = 0
        let e = engine(poseProbability: 1, poses: [never, sit])
        for _ in 0..<200 { XCTAssertEqual(e.pickPose(rng: &rng)?.name, "sit") }
    }

    func testWalkEndsWhenDistanceIsUsedUp() {
        var rng = SeededRandomSource(seed: 1)
        let e = engine(poseProbability: 0, poses: [])
        let walking = e.step(.walk(direction: .left, remainingDistance: 100), dt: 1, animationFinished: false, rng: &rng)
        XCTAssertEqual(walking, .walk(direction: .left, remainingDistance: 40))
        let done = e.step(walking, dt: 1, animationFinished: false, rng: &rng)
        guard case .idle = done else { return XCTFail("\(done)") }
    }

    func testOneShotPoseEndsWhenAnimationFinishes() {
        var rng = SeededRandomSource(seed: 1)
        let e = engine(poseProbability: 0, poses: [wave])
        XCTAssertEqual(e.step(.pose(name: "wave", remaining: nil), dt: 0.1, animationFinished: false, rng: &rng),
                       .pose(name: "wave", remaining: nil))
        guard case .idle = e.step(.pose(name: "wave", remaining: nil), dt: 0.1, animationFinished: true, rng: &rng) else {
            return XCTFail()
        }
    }

    func testLoopingPoseEndsByTime() {
        var rng = SeededRandomSource(seed: 1)
        let e = engine(poseProbability: 0, poses: [sit])
        guard case .idle = e.step(.pose(name: "sit", remaining: 0.05), dt: 0.1, animationFinished: false, rng: &rng) else {
            return XCTFail()
        }
    }

    func testLandEndsWhenAnimationFinishes() {
        var rng = SeededRandomSource(seed: 1)
        let e = engine(poseProbability: 0, poses: [])
        XCTAssertEqual(e.step(.land, dt: 0.1, animationFinished: false, rng: &rng), .land)
        guard case .idle = e.step(.land, dt: 0.1, animationFinished: true, rng: &rng) else { return XCTFail() }
    }

    func testDraggedAndFallAreLeftToController() {
        var rng = SeededRandomSource(seed: 1)
        let e = engine(poseProbability: 0, poses: [])
        let dragged = PetState.dragged(grabOffset: CGVector(dx: 1, dy: 2))
        XCTAssertEqual(e.step(dragged, dt: 1, animationFinished: true, rng: &rng), dragged)
    }

    /// シードが同じなら遷移の列も同じ
    func testSameSeedGivesSameSequence() {
        func run() -> [PetState] {
            var rng = SeededRandomSource(seed: 2024)
            let e = engine(poseProbability: 0.5, poses: [wave, sit])
            var state = PetState.idle(remaining: 0)
            var history: [PetState] = []
            for _ in 0..<300 {
                state = e.step(state, dt: 1.0 / 30, animationFinished: true, rng: &rng)
                history.append(state)
            }
            return history
        }
        XCTAssertEqual(run(), run())
    }
}
