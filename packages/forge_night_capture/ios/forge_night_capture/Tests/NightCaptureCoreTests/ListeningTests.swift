// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import XCTest

@testable import NightCaptureCore

final class MicrophoneUseTests: XCTestCase {
  func testListeningRefusesANightAndAMorningPass() {
    var use = MicrophoneUse()
    XCTAssertTrue(use.mayListen)
    use.listened(id: "a")
    XCTAssertFalse(use.mayStartNight)
    XCTAssertFalse(use.mayListen)
    XCTAssertFalse(use.classify(log: "old.jsonl"))
    XCTAssertTrue(use.finishing.isEmpty)
  }

  func testARecordingNightRefusesListening() {
    var use = MicrophoneUse()
    use.nightStarted()
    XCTAssertFalse(use.mayListen)
    XCTAssertFalse(use.mayStartNight)
  }

  func testAStoppedNightRefusesListeningUntilItsPassEnds() {
    var use = MicrophoneUse()
    use.nightStarted()
    use.nightEnded(log: "n.jsonl")
    XCTAssertFalse(use.recording)
    XCTAssertFalse(use.mayListen)
    use.finished(log: "n.jsonl")
    XCTAssertTrue(use.mayListen)
  }

  func testRecoveryRefusesListening() {
    var use = MicrophoneUse()
    XCTAssertTrue(use.classify(log: "old.jsonl"))
    XCTAssertFalse(use.mayListen)
    use.finished(log: "old.jsonl")
    XCTAssertTrue(use.mayListen)
  }

  func testOnlyTheCurrentListeningStops() {
    var use = MicrophoneUse()
    use.listened(id: "b")
    XCTAssertFalse(use.stopListening(id: "a"))
    XCTAssertEqual(use.listening, "b")
    XCTAssertTrue(use.stopListening(id: "b"))
    XCTAssertTrue(use.mayStartNight)
  }
}

private final class FakeSession: AudioSessionControl {
  var state = "app"
  var failing = false
  var restored: [String] = []

  func current() -> String { state }

  func configure() throws {
    if failing { throw CocoaError(.featureUnsupported) }
    state = "listening"
  }

  func restore(_ saved: String) {
    restored.append(saved)
    state = saved
  }
}

final class SessionLoanTests: XCTestCase {
  func testGivesBackTheSessionItFoundOnce() throws {
    let session = FakeSession()
    var loan = SessionLoan(session)
    try loan.borrow()
    XCTAssertEqual(session.state, "listening")
    // A resume keeps what the first borrow found.
    try loan.borrow()
    loan.giveBack()
    loan.giveBack()
    XCTAssertEqual(session.restored, ["app"])
    XCTAssertEqual(session.state, "app")
  }

  func testAFailedBorrowGivesBack() {
    let session = FakeSession()
    session.failing = true
    var loan = SessionLoan(session)
    XCTAssertThrowsError(try loan.borrow())
    XCTAssertEqual(session.restored, ["app"])
    loan.giveBack()
    XCTAssertEqual(session.restored, ["app"])
  }
}
