// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import XCTest

@testable import NightCaptureCore

final class EpochLedgerTests: XCTestCase {
  private var ledger = EpochLedger()

  /// Ends epochs [range] with [coverage]; the indexes written, and the gaps
  /// between them as "from-to".
  private func end(_ range: ClosedRange<Int>, _ coverage: Coverage) -> [String] {
    range.flatMap { i -> [String] in
      let (written, gap) = ledger.ended(i, coverage)
      return (gap.map { ["\($0.fromI)-\($0.toI)"] } ?? []) + (written ? ["\(i)"] : [])
    }
  }

  func testWritesEveryEpochWithoutPauses() {
    XCTAssertEqual(end(0...2, .movement), ["0", "1", "2"])
    XCTAssertEqual(end(3...4, .some), ["3", "4"], "without an accelerometer too")
    XCTAssertNil(ledger.end(current: 5))
  }

  /// The microphone refused behind the lock, the process alive.
  func testMovementGoesOnThroughAPause() {
    XCTAssertEqual(end(0...9, .movement).count, 10)
    ledger.pause()
    XCTAssertEqual(end(10...12, .movement), ["10", "11", "12"])
    ledger.resume()
    XCTAssertEqual(end(13...13, .movement), ["13"])
    XCTAssertNil(ledger.end(current: 14))
  }

  /// An engine that starts at each epoch's end and stops at once.
  func testMovementGoesOnThroughManyPauses() {
    for i in 0..<100 {
      ledger.pause()
      XCTAssertEqual(end(i...i, .movement), ["\(i)"])
      ledger.resume()
    }
  }

  func testASuspendedProcessLeavesAGap() {
    XCTAssertEqual(end(0...4, .movement).count, 5)
    ledger.pause()
    XCTAssertEqual(end(5...5, .some), [], "suspended partway")
    XCTAssertEqual(end(6...9, .nothing), [])
    ledger.resume()
    XCTAssertEqual(end(10...10, .some), [], "awake again partway")
    XCTAssertEqual(end(11...12, .movement), ["5-11", "11", "12"])
  }

  /// Never written as epochs without a movement: they would be deep sleep.
  func testEpochsNothingReachedAreNeverWritten() {
    XCTAssertEqual(end(0...4, .movement).count, 5)
    XCTAssertEqual(end(5...8, .nothing), [])
    XCTAssertEqual(end(9...9, .some), [])
    XCTAssertEqual(end(10...10, .some), ["5-10", "10"])
  }

  func testWithoutAnAccelerometerAPauseCostsWhatItTouched() {
    XCTAssertEqual(end(0...4, .some).count, 5)
    ledger.pause()
    XCTAssertEqual(end(5...5, .some), [])
    XCTAssertEqual(end(6...7, .nothing), [])
    ledger.resume()
    XCTAssertEqual(end(8...8, .some), [])
    XCTAssertEqual(end(9...9, .some), ["5-9", "9"])
  }

  func testEndingWhilePausedClosesTheGap() {
    XCTAssertEqual(end(0...9, .movement).count, 10)
    ledger.pause()
    _ = end(10...13, .nothing)
    let gap = ledger.end(current: 14)
    XCTAssertEqual(gap?.fromI, 10)
    XCTAssertEqual(gap?.toI, 14)
  }
}
