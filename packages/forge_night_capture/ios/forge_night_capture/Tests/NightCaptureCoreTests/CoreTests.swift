// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import Foundation
import XCTest

@testable import NightCaptureCore

final class NoiseFloorTests: XCTestCase {
  func testIsMinus60UntilTenEpochs() {
    var floor = NoiseFloor()
    for level in [-50.0, -51, -52, -53, -54, -55, -56, -57, -58] { floor.add(levelMean: level) }
    XCTAssertEqual(floor.value, -60)
  }

  func testTenEpochsTakeTheLowest() {
    var floor = NoiseFloor()
    for level in stride(from: -40.0, through: -49, by: -1) { floor.add(levelMean: level) }
    XCTAssertEqual(floor.value, -49)
  }

  func testTwentyEpochsTakeTheSecondLowest() {
    var floor = NoiseFloor()
    for level in stride(from: -40.0, through: -59, by: -1) { floor.add(levelMean: level) }
    XCTAssertEqual(floor.value, -58)
  }

  func testKeepsOnlyTheLastTwenty() {
    var floor = NoiseFloor()
    floor.add(levelMean: -100)
    floor.add(levelMean: -90)
    for _ in 0..<19 { floor.add(levelMean: -30) }
    // -100 is out of the window; -90 is the lowest and ceil(20 / 10) = 2.
    XCTAssertEqual(floor.value, -30)
  }
}

final class NightLogTests: XCTestCase {
  private let istanbul = TimeZone(secondsFromGMT: 3 * 3600)!
  // 2026-12-05 23:12:04.120 at +03:00.
  private let startedAt = Date(timeIntervalSince1970: 1_796_501_524.12)

  func testStartLine() {
    XCTAssertEqual(
      NightLog.start(
        startedAt: startedAt, timeZone: istanbul, device: "iPhone18,3", battery: 0.8299999833,
        charging: true),
      #"{"type":"start","version":1,"startedAt":"2026-12-05T23:12:04.120+03:00","epochSeconds":30,"platform":"ios","device":"iPhone18,3","battery":0.83,"charging":true}"#
        + "\n")
  }

