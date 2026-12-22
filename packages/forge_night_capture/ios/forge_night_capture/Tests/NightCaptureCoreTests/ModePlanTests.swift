// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import XCTest

@testable import NightCaptureCore

/// A night's session run by the plan as `NightSession` runs it: it follows
/// after every event and whenever the microphone was heard.
private struct Night {
  var plan = ModePlan()
  var inFront = true
  /// Whether a change of mode stops the engine.
  var stops = false
  /// Every mode the session was changed to under a running engine.
  var changes: [SessionMode] = []
  /// When a change stopped the engine while the app was behind.
  var stoppedBehind: [Double] = []

  init(stops: Bool = false) {
    self.stops = stops
    _ = plan.routed(to: "speaker")
    follow(0)
  }

  mutating func follow(_ at: Double) {
    guard let mode = plan.due(at: at, inFront: inFront) else { return }
    plan.change(to: mode, at: at)
    changes.append(mode)
    guard stops else { return }
    if !inFront { stoppedBehind.append(at) }
    rebuild(at + 0.1)
  }

  /// The engine stops and is built again.
  mutating func rebuild(_ at: Double) {
    plan.stopped()
    plan.started(in: plan.wanted(at: at), at: at)
    follow(at)
  }

  /// The microphone is heard from [from] to [to], in buffers of 0.4 s.
  mutating func hear(_ from: Double, _ to: Double) {
    var at = from
    while at <= to {
      _ = plan.heard(to: at)
      follow(at)
      at += 0.4
    }
  }

  mutating func play(_ playing: Bool, _ at: Double) {
    plan.setPlaying(playing, at: at)
    follow(at)
  }

  mutating func lock(_ at: Double) {
    plan.leave()
    follow(at)
    inFront = false
  }

  mutating func open(_ at: Double) {
    inFront = true
    plan.probe()
    follow(at)
  }
}

final class ModePlanTests: XCTestCase {
  /// A night begun in front and locked a minute later.
  private func locked(stops: Bool = false) -> Night {
    var night = Night(stops: stops)
    night.hear(0, 60)
    night.lock(60)
    night.changes = []
    return night
  }

  // MARK: The round trip

  func testTheStartTakesTheSessionThroughBothChanges() {
    var night = Night()
    XCTAssertEqual(night.changes, [.measurement], "at once")
    night.hear(0, 0.9)
    XCTAssertEqual(night.changes, [.measurement], "on trial")
    night.hear(1, 5)
    XCTAssertEqual(night.changes, [.measurement, .playback, .measurement])
    XCTAssertFalse(night.plan.probing)
    XCTAssertTrue(night.plan.cuts(at: 5))
    night.hear(5, 600)
    XCTAssertEqual(night.changes.count, 3)
  }

  func testNothingIsCutUntilTheRoundTripIsOver() {
    var night = Night()
    night.hear(0, 1.3)
    XCTAssertEqual(night.plan.mode, .playback)
    XCTAssertFalse(night.plan.cuts(at: 1.3))
    night.hear(1.4, 3)
    XCTAssertEqual(night.plan.mode, .measurement)
    XCTAssertFalse(night.plan.cuts(at: 3))
  }

  func testASoundAtTheStartWaitsForOneTrialOnly() {
    var night = Night()
    night.play(true, 0.1)
    XCTAssertEqual(night.plan.mode, .measurement)
    night.hear(0.2, 60)
    XCTAssertEqual(night.changes, [.measurement, .playback])
    night.lock(60)
    night.play(false, 900)
    night.hear(900, 910)
    XCTAssertEqual(night.plan.mode, .measurement, "proven at the start")
  }

  /// Locked within the first trial, the sound must not stay quiet.
  func testASoundLockedInTheFirstTrialIsBroughtBackOnTheWayOut() {
    var night = Night()
    night.play(true, 0.1)
    night.hear(0.2, 0.6)
    night.lock(0.7)
    XCTAssertEqual(night.plan.mode, .playback)
  }

