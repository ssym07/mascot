import CoreGraphics
import Foundation
import XCTest
@testable import DeskPalCore

final class KitsuneAssetTests: XCTestCase {
    func testBundledFoxLoadsWithUnclippedGroundedFrames() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let directory = root.appendingPathComponent("DeskPal/Resources/Characters")
        let repository = CharacterRepository(bundledDirectory: directory,
                                              userDirectory: root.appendingPathComponent("build/no-user-characters"))
        let result = repository.scan()
        let summary = try XCTUnwrap(result.characters.first { $0.id == "jp.sasayama.kitsune" }, "\(result.failures)")
        let fox = try repository.load(summary)
        XCTAssertEqual(fox.manifest.poses?.first { $0.name == "yawn" }?.loop, false)
        for key in ["idle", "walk", "run", "drag", "fall", "land", "pose.sit", "pose.yawn", "pose.teleport", "teleportIn"] {
            let frames = fox.atlas.frames(for: key)
            XCTAssertFalse(frames.isEmpty, key)
            for (index, image) in frames.enumerated() {
                let w = image.width, h = image.height
                let ctx = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                                 bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
                let bytes = try XCTUnwrap(ctx.data).assumingMemoryBound(to: UInt8.self)
                var lastRow = -1
                for y in 0..<h {
                    for x in 0..<w where bytes[(y * w + x) * 4 + 3] > 160 {
                        lastRow = max(lastRow, y)
                        XCTAssertTrue(x > 1 && x < w - 2 && y > 1 && y < h - 2,
                                      "\(key)[\(index)] touches canvas edge")
                    }
                }
                let teleport = key == "pose.teleport" || key == "teleportIn"
                if teleport {
                    if (key == "pose.teleport" && index == frames.count - 1) || (key == "teleportIn" && index == 0) {
                        XCTAssertTrue((0..<(w * h)).allSatisfy { bytes[$0 * 4 + 3] == 0 }, "移動の前後は完全に透明")
                    }
                } else {
                    XCTAssertGreaterThan(lastRow, 0)
                }
                if ["idle", "walk", "land", "pose.sit", "pose.yawn"].contains(key) {
                    let footY = h - 1 - lastRow
                    XCTAssertEqual(Double(footY), fox.manifest.anchor.y, accuracy: 1,
                                   "\(key)[\(index)] must meet the floor")
                }
            }
        }
    }
}
