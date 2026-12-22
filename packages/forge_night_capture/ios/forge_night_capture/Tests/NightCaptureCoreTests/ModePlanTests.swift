// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import XCTest

@testable import NightCaptureCore

final class ModePlanTests: XCTestCase {
  /// A night that began in front, whose engine ran on through its first
  /// change unless it [stops].
  private func night(stops: Bool = false) -> ModePlan {
    var plan = ModePlan()
    XCTAssertEqual(plan.due(at: 0, inFront: true), .measurement)
    plan.change(to: .measurement, at: 0)
    if stops {
      plan.stopped()
      plan.started(in: .measurement)
    }
    return plan
  }

  func testCutsOnceTheFirstChangeSettled() {
    let plan = night()
    XCTAssertFalse(plan.cuts(at: 0.9))
    XCTAssertTrue(plan.cuts(at: 1))
    XCTAssertNil(plan.due(at: 1, inFront: true))
  }

  func testSoundsChangeItAtOnceAndBackAfterTheRelease() {
    var plan = night()
    plan.setPlaying(true, at: 100)
    XCTAssertFalse(plan.cuts(at: 100))
    XCTAssertEqual(plan.due(at: 100, inFront: true), .playback)
    plan.change(to: .playback, at: 100)
    XCTAssertNil(plan.due(at: 100, inFront: true))

    plan.setPlaying(false, at: 200)
    XCTAssertNil(plan.due(at: 202.9, inFront: true))
    XCTAssertFalse(plan.cuts(at: 202.9))
    XCTAssertEqual(plan.due(at: 203, inFront: true), .measurement)
    plan.change(to: .measurement, at: 203)
    XCTAssertFalse(plan.cuts(at: 203.9))
    XCTAssertTrue(plan.cuts(at: 204))
  }

  func testQuickTapsMakeOneChange() {
    var plan = night()
    var changes: [SessionMode] = []
    func follow(_ at: Double) {
      guard let mode = plan.due(at: at, inFront: true) else { return }
      plan.change(to: mode, at: at)
      changes.append(mode)
    }
    // nil: the release of an earlier stop comes due among the taps.
    let taps: [(Double, Bool?)] = [
      (10, true), (10.4, false), (10.8, true), (11, false), (12, true), (13.4, nil), (14, nil),
      (14.5, false),
    ]
    for (at, playing) in taps {
      if let playing { plan.setPlaying(playing, at: at) }
      follow(at)
    }
    XCTAssertEqual(changes, [.playback])
    follow(17.5)
    XCTAssertEqual(changes, [.playback, .measurement])
  }

  func testInTheBackgroundItChangesWhenTheEngineRunsOn() {
    var plan = night()
    plan.setPlaying(true, at: 50)
    XCTAssertEqual(plan.due(at: 50, inFront: false), .playback)
    plan.change(to: .playback, at: 50)
    plan.setPlaying(false, at: 900)
    XCTAssertEqual(plan.due(at: 903, inFront: false), .measurement)
  }

  func testInTheBackgroundItWaitsWhenTheEngineStops() {
    var plan = night(stops: true)
    plan.setPlaying(true, at: 50)
    XCTAssertNil(plan.due(at: 50, inFront: false))
    XCTAssertTrue(plan.waits(at: 50, inFront: false))
    XCTAssertEqual(plan.due(at: 60, inFront: true), .playback)
    plan.change(to: .playback, at: 60)
    plan.stopped()
    plan.started(in: .playback)
    plan.setPlaying(false, at: 900)
    XCTAssertNil(plan.due(at: 903, inFront: false))
    XCTAssertTrue(plan.waits(at: 903, inFront: false))
    XCTAssertFalse(plan.cuts(at: 903))
    XCTAssertEqual(plan.due(at: 5000, inFront: true), .measurement)
  }

  func testAChangeNotSettledYetSaysNothing() {
    var plan = night()
    plan.setPlaying(true, at: 0.5)
    XCTAssertNil(plan.due(at: 0.5, inFront: false))
    XCTAssertEqual(plan.due(at: 1, inFront: false), .playback)
  }

  func testAnEngineStartsInTheModeWantedThen() {
    var plan = night()
    XCTAssertEqual(plan.wanted(at: 40), .measurement)
    plan.setPlaying(true, at: 50)
    XCTAssertEqual(plan.wanted(at: 50), .playback)
    plan.started(in: .playback)
    XCTAssertNil(plan.due(at: 50, inFront: true))
    plan.setPlaying(false, at: 60)
    XCTAssertEqual(plan.wanted(at: 61), .playback)
    XCTAssertEqual(plan.wanted(at: 63), .measurement)
  }

  func testARefusedPlaybackIsTriedAgainLaterEachTime() {
    var plan = night()
    plan.setPlaying(true, at: 65)
    plan.refused(at: 65)
    XCTAssertEqual(plan.mode, .measurement)
    XCTAssertFalse(plan.cuts(at: 70))
    // Taps within the wait do not try either.
    plan.setPlaying(false, at: 70)
    plan.setPlaying(true, at: 71)
    XCTAssertNil(plan.due(at: 89, inFront: true))
    XCTAssertEqual(plan.wanted(at: 89), .measurement)
    XCTAssertEqual(plan.due(at: 90, inFront: true), .playback)
    plan.refused(at: 90)
    XCTAssertNil(plan.due(at: 149, inFront: true))
    XCTAssertEqual(plan.due(at: 150, inFront: true), .playback)
    plan.refused(at: 150)
    XCTAssertNil(plan.due(at: 269, inFront: true))
    XCTAssertEqual(plan.due(at: 270, inFront: true), .playback)

    plan.setPlaying(false, at: 280)
    XCTAssertTrue(plan.cuts(at: 280))
  }
}