  func testAQuietNightLockedInTheSecondTrialEndsInMeasurement() {
    var night = Night()
    night.hear(0, 1.3)
    XCTAssertEqual(night.plan.mode, .playback)
    night.lock(1.4)
    XCTAssertEqual(night.plan.mode, .playback, "its trial goes on")
    night.hear(1.5, 10)
    XCTAssertEqual(night.plan.mode, .measurement)
    night.play(true, 100)
    XCTAssertEqual(night.plan.mode, .playback, "both directions proven")
  }

  func testAnEngineThatStopsWithTheFirstChangeEndsTheRoundTrip() {
    var night = Night(stops: true)
    night.hear(0.2, 60)
    XCTAssertEqual(night.changes, [.measurement])
    XCTAssertEqual(night.plan.mode, .measurement)
    XCTAssertTrue(night.plan.cuts(at: 60))
  }

  /// An engine that dies with the change is not heard up to the trial's
  /// end, however late that is looked at.
  func testAnEngineThatDiesInTheTrialProvesNothing() {
    var night = Night()
    XCTAssertNil(night.plan.heard(to: 0.9))
    night.lock(10)
    XCTAssertNil(night.plan.heard(to: 0.9))
    night.play(true, 20)
    XCTAssertEqual(night.plan.mode, .measurement)
  }

  // MARK: Locked

  func testLockedItChangesBothWaysOnceProven() {
    var night = locked()
    night.play(true, 100)
    XCTAssertEqual(night.plan.mode, .playback)
    night.hear(100, 900)
    night.play(false, 900)
    night.hear(900, 902.9)
    XCTAssertEqual(night.plan.mode, .playback)
    night.hear(903, 910)
    XCTAssertEqual(night.plan.mode, .measurement)
    XCTAssertEqual(night.changes, [.playback, .measurement])
  }

  func testRingSnoozeRingAllLocked() {
    var night = locked()
    for ring in [1000.0, 1700, 2400] {
      night.play(true, ring)
      XCTAssertEqual(night.plan.mode, .playback, "\(ring)")
      night.hear(ring, ring + 90)
      night.play(false, ring + 90)
      night.hear(ring + 90, ring + 600)
      XCTAssertEqual(night.plan.mode, .measurement, "\(ring)")
    }
  }

  func testAnAlarmOverWithinItsTrialChangesBackOnlyAfterIt() {
    var night = locked()
    night.play(true, 100)
    night.play(false, 100.2)
    XCTAssertNil(night.plan.due(at: 104, inFront: false), "not heard since")
    night.hear(103.3, 104)
    XCTAssertEqual(night.plan.mode, .measurement)
  }

  /// The first change to `playback` never happens behind.
  func testTheFirstChangeOfADirectionWaitsWhileLocked() {
    var night = Night()
    night.lock(0.5)
    night.hear(0.6, 100)
    XCTAssertEqual(night.plan.mode, .measurement)
    night.play(true, 100)
    XCTAssertEqual(night.plan.mode, .measurement)
    XCTAssertTrue(night.plan.waits(at: 100, inFront: false))
    night.open(110)
    XCTAssertEqual(night.plan.mode, .playback)
    XCTAssertFalse(night.plan.waits(at: 110, inFront: true))
  }

  /// Whatever plays when, an engine that changes stop is never made to
  /// change behind.
  func testAnEngineThatChangesStopNeverChangesWhileLocked() {
    var night = locked(stops: true)
    night.play(true, 100)
    night.hear(100, 190)
    night.play(false, 190)
    night.hear(190, 800)
    XCTAssertEqual(night.changes, [])
    XCTAssertEqual(night.plan.mode, .measurement)
    XCTAssertTrue(night.plan.cuts(at: 800))

    night.open(810)
    night.play(true, 820)
    night.hear(820, 830)
    XCTAssertEqual(night.plan.mode, .playback)
    night.lock(830)
    night.changes = []
    night.play(false, 1700)
    night.hear(1700, 2000)
    XCTAssertEqual(night.changes, [])
    XCTAssertEqual(night.plan.mode, .playback)
    XCTAssertTrue(night.plan.cuts(at: 2000), "it records on, and is cut, in the mode it has")
    XCTAssertEqual(night.stoppedBehind, [])
  }

