import CoreMedia
import XCTest
@testable import LivePhotoKit

final class ClipWindowResolverTests: XCTestCase {
    func testDefaultTimestampStartsAtZero() throws {
        let clip = try ClipWindowResolver.resolve(
            assetDuration: CMTime(seconds: 8, preferredTimescale: 600),
            stillTimeSeconds: 0,
            targetDurationSeconds: 3
        )
        XCTAssertEqual(clip.startSeconds, 0, accuracy: 0.0001)
        XCTAssertEqual(clip.endSeconds, 3, accuracy: 0.0001)
        XCTAssertEqual(clip.stillImageOffsetSeconds, 0, accuracy: 0.0001)
    }

    func testMidpointCentersClip() throws {
        let clip = try ClipWindowResolver.resolve(
            assetDuration: CMTime(seconds: 10, preferredTimescale: 600),
            stillTimeSeconds: 5,
            targetDurationSeconds: 3
        )
        XCTAssertEqual(clip.startSeconds, 3.5, accuracy: 0.0001)
        XCTAssertEqual(clip.endSeconds, 6.5, accuracy: 0.0001)
        XCTAssertEqual(clip.stillImageOffsetSeconds, 1.5, accuracy: 0.0001)
    }

    func testEndClampKeepsRequestedDurationWhenPossible() throws {
        let clip = try ClipWindowResolver.resolve(
            assetDuration: CMTime(seconds: 8, preferredTimescale: 600),
            stillTimeSeconds: 7.5,
            targetDurationSeconds: 3
        )
        XCTAssertEqual(clip.startSeconds, 5, accuracy: 0.0001)
        XCTAssertEqual(clip.endSeconds, 8, accuracy: 0.0001)
        XCTAssertEqual(clip.stillImageOffsetSeconds, 2.5, accuracy: 0.0001)
    }

    func testShortAssetUsesAvailableDuration() throws {
        let clip = try ClipWindowResolver.resolve(
            assetDuration: CMTime(seconds: 2, preferredTimescale: 600),
            stillTimeSeconds: 0.5,
            targetDurationSeconds: 3
        )
        XCTAssertEqual(clip.startSeconds, 0, accuracy: 0.0001)
        XCTAssertEqual(clip.endSeconds, 2, accuracy: 0.0001)
        XCTAssertEqual(clip.stillImageOffsetSeconds, 0.5, accuracy: 0.0001)
    }
}
