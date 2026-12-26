import AVFoundation
import XCTest

@testable import NightCaptureCore

final class HearingTests: XCTestCase {
  func testSilenceIsToldOnceUntilItIsHeardAgain() {
    var hearing = Hearing()
    hearing.started(at: 100)
    XCTAssertFalse(hearing.fellSilent(at: 104))
    XCTAssertTrue(hearing.fellSilent(at: 104.1), "it never was heard")
    XCTAssertFalse(hearing.fellSilent(at: 200))
    XCTAssertEqual(hearing.heard(from: 200, to: 200.4), 0)
    XCTAssertFalse(hearing.fellSilent(at: 204.4))
    XCTAssertTrue(hearing.fellSilent(at: 205))
    hearing.started(at: 210)
    XCTAssertFalse(hearing.fellSilent(at: 214))
    XCTAssertTrue(hearing.fellSilent(at: 215), "a new engine is told of anew")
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

  func testAnEngineThatStopsAgainAndAgainIsBuiltAtOnceFiveTimes() {
    var rebuilds = Rebuilds()
    for at in 0..<5 { XCTAssertTrue(rebuilds.atOnce(at: Double(at))) }
    // From here on the night pauses and builds one at each epoch's end.
    for at in stride(from: 5.0, to: 3600, by: 31) { XCTAssertFalse(rebuilds.atOnce(at: at)) }
  }

  func testAnEngineThatLastedIsBuiltAtOnceAgain() {
    var rebuilds = Rebuilds()
    for at in 0..<6 { _ = rebuilds.atOnce(at: Double(at)) }
    XCTAssertTrue(rebuilds.atOnce(at: 65))
    for at in 1...100 { XCTAssertTrue(rebuilds.atOnce(at: 65 + Double(at) * 60)) }
  }

  func testTheSilenceIsAPlayableFile() throws {
    let player = try AVAudioPlayer(data: Silence.wav)
    XCTAssertEqual(player.duration, 1, accuracy: 0.001)
    XCTAssertEqual(player.numberOfChannels, 1)
  }
}