  func testSoundsStoppedAndLockedWithinTheRelease() {
    var night = Night()
    night.hear(0, 10)
    night.play(true, 10)
    night.hear(10, 50)
    night.play(false, 50)
    night.lock(52)
    XCTAssertEqual(night.plan.mode, .playback)
    XCTAssertFalse(night.plan.cuts(at: 52))
    night.hear(52, 60)
    XCTAssertEqual(night.plan.mode, .measurement)
    XCTAssertTrue(night.plan.cuts(at: 60))
  }

  // MARK: Proofs lost

  func testAPauseWithinATrialProvesNothing() {
    var night = locked()
    night.play(true, 100)
    XCTAssertEqual(night.plan.mode, .playback)
    night.plan.paused()
    night.plan.setPlaying(false, at: 100.5)
    night.plan.started(in: night.plan.wanted(at: 200), at: 200)
    XCTAssertEqual(night.plan.mode, .measurement)
    night.hear(200, 300)
    night.play(true, 300)
    XCTAssertEqual(night.plan.mode, .measurement)
    XCTAssertTrue(night.plan.waits(at: 300, inFront: false))
  }

  func testOpeningTheAppProvesAgainWhatAPauseForgot() {
    var night = locked()
    night.plan.paused()
    night.plan.started(in: .measurement, at: 200)
    night.hear(200, 300)
    night.open(300)
    night.hear(300, 310)
    XCTAssertEqual(night.changes, [.playback, .measurement])
    night.lock(310)
    night.play(true, 400)
    XCTAssertEqual(night.plan.mode, .playback)
  }

  func testAnUnrelatedStopKeepsTheProofsForALockedAlarm() {
    var night = locked()
    night.rebuild(500)
    XCTAssertEqual(night.plan.mode, .measurement)
    night.play(true, 500.4)
    XCTAssertEqual(night.plan.mode, .measurement, "the new engine is not heard yet")
    night.hear(500.5, 502)
    XCTAssertEqual(night.plan.mode, .playback)
  }

  func testEachRouteHasItsOwnProofs() {
    var night = locked()
    XCTAssertTrue(night.plan.routed(to: "headphones"))
    XCTAssertFalse(night.plan.routed(to: "headphones"))
    night.play(true, 100)
    XCTAssertEqual(night.plan.mode, .measurement)
    night.play(false, 110)
    XCTAssertTrue(night.plan.routed(to: "speaker"))
    night.play(true, 200)
    XCTAssertEqual(night.plan.mode, .playback)
  }

  func testARouteChangedWithinATrialProvesNothing() {
    var night = locked()
    night.play(true, 100)
    _ = night.plan.routed(to: "headphones")
    night.hear(100, 110)
    night.play(false, 110)
    night.hear(110, 120)
    XCTAssertEqual(night.plan.mode, .playback, "measurement not proven here")
    night.play(true, 130)
    _ = night.plan.routed(to: "speaker")
    night.play(false, 140)
    night.hear(140, 150)
    XCTAssertEqual(night.plan.mode, .measurement, "proven at the start")
    night.play(true, 160)
    XCTAssertEqual(night.plan.mode, .measurement, "its last trial was cut short")
  }

  func testAnEngineStoppedTwiceIsNotProbedAgain() {
    var night = locked(stops: true)
    night.open(100)
    XCTAssertEqual(night.changes, [.playback], "once more, as the first may have been chance")
    night.hear(100, 110)
    XCTAssertEqual(night.plan.mode, .measurement)
    night.lock(110)
    night.open(200)
    night.hear(200, 210)
    XCTAssertEqual(night.changes, [.playback])
    XCTAssertTrue(night.plan.cuts(at: 210))
  }

  func testOpeningTheAppDoesNotQuietASound() {
    var night = locked()
    night.play(true, 100)
    night.plan.paused()
    night.plan.started(in: .playback, at: 101)
    night.hear(101, 110)
    night.changes = []
    night.open(110)
    night.hear(110, 120)
    XCTAssertEqual(night.changes, [])
  }

