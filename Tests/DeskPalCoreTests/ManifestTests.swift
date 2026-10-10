import XCTest
@testable import DeskPalCore

final class ManifestTests: XCTestCase {
    func testDecodesFullManifest() throws {
        let json = """
        {
          "formatVersion": 1, "id": "jp.example.neko", "name": "ねこ", "version": "1.0.0", "author": "a",
          "spriteSize": { "width": 128, "height": 128 }, "displayScale": 1.0,
          "anchor": { "x": 64, "y": 2 }, "facing": "right",
          "hitInset": { "top": 10, "left": 20, "bottom": 0, "right": 20 },
          "animations": {
            "idle": { "path": "sprites/idle", "fps": 6, "loop": true },
            "walk": { "path": "sprites/walk", "fps": 10, "loop": true },
            "drag": { "path": "sprites/drag", "fps": 8, "loop": true },
            "fall": { "path": "sprites/fall", "fps": 8, "loop": true }
          },
          "poses": [
            { "name": "wave", "path": "sprites/pose/wave", "fps": 8, "loop": false, "weight": 3 },
            { "name": "sit", "path": "sprites/pose/sit", "fps": 4, "loop": true, "duration": [3, 8], "weight": 1 }
          ],
          "behavior": { "walkSpeed": 60, "idleDuration": [2, 6], "walkDistance": [100, 400], "poseProbability": 0.3 }
        }
        """
        let manifest = try JSONDecoder().decode(CharacterManifest.self, from: Data(json.utf8))
        XCTAssertEqual(manifest.id, "jp.example.neko")
        XCTAssertEqual(manifest.anchor, Point(x: 64, y: 2))
        XCTAssertEqual(manifest.poses?[1].duration, 3...8)
        XCTAssertEqual(manifest.behavior?.idleDuration, 2...6)
        XCTAssertEqual(manifest.allAnimations.map(\.key), ["drag", "fall", "idle", "walk", "pose.wave", "pose.sit"])
    }

    func testOptionalKeysCanBeOmitted() throws {
        let json = """
        { "formatVersion": 1, "id": "a", "name": "a",
          "spriteSize": { "width": 8, "height": 8 }, "anchor": { "x": 4, "y": 0 },
          "animations": { "idle": { "path": "i", "fps": 1, "loop": true } } }
        """
        let manifest = try JSONDecoder().decode(CharacterManifest.self, from: Data(json.utf8))
        XCTAssertNil(manifest.poses)
        XCTAssertNil(manifest.facing)
        XCTAssertNil(manifest.behavior)
    }

    func testBrokenJSONFails() {
        XCTAssertThrowsError(try JSONDecoder().decode(CharacterManifest.self, from: Data("{ \"id\": ".utf8)))
    }

    func testReversedDurationFails() {
        let json = """
        { "name": "sit", "path": "p", "fps": 4, "loop": true, "duration": [8, 3] }
        """
        XCTAssertThrowsError(try JSONDecoder().decode(PoseSpec.self, from: Data(json.utf8)))
    }

    func testBehaviorOverridesApplyOnlyGivenKeys() {
        var overrides = BehaviorOverrides()
        overrides.walkSpeed = 90
        let params = BehaviorParams.default.applying(overrides)
        XCTAssertEqual(params.walkSpeed, 90)
        XCTAssertEqual(params.idleDuration, BehaviorParams.default.idleDuration)
    }
}
