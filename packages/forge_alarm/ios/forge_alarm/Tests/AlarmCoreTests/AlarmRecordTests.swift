import Foundation
import XCTest

@testable import AlarmCore

final class AlarmRecordTests: XCTestCase {
  let at = Date(timeIntervalSince1970: 1_800_000_000)
  let look = AlarmLook(title: "t", snooze: "z", stop: "s")
  let tone = AlarmTone(asset: "assets/tone.wav", ramp: 60)

  func record(snoozeLimit: Int? = nil) -> AlarmRecord {
    AlarmRecord(at: at, window: 1800, snooze: 540, snoozeLimit: snoozeLimit, look: look, tone: tone)
  }

  func testRingSnoozeRingStop() {
    var r = record()
    XCTAssertEqual(r.nextRingAt, at)
    XCTAssertTrue(r.ring(at: at))
    XCTAssertEqual(r.phase, .alerting)
    XCTAssertEqual(r.rangAt, at)
    XCTAssertNil(r.nextRingAt)
    XCTAssertFalse(r.ring(at: at + 1), "ringing already")
    XCTAssertTrue(r.snooze(at: at + 30))
    XCTAssertEqual(r.phase, .snoozed)
    XCTAssertEqual(r.snoozes, 1)
    XCTAssertEqual(r.ringsAgainAt, at + 570)
    XCTAssertEqual(r.nextRingAt, at + 570)
    XCTAssertFalse(r.snooze(at: at + 40), "snoozed already")
    XCTAssertTrue(r.ring(at: at + 570))
    XCTAssertEqual(r.rangAt, at, "rang at stays the first ring")
    XCTAssertNil(r.ringsAgainAt)
    XCTAssertTrue(r.stop())
    XCTAssertEqual(r.phase, .stopped)
    XCTAssertFalse(r.stop())
    XCTAssertFalse(r.ring(at: at + 600), "a stopped alarm stays stopped")
    XCTAssertNil(r.nextRingAt)
  }

  func testRingingEarlyMovesTheFireTime() {
    var r = record()
    r.ring(at: at - 600)
    XCTAssertEqual(r.fireAt, at - 600)
    XCTAssertEqual(r.at, at, "the set time stays")
    XCTAssertEqual(r.rangAt, at - 600)
  }

  func testSnoozeLimit() {
    var r = record(snoozeLimit: 1)
    XCTAssertFalse(r.canSnooze, "not ringing")
    r.ring(at: at)
    XCTAssertTrue(r.canSnooze)
    r.snooze(at: at + 10)
    r.ring(at: at + 550)
    XCTAssertFalse(r.canSnooze)
    XCTAssertFalse(r.snooze(at: at + 560))
    XCTAssertEqual(r.phase, .alerting)
  }

  func testNoSnoozeAllowed() {
    var r = record(snoozeLimit: 0)
    r.ring(at: at)
    XCTAssertFalse(r.canSnooze)
  }

  func testStopWhileSnoozed() {
    var r = record()
    r.ring(at: at)
    r.snooze(at: at)
    XCTAssertTrue(r.stop())
    XCTAssertEqual(r.phase, .stopped)
  }

  func testAScheduledAlarmIsNotStopped() {
    var r = record()
    XCTAssertFalse(r.stop())
    XCTAssertEqual(r.phase, .scheduled)
  }

  func testCatchUpKeepsAnAlarmStillAhead() {
    var r = record()
    XCTAssertFalse(r.catchUp(at: at - 60))
    XCTAssertEqual(r.phase, .scheduled)
  }

  func testCatchUpStopsAnAlarmDueWhileNoProcessRan() {
    var r = record()
    XCTAssertTrue(r.catchUp(at: at + 60))
    XCTAssertEqual(r.phase, .stopped)
    XCTAssertNil(r.rangAt, "it never rang")
  }

  func testCatchUpStopsARingingAlarm() {
    var r = record()
    r.ring(at: at)
    XCTAssertTrue(r.catchUp(at: at + 60))
    XCTAssertEqual(r.phase, .stopped)
    XCTAssertEqual(r.rangAt, at)
  }

