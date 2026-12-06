// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import Foundation
import XCTest

@testable import NightCaptureCore

/// The shared fixture `test/fixtures/epochs_v1.json`, which every
/// implementation of the package must match.
final class EpochFixtureTests: XCTestCase {
  private struct Fixture: Decodable {
    let version: Int
    let cases: [Case]
  }

  private struct Case: Decodable {
    let name: String
    let epochs: [EpochCase]
  }

  private struct EpochCase: Decodable {
    let accel: [[Double]]
    let audio: [[Float]]
    let expect: Expect
  }

  private struct Expect: Decodable {
    let activity: Double
    let moves: Int
    let levelMean: Double
    let levelPeak: Double
  }

  func testFixture() throws {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()  // NightCaptureCoreTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // forge_night_capture (Swift)
      .deletingLastPathComponent()  // ios
      .deletingLastPathComponent()  // the Flutter package
      .appendingPathComponent("test/fixtures/epochs_v1.json")
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    XCTAssertEqual(fixture.version, NightLog.version)
    XCTAssertFalse(fixture.cases.isEmpty)
    for testCase in fixture.cases {
      var builder = EpochBuilder()
      for (i, epochCase) in testCase.epochs.enumerated() {
        for run in epochCase.accel {
          for _ in 0..<Int(run[0]) { builder.addAcceleration(x: run[1], y: run[2], z: run[3]) }
        }
        for buffer in epochCase.audio {
          builder.addBuffer(meanSquare: Level.meanSquare(buffer))
        }
        let epoch = builder.take(i: i)
        let expect = epochCase.expect
        let at = "\(testCase.name), epoch \(i)"
        XCTAssertEqual(NightLog.number(epoch.activity, 4), String(expect.activity), at)
        XCTAssertEqual(epoch.moves, expect.moves, at)
        XCTAssertEqual(NightLog.number(epoch.levelMean, 1), String(expect.levelMean), at)
        XCTAssertEqual(NightLog.number(epoch.levelPeak, 1), String(expect.levelPeak), at)
      }
    }
  }
}
