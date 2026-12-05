// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import XCTest

@testable import NightCaptureCore

final class EpochLedgerTests: XCTestCase {
  func testCountsEveryEpochWithoutPauses() {
    let ledger = EpochLedger()
    XCTAssertTrue(ledger.counts(0))
    XCTAssertEqual(ledger.end(current: 7).i, 7)
    XCTAssertNil(ledger.end(current: 7).gap)
  }

  func testAPauseLeavesAGapToTheNextEpoch() {
    var ledger = EpochLedger()
    ledger.pause(current: 120)
    XCTAssertFalse(ledger.counts(120))
    let gap = ledger.resume(current: 130)
    XCTAssertEqual(gap?.fromI, 120)
    XCTAssertEqual(gap?.toI, 131)
    // Epoch 130 resumed partway: not counted; 131 is.
    XCTAssertFalse(ledger.counts(130))
    XCTAssertTrue(ledger.counts(131))
  }

  func testTwoPausesInOneEpochNeverRepeatAnIndex() {
    var ledger = EpochLedger()
    ledger.pause(current: 5)
    let first = ledger.resume(current: 5)
    XCTAssertEqual(first?.fromI, 5)
    XCTAssertEqual(first?.toI, 6)
    ledger.pause(current: 5)
    XCTAssertNil(ledger.resume(current: 5))
    ledger.pause(current: 5)
    let third = ledger.resume(current: 6)
    XCTAssertEqual(third?.fromI, 6)
    XCTAssertEqual(third?.toI, 7)
    XCTAssertTrue(ledger.counts(7))
  }

  func testASecondPauseKeepsTheFirstStart() {
    var ledger = EpochLedger()
    ledger.pause(current: 3)
    ledger.pause(current: 9)
    XCTAssertEqual(ledger.resume(current: 9)?.fromI, 3)
  }

  func testEndingWhilePausedClosesTheGap() {
    var ledger = EpochLedger()
    ledger.pause(current: 10)
    let end = ledger.end(current: 14)
    XCTAssertEqual(end.gap?.fromI, 10)
    XCTAssertEqual(end.gap?.toI, 14)
    XCTAssertEqual(end.i, 14)
  }

  func testEndingWhilePausedInTheResumedEpoch() {
    var ledger = EpochLedger()
    ledger.pause(current: 4)
    _ = ledger.resume(current: 4)
    ledger.pause(current: 4)
    let end = ledger.end(current: 4)
    XCTAssertNil(end.gap)
    XCTAssertEqual(end.i, 5)
  }

  func testEndingRightAfterAResume() {
    var ledger = EpochLedger()
    ledger.pause(current: 4)
    _ = ledger.resume(current: 4)
    XCTAssertEqual(ledger.end(current: 4).i, 5)
  }
}

final class ClassifierGateTests: XCTestCase {
  private let floor = -60.0

  func testOpensTenDecibelsOverTheFloorAndHoldsThreeSeconds() {
    var gate = ClassifierGate()
    XCTAssertEqual(gate.next(level: -51, floor: floor, duration: 1), .skip)
    XCTAssertEqual(gate.next(level: -50, floor: floor, duration: 1), .open)
    XCTAssertEqual(gate.next(level: -40, floor: floor, duration: 1), .feed)
    // Quiet for 1, 2, 3 s: still fed.
    XCTAssertEqual(gate.next(level: -70, floor: floor, duration: 1), .feed)
    XCTAssertEqual(gate.next(level: -70, floor: floor, duration: 1), .feed)
    XCTAssertEqual(gate.next(level: -70, floor: floor, duration: 1), .feed)
    // Past 3 s: closed, and it opens again with pre-roll.
    XCTAssertEqual(gate.next(level: -70, floor: floor, duration: 1), .skip)
    XCTAssertEqual(gate.next(level: -70, floor: floor, duration: 1), .skip)
    XCTAssertEqual(gate.next(level: -45, floor: floor, duration: 1), .open)
  }

  func testALoudBufferRestartsTheHold() {
    var gate = ClassifierGate()
    _ = gate.next(level: -40, floor: floor, duration: 1)
    _ = gate.next(level: -70, floor: floor, duration: 2.5)
    XCTAssertEqual(gate.next(level: -40, floor: floor, duration: 1), .feed)
    XCTAssertEqual(gate.next(level: -70, floor: floor, duration: 2.5), .feed)
    XCTAssertEqual(gate.next(level: -70, floor: floor, duration: 1), .skip)
  }
}

final class AnalyzerTimelineTests: XCTestCase {
  func testMapsContiguousStretchesBackToSessionTime() {
    var timeline = AnalyzerTimeline(sampleRate: 100)
    // 1 s of pre-roll from 9 s, then a buffer at 10 s: one stretch.
    timeline.feed(count: 100, at: 9)
    timeline.feed(count: 50, at: 10)
    // Later a stretch from 60 s.
    timeline.feed(count: 100, at: 60)
    XCTAssertEqual(timeline.frames, 250)
    XCTAssertEqual(timeline.sessionTime(analyzerSeconds: 0), 9, accuracy: 1e-9)
    XCTAssertEqual(timeline.sessionTime(analyzerSeconds: 1.2), 10.2, accuracy: 1e-9)
    XCTAssertEqual(timeline.sessionTime(analyzerSeconds: 1.5), 60, accuracy: 1e-9)
    XCTAssertEqual(timeline.sessionTime(analyzerSeconds: 2), 60.5, accuracy: 1e-9)
  }
}