  // MARK: Sounds

  func testQuickTapsMakeOneChange() {
    var night = Night()
    night.hear(0, 9)
    night.changes = []
    for (at, playing) in [
      (10, true), (10.4, false), (10.8, true), (11, false), (12, true), (14.5, false),
    ] {
      night.hear(at - 0.3, at)
      night.play(playing, at)
    }
    XCTAssertEqual(night.changes, [.playback])
    night.hear(14.6, 17.4)
    XCTAssertEqual(night.changes, [.playback])
    night.hear(17.5, 20)
    XCTAssertEqual(night.changes, [.playback, .measurement])
  }

  func testAnEngineStartsInTheModeWantedThen() {
    var night = locked(stops: true)
    XCTAssertEqual(night.plan.wanted(at: 100), .measurement)
    night.play(true, 100)
    XCTAssertEqual(night.plan.wanted(at: 100), .playback, "a new engine has nothing to stop")
    night.rebuild(110)
    XCTAssertEqual(night.plan.mode, .playback)
    night.play(false, 120)
    XCTAssertEqual(night.plan.wanted(at: 121), .playback)
    XCTAssertEqual(night.plan.wanted(at: 123), .measurement)
  }

  // MARK: Refusals

  func testARefusedModeIsTriedAgainAnEpochThenTwoLater() {
    var night = locked()
    night.plan.setPlaying(true, at: 65)
    night.plan.refused(.playback, at: 65)
    XCTAssertEqual(night.plan.mode, .measurement)
    // Taps within the wait do not try either.
    night.plan.setPlaying(false, at: 70)
    night.plan.setPlaying(true, at: 71)
    XCTAssertNil(night.plan.due(at: 89, inFront: true))
    XCTAssertEqual(night.plan.wanted(at: 89), .measurement)
    XCTAssertEqual(night.plan.due(at: 90, inFront: false), .playback)
    for at in [90.0, 150, 210] {
      night.plan.refused(.playback, at: at)
      XCTAssertNil(night.plan.due(at: at + 59, inFront: true))
      XCTAssertEqual(night.plan.due(at: at + 60, inFront: true), .playback)
    }
  }

  func testASuccessForgetsTheRefusals() {
    var night = locked()
    night.plan.setPlaying(true, at: 65)
    night.plan.refused(.playback, at: 65)
    night.plan.refused(.playback, at: 90)
    night.follow(150)
    XCTAssertEqual(night.plan.mode, .playback)
    night.hear(150, 160)
    night.play(false, 160)
    night.hear(160, 170)
    night.plan.setPlaying(true, at: 185)
    night.plan.refused(.playback, at: 185)
    XCTAssertEqual(night.plan.due(at: 210, inFront: true), .playback, "one epoch again")
  }

  /// The fallback engine in `measurement` is no success of `playback`.
  func testAnEngineInTheOtherModeKeepsTheRefusal() {
    var night = locked()
    night.plan.setPlaying(true, at: 65)
    night.plan.started(in: .measurement, at: 65)
    night.plan.refused(.playback, at: 65)
    night.hear(65, 80)
    night.plan.refused(.playback, at: 95)
    XCTAssertNil(night.plan.due(at: 149, inFront: true))
    XCTAssertEqual(night.plan.due(at: 150, inFront: true), .playback)
  }

  func testARefusedReturnRecordsAndCutsOnInPlayback() {
    var night = locked()
    night.play(true, 100)
    night.hear(100, 200)
    night.plan.setPlaying(false, at: 200)
    XCTAssertEqual(night.plan.due(at: 203, inFront: false), .measurement)
    night.plan.refused(.measurement, at: 203)
    XCTAssertNil(night.plan.due(at: 209, inFront: false))
    XCTAssertEqual(night.plan.mode, .playback)
    XCTAssertTrue(night.plan.cuts(at: 209))
    XCTAssertEqual(night.plan.due(at: 210, inFront: false), .measurement)
  }
}
