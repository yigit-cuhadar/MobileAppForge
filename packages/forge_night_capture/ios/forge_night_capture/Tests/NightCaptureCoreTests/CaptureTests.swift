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