  func testCatchUpOfASnooze() {
    var r = record()
    r.ring(at: at)
    r.snooze(at: at)
    XCTAssertFalse(r.catchUp(at: at + 60), "rings again later")
    XCTAssertTrue(r.catchUp(at: at + 600))
    XCTAssertEqual(r.phase, .stopped)
  }

  func testARingWithinTheLateLimitIsNotMissed() {
    var r = record()
    XCTAssertFalse(r.miss(at: at + AlarmRecord.lateLimit, grace: AlarmRecord.lateLimit))
    XCTAssertEqual(r.phase, .scheduled)
  }

  func testALateRingIsMissed() {
    var r = record()
    XCTAssertTrue(r.miss(at: at + AlarmRecord.lateLimit + 1, grace: AlarmRecord.lateLimit))
    XCTAssertEqual(r.phase, .stopped)
    XCTAssertNil(r.rangAt, "it never rang")
    XCTAssertFalse(r.ring(at: at + 600), "a missed alarm stays stopped")
  }

  func testALateSnoozeIsMissedAndKeepsItsFirstRing() {
    var r = record()
    r.ring(at: at)
    r.snooze(at: at)
    XCTAssertFalse(r.miss(at: at + 540 + 60, grace: AlarmRecord.lateLimit))
    XCTAssertTrue(r.miss(at: at + 540 + 3600, grace: AlarmRecord.lateLimit))
    XCTAssertEqual(r.phase, .stopped)
    XCTAssertEqual(r.rangAt, at)
  }

  func testOnlyANextRingIsMissed() {
    var r = record()
    XCTAssertFalse(r.miss(at: at - 600, grace: 0), "not due")
    r.ring(at: at)
    XCTAssertFalse(r.miss(at: at + 3600, grace: 0), "ringing")
    XCTAssertEqual(r.phase, .alerting)
  }

  func testRampRisesEvenlyInDecibels() {
    XCTAssertEqual(tone.volume(after: 0), AlarmTone.floor, accuracy: 1e-6)
    XCTAssertEqual(tone.volume(after: 30), 0.1, accuracy: 1e-4)
    XCTAssertEqual(tone.volume(after: 60), 1)
    XCTAssertEqual(tone.volume(after: 600), 1)
    XCTAssertEqual(tone.volume(after: -5), AlarmTone.floor, accuracy: 1e-6)
    XCTAssertEqual(AlarmTone(asset: "a", ramp: 0).volume(after: 0), 1, "no ramp is full at once")
  }

  func testChannelMap() {
    var r = record(snoozeLimit: 3)
    r.ring(at: at + 1)
    r.snooze(at: at + 2)
    let map = r.channelMap
    XCTAssertEqual(map["state"] as? String, "snoozed")
    XCTAssertEqual(map["at"] as? Int, 1_800_000_000_000)
    XCTAssertEqual(map["window"] as? Int, 1_800_000)
    XCTAssertEqual(map["rangAt"] as? Int, 1_800_000_001_000)
    XCTAssertEqual(map["snoozes"] as? Int, 1)
    XCTAssertEqual(map["canSnooze"] as? Bool, false)
    XCTAssertEqual(map["ringsAgainAt"] as? Int, 1_800_000_542_000)
    XCTAssertEqual(map["snooze"] as? Int, 540_000)
  }

  func testAPlainTimeHasNoWindow() {
    let r = AlarmRecord(at: at, window: nil, snooze: 300, snoozeLimit: nil, look: look, tone: tone)
    XCTAssertNil(r.channelMap["window"])
    XCTAssertNil(r.channelMap["rangAt"])
  }

  func testRoundTripsThroughJSON() throws {
    var r = record(snoozeLimit: 2)
    r.ring(at: at)
    let data = try JSONEncoder().encode(r)
    XCTAssertEqual(try JSONDecoder().decode(AlarmRecord.self, from: data), r)
  }
}