  func testUtcKeepsItsOffset() {
    XCTAssertTrue(
      NightLog.start(
        startedAt: startedAt, timeZone: TimeZone(secondsFromGMT: 0)!, device: "x",
        battery: nil, charging: nil
      ).contains(#""startedAt":"2026-12-05T20:12:04.120+00:00""#))
  }

  func testUnknownBattery() {
    XCTAssertTrue(
      NightLog.start(startedAt: startedAt, device: "x", battery: nil, charging: nil)
        .hasSuffix(#""battery":null,"charging":null}"# + "\n"))
  }

  func testEpochLine() {
    XCTAssertEqual(
      Epoch(i: 0, activity: 0.01234, moves: 0, levelMean: -62.44, levelPeak: -48.06).line,
      #"{"type":"epoch","i":0,"activity":0.0123,"moves":0,"levelMean":-62.4,"levelPeak":-48.1}"#
        + "\n")
    XCTAssertEqual(
      Epoch(i: 1, activity: 0, moves: 0, levelMean: -40, levelPeak: -30, playing: true).line,
      #"{"type":"epoch","i":1,"activity":0.0,"moves":0,"levelMean":-40.0,"levelPeak":-30.0,"playing":true}"#
        + "\n")
  }

  func testGapLine() {
    XCTAssertEqual(
      NightLog.gap(fromI: 120, toI: 131),
      #"{"type":"gap","fromI":120,"toI":131,"reason":"interruption"}"# + "\n")
  }

  func testNoteLine() {
    XCTAssertEqual(
      NightLog.note(at: 12.34, #"Not resumed: "no""#),
      #"{"type":"note","at":12.3,"text":"Not resumed: \"no\""}"# + "\n")
  }

  func testEventLines() {
    XCTAssertEqual(
      NightLog.event(
        SoundEvent(
          kind: .snoring, at: 1234.52, seconds: 11, label: "snoring", confidence: 0.834,
          peak: -31.21, model: "apple-sound-v1", unclassified: false),
        clip: "night-20261205-231204-s0003.m4a"),
      #"{"type":"event","at":1234.5,"seconds":11.0,"kind":"snoring","label":"snoring","confidence":0.83,"peak":-31.2,"clip":"night-20261205-231204-s0003.m4a","model":"apple-sound-v1"}"#
        + "\n")
    XCTAssertEqual(
      NightLog.event(
        SoundEvent(
          kind: .noise, at: 3, seconds: 1, label: nil, confidence: nil, peak: -20,
          model: "m2", unclassified: false),
        clip: nil),
      #"{"type":"event","at":3.0,"seconds":1.0,"kind":"noise","label":null,"confidence":null,"peak":-20.0,"clip":null,"model":"m2"}"#
        + "\n")
    XCTAssertEqual(
      NightLog.event(
        SoundEvent(
          kind: .noise, at: 3, seconds: 1, label: nil, confidence: nil, peak: -20,
          model: "m2", unclassified: true),
        clip: "s1.m4a"),
      #"{"type":"event","at":3.0,"seconds":1.0,"kind":"noise","label":null,"confidence":null,"peak":-20.0,"clip":"s1.m4a","model":"m2","unclassified":true}"#
        + "\n")
  }

  func testSoundLine() {
    XCTAssertEqual(
      NightLog.sound(
        SoundSegment(at: 1229.54, seconds: 6.21, peak: -31.24),
        file: "night-20261205-231204-s0001.m4a"),
      #"{"type":"sound","at":1229.5,"seconds":6.2,"peak":-31.2,"file":"night-20261205-231204-s0001.m4a"}"#
        + "\n")
  }

  func testStopLine() {
    XCTAssertEqual(
      NightLog.stop(
        i: 960, reason: .stopped, at: startedAt, timeZone: istanbul, battery: 0.61,
        charging: false),
      #"{"type":"stop","i":960,"reason":"stopped","offset":"+03:00","battery":0.61,"charging":false}"#
        + "\n")
    XCTAssertTrue(
      NightLog.stop(
        i: 0, reason: .limit, at: startedAt, timeZone: TimeZone(secondsFromGMT: -(4 * 3600 + 1800))!,
        battery: nil, charging: nil
      ).contains(#""offset":"-04:30""#))
  }

  func testEndLine() {
    XCTAssertEqual(
      NightLog.end(i: 960, reason: "limit", offset: "+03:00", battery: nil, charging: true),
      #"{"type":"end","i":960,"reason":"limit","offset":"+03:00","battery":null,"charging":true}"#
        + "\n")
  }

  func testNames() {
    let base = NightLog.baseName(startedAt: startedAt, timeZone: istanbul)
    XCTAssertEqual(base, "night-20261205-231204")
    XCTAssertEqual(NightLog.logName(base: base), "night-20261205-231204.jsonl")
    XCTAssertEqual(
      NightLog.segmentName(base: base, number: 3), "night-20261205-231204-s0003.m4a")
    XCTAssertEqual(
      NightLog.segmentName(base: base, number: 2000), "night-20261205-231204-s2000.m4a")
  }

  func testStringsAreEscaped() {
    XCTAssertEqual(NightLog.string("a\"b\\c\u{1}"), #""a\"b\\c\u0001""#)
  }

  func testNoNegativeZero() {
    XCTAssertEqual(NightLog.number(-0.00001, 4), "0.0")
  }

  func testLimitIsFourteenHours() {
    XCTAssertEqual(NightLog.limitEpochs, 1680)
    XCTAssertEqual(Epoch.index(elapsed: 59.9), 1)
    XCTAssertEqual(Epoch.index(elapsed: 60), 2)
  }
}

final class EpochBuilderTests: XCTestCase {
  func testMarksEveryEpochTheAppPlayedIn() {
    var builder = EpochBuilder()
    XCTAssertFalse(builder.take(i: 0).playing)
    builder.playing = true
    builder.playing = false
    XCTAssertTrue(builder.take(i: 1).playing)
    XCTAssertFalse(builder.take(i: 2).playing)
    builder.playing = true
    XCTAssertTrue(builder.take(i: 3).playing)
    XCTAssertTrue(builder.take(i: 4).playing)
  }

  func testTellsHowMuchOfAnEpochArrived() {
    var builder = EpochBuilder()
    XCTAssertEqual(builder.coverage, .nothing)
    builder.addBuffer(meanSquare: 0)
    XCTAssertEqual(builder.coverage, .some, "a silent buffer is one too")
    _ = builder.take(i: 0)
    XCTAssertEqual(builder.coverage, .nothing)
    for _ in 0..<599 { builder.addAcceleration(x: 0, y: 0, z: 1) }
    XCTAssertEqual(builder.coverage, .some)
    builder.addAcceleration(x: 0, y: 0, z: 1)
    XCTAssertEqual(builder.coverage, .movement)
  }
}

final class AudioRingTests: XCTestCase {
  func testKeepsTheLastSamplesInOrder() {
    var ring = AudioRing(capacity: 4)
    ring.append([1, 2, 3] as [Float])
    XCTAssertEqual(ring.samples, [1, 2, 3])
    ring.append([4, 5, 6] as [Float])
    XCTAssertEqual(ring.samples, [3, 4, 5, 6])
    ring.append([7, 8, 9, 10, 11] as [Float])
    XCTAssertEqual(ring.samples, [8, 9, 10, 11])
  }
}

final class SoundKindTests: XCTestCase {
  func testTheMostConfidentKeptLabel() {
    let heard = SoundKind.recognised(["snoring": 0.7, "speech": 0.9, "dog": 0.99])
    XCTAssertEqual(heard?.kind, .speech)
    XCTAssertEqual(heard?.label, "speech")
    XCTAssertEqual(heard?.confidence, 0.9)
    XCTAssertEqual(SoundKind.recognised(["whispering": 0.6])?.kind, .speech)
  }

  func testNothingBelowTheThreshold() {
    XCTAssertNil(SoundKind.recognised(["snoring": 0.59, "dog": 0.99]))
    XCTAssertNil(SoundKind.recognised([:]))
  }

  func testEveryKindHeardWithItsMostConfidentLabel() {
    XCTAssertEqual(
      SoundKind.heard([
        "snoring": 0.8, "cough": 0.59, "speech": 0.6, "whispering": 0.7, "dog": 0.99,
      ]),
      [.snoring: 0.8, .speech: 0.7])
    XCTAssertEqual(SoundKind.heard(["snoring": 0.3, "dog": 0.9]), [:])
  }
}
