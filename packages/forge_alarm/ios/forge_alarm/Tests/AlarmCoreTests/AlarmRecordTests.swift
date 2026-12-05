import Foundation
import XCTest

@testable import AlarmCore

final class AlarmRecordTests: XCTestCase {
  let at = Date(timeIntervalSince1970: 1_800_000_000)
  let look = AlarmLook(title: "t", stop: "s", snooze: "z", snoozed: "zz", tint: 0xFF11_2233)

  func record(snoozeLimit: Int? = nil) -> AlarmRecord {
    AlarmRecord(id: UUID(), at: at, window: 1800, snooze: 540, snoozeLimit: snoozeLimit, look: look)
  }

  func testAlertSnoozeAlertStop() {
    var r = record()
    XCTAssertFalse(r.observe(.scheduled, at: at - 60))
    XCTAssertTrue(r.observe(.alerting, at: at + 1))
    XCTAssertEqual(r.phase, .alerting)
    XCTAssertEqual(r.rangAt, at, "seen late, it rang at its fire time")
    XCTAssertFalse(r.observe(.alerting, at: at + 2))
    XCTAssertTrue(r.observe(.countdown, at: at + 30))
    XCTAssertEqual(r.phase, .snoozed)
    XCTAssertEqual(r.snoozes, 1)
    XCTAssertFalse(r.observe(.countdown, at: at + 40))
    r.observe(.alerting, at: at + 570)
    r.observe(.countdown, at: at + 580)
    XCTAssertEqual(r.snoozes, 2)
    r.observe(.alerting, at: at + 1120)
    XCTAssertEqual(r.rangAt, at, "rang at stays the first alert")
    XCTAssertTrue(r.observe(.absent, at: at + 1130))
    XCTAssertEqual(r.phase, .stopped)
    XCTAssertFalse(r.observe(.absent, at: at + 1140))
  }

  func testStoppedWhileNotWatchingRangAtFireTime() {
    var r = record()
    r.observe(.absent, at: at + 3600)
    XCTAssertEqual(r.phase, .stopped)
    XCTAssertEqual(r.rangAt, at)
  }

  func testGoneBeforeFireTimeNeverRang() {
    var r = record()
    r.observe(.absent, at: at - 60)
    XCTAssertEqual(r.phase, .stopped)
    XCTAssertNil(r.rangAt)
  }

  func testFoundSnoozedWhileNotWatching() {
    var r = record()
    r.observe(.countdown, at: at + 120)
    XCTAssertEqual(r.phase, .snoozed)
    XCTAssertEqual(r.rangAt, at)
    XCTAssertEqual(r.snoozes, 1)
  }

  func testCountdownBeforeFireTimeIsNoSnooze() {
    var r = record()
    XCTAssertFalse(r.observe(.countdown, at: at - 120))
    XCTAssertEqual(r.phase, .scheduled)
  }

  func testMovedToNowInfersFromTheNewFireTime() {
    var r = record()
    r.fireAt = at - 600
    r.observe(.absent, at: at - 300)
    XCTAssertEqual(r.rangAt, at - 600)
  }

  func testFirstSeenRingingAfterMissedSnoozesRangAtFireTime() {
    var r = record()
    r.observe(.alerting, at: at + 1200)
    XCTAssertEqual(r.phase, .alerting)
    XCTAssertEqual(r.rangAt, at)
  }

  func testNoLimitAlwaysOffersSnooze() {
    var r = record()
    for k in 0..<5 {
      r.observe(.alerting, at: at + Double(k) * 600)
      r.observe(.countdown, at: at + Double(k) * 600 + 10)
    }
    XCTAssertEqual(r.snoozes, 5)
    XCTAssertTrue(r.mayOfferSnooze)
    XCTAssertNil(r.stopOnlyAlertAt)
  }

  func testLimitReachedNeedsAStopOnlyAlert() {
    var r = record(snoozeLimit: 2)
    XCTAssertTrue(r.snoozeOffered)
    r.observe(.alerting, at: at)
    r.observe(.countdown, at: at + 10)
    XCTAssertTrue(r.mayOfferSnooze)
    XCTAssertNil(r.stopOnlyAlertAt, "one snooze of two")
    r.observe(.alerting, at: at + 550)
    XCTAssertNil(r.stopOnlyAlertAt, "ringing, not snoozed")
    r.observe(.countdown, at: at + 560)
    XCTAssertFalse(r.mayOfferSnooze)
    XCTAssertEqual(r.stopOnlyAlertAt, at + 560 + 540)
    r.snoozeOffered = false
    XCTAssertNil(r.stopOnlyAlertAt, "already replaced")
  }

  func testLimitZeroNeverOffersSnooze() {
    let r = record(snoozeLimit: 0)
    XCTAssertFalse(r.snoozeOffered)
    XCTAssertFalse(r.mayOfferSnooze)
  }

  func testCanSnoozeOnlyWhileRingingBelowTheLimit() {
    var r = record(snoozeLimit: 1)
    XCTAssertFalse(r.canSnooze, "not ringing yet")
    r.observe(.alerting, at: at)
    XCTAssertTrue(r.canSnooze)
    r.observe(.countdown, at: at + 10)
    XCTAssertFalse(r.canSnooze, "snoozed")
    r.observe(.alerting, at: at + 550)
    XCTAssertFalse(r.canSnooze, "the one snooze is used")
    var stopOnly = record()
    stopOnly.snoozeOffered = false
    stopOnly.observe(.alerting, at: at)
    XCTAssertFalse(stopOnly.canSnooze, "its alert has no snooze")
  }

  func testRingsAgainAtWhileSnoozed() {
    var r = record()
    XCTAssertNil(r.ringsAgainAt)
    r.observe(.alerting, at: at)
    XCTAssertNil(r.ringsAgainAt)
    r.observe(.countdown, at: at + 60)
    XCTAssertEqual(r.ringsAgainAt, at + 60 + 540)
    XCTAssertEqual(r.channelMap["ringsAgainAt"] as? Int, 1_800_000_600_000)
    r.observe(.absent, at: at + 120)
    XCTAssertNil(r.ringsAgainAt)
  }

  func testChannelMap() {
    var r = record()
    r.fireAt = at + 1.5
    r.observe(.alerting, at: at + 2)
    let map = r.channelMap
    XCTAssertEqual(map["state"] as? String, "alerting")
    XCTAssertEqual(map["at"] as? Int, 1_800_000_000_000)
    XCTAssertEqual(map["window"] as? Int, 1_800_000)
    XCTAssertEqual(map["rangAt"] as? Int, 1_800_000_001_500)
    XCTAssertEqual(map["snoozes"] as? Int, 0)
    XCTAssertEqual(map["canSnooze"] as? Bool, true)
    XCTAssertEqual(map["snooze"] as? Int, 540_000)
    XCTAssertNil(map["ringsAgainAt"])
    var plain = AlarmRecord(id: UUID(), at: at, window: nil, snooze: 60, snoozeLimit: nil, look: look)
    plain.phase = .scheduled
    XCTAssertNil(plain.channelMap["window"])
    XCTAssertNil(plain.channelMap["rangAt"])
  }

  func testCodableRoundTrip() throws {
    var r = record()
    r.observe(.alerting, at: at)
    r.observe(.countdown, at: at + 10)
    let data = try JSONEncoder().encode(r)
    XCTAssertEqual(try JSONDecoder().decode(AlarmRecord.self, from: data), r)
  }
}
