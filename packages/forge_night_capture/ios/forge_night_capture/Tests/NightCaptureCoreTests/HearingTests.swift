import AVFoundation
import XCTest

@testable import NightCaptureCore

final class HearingTests: XCTestCase {
  func testAnEngineThatDoesNotRunHasStopped() {
    var hearing = Hearing()
    hearing.started(at: 100)
    XCTAssertTrue(hearing.stopped(at: 100.1, running: false))
    XCTAssertFalse(hearing.stopped(at: 100.1, running: true))
  }

  /// Building an engine again can fail behind: a slow one is waited for.
  func testASilentOneIsGivenItsPatience() {
    var hearing = Hearing()
    hearing.started(at: 100)
    XCTAssertFalse(hearing.stopped(at: 104, running: true))
    XCTAssertTrue(hearing.stopped(at: 104.1, running: true), "it never was heard")
    XCTAssertEqual(hearing.heard(from: 100.5, to: 100.9), 0)
    XCTAssertFalse(hearing.stopped(at: 104.9, running: true))
    XCTAssertTrue(hearing.stopped(at: 105, running: true))
  }

  func testANewEngineHasItsOwnPatience() {
    var hearing = Hearing()
    hearing.started(at: 100)
    _ = hearing.heard(from: 100, to: 100.4)
    hearing.started(at: 110)
    XCTAssertFalse(hearing.stopped(at: 113, running: true))
    XCTAssertTrue(hearing.stopped(at: 114.1, running: true))
  }

  func testItTellsWhatWasMissed() {
    var hearing = Hearing()
    hearing.started(at: 100)
    XCTAssertEqual(hearing.heard(from: 100.3, to: 100.7), 0)
    XCTAssertEqual(hearing.heard(from: 100.75, to: 101.15), 0)
    XCTAssertEqual(hearing.heard(from: 102.15, to: 102.55), 1, accuracy: 1e-9)
    hearing.started(at: 104)
    XCTAssertEqual(hearing.heard(from: 104.55, to: 104.95), 2, accuracy: 1e-9)
  }

  func testTheSilenceIsAPlayableFile() throws {
    let player = try AVAudioPlayer(data: Silence.wav)
    XCTAssertEqual(player.duration, 1, accuracy: 0.001)
    XCTAssertEqual(player.numberOfChannels, 1)
  }
}
