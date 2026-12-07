import XCTest

@testable import AlarmCore

final class SessionLoanTests: XCTestCase {
  func testASessionTheAppHadNotSetIsBorrowedAndGivenBack() {
    var loan = SessionLoan<String>()
    XCTAssertTrue(loan.ring(in: .other) { "soloAmbient" })
    XCTAssertEqual(loan.end(in: .playback), "soloAmbient")
    XCTAssertNil(loan.borrowed)
    XCTAssertNil(loan.owed)
  }

  func testTheAppsOwnSessionIsKept() {
    var loan = SessionLoan<String>()
    XCTAssertFalse(loan.ring(in: .playAndRecord) { XCTFail("not read"); return "" })
    XCTAssertFalse(loan.ring(in: .playback) { XCTFail("not read"); return "" })
    XCTAssertNil(loan.end(in: .playback))
  }

  /// A night ending while the alarm rings sets its session back: the
  /// alarm takes it again and still gives back what it first found.
  func testASessionTakenAndGivenUpIsTakenBack() {
    var loan = SessionLoan<String>()
    XCTAssertTrue(loan.ring(in: .other) { "soloAmbient" })
    XCTAssertTrue(loan.ring(in: .other) { "ambient" })
    XCTAssertEqual(loan.end(in: .playback), "soloAmbient")
  }

  /// A night started while the alarm rings saves the alarm's `playback`:
  /// when it ends and gives that back, the alarm gives back its own.
  func testANightStartedDuringARingDoesNotLeavePlayback() {
    var loan = SessionLoan<String>()
    XCTAssertTrue(loan.ring(in: .other) { "soloAmbient" })
    XCTAssertNil(loan.end(in: .playAndRecord), "the night holds it")
    XCTAssertEqual(loan.owed, "soloAmbient")
    XCTAssertNil(loan.changed(to: .playAndRecord, ringing: false), "the night restarts")
    XCTAssertEqual(loan.changed(to: .playback, ringing: false), "soloAmbient")
    XCTAssertNil(loan.owed)
    XCTAssertNil(loan.changed(to: .playback, ringing: false), "once")
  }

  func testAnOwedSessionGivenBackWhileRingingIsHeldAgain() {
    var loan = SessionLoan<String>()
    _ = loan.ring(in: .other) { "soloAmbient" }
    _ = loan.end(in: .playAndRecord)
    XCTAssertNil(loan.changed(to: .playback, ringing: true))
    XCTAssertEqual(loan.borrowed, "soloAmbient")
    XCTAssertEqual(loan.end(in: .playback), "soloAmbient")
  }

  func testANextRingInTheReturnedPlaybackHoldsIt() {
    var loan = SessionLoan<String>()
    _ = loan.ring(in: .other) { "soloAmbient" }
    _ = loan.end(in: .playAndRecord)
    XCTAssertFalse(loan.ring(in: .playback) { "playback" })
    XCTAssertEqual(loan.end(in: .playback), "soloAmbient")
  }

  func testAnotherCategoryCancelsTheDebt() {
    var loan = SessionLoan<String>()
    _ = loan.ring(in: .other) { "soloAmbient" }
    _ = loan.end(in: .playAndRecord)
    XCTAssertNil(loan.changed(to: .other, ringing: false))
    XCTAssertNil(loan.owed)
    XCTAssertNil(loan.changed(to: .playback, ringing: false), "a later playback is the app's")
  }

  func testAnEndInASessionAlreadyGivenUpOwesNothing() {
    var loan = SessionLoan<String>()
    _ = loan.ring(in: .other) { "soloAmbient" }
    XCTAssertNil(loan.end(in: .other))
    XCTAssertNil(loan.owed)
  }

  func testAResetForgetsAll() {
    var loan = SessionLoan<String>()
    _ = loan.ring(in: .other) { "soloAmbient" }
    loan.reset()
    XCTAssertNil(loan.end(in: .playback))
  }
}
