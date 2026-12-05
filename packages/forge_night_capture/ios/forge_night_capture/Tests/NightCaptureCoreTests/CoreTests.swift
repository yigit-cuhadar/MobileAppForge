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

final class EventDetectorTests: XCTestCase {
  private let floor = -60.0

  func testClassifiesOnlyTenDecibelsOverTheFloor() {
    XCTAssertFalse(EventDetector.shouldClassify(level: -50.1, floor: floor))
    XCTAssertTrue(EventDetector.shouldClassify(level: -50, floor: floor))
  }

  func testSnoringStartsAtSixtyPercentAndEndsTwoSecondsLater() {
    var detector = EventDetector()
    XCTAssertEqual(detector.classification(["snoring": 0.59], from: 9, to: 10), [])
    XCTAssertEqual(detector.level(-35, floor: floor, at: 10, duration: 0.5), [])
    XCTAssertEqual(
      detector.classification(["snoring": 0.7, "speech": 0.2], from: 10, to: 11),
      [.started(id: 1)])
    XCTAssertEqual(detector.level(-30, floor: floor, at: 11, duration: 0.5), [])
    XCTAssertEqual(detector.classification(["snoring": 0.8], from: 11, to: 12), [])
    XCTAssertEqual(detector.classification(["snoring": 0.3], from: 12, to: 13.5), [])
    // 12 + 2 s: closed.
    XCTAssertEqual(
      detector.level(-50, floor: floor, at: 13.5, duration: 0.5),
      [
        .ended(
          id: 1,
          event: SoundEvent(
            kind: .snoring, at: 10, seconds: 2, label: "snoring", confidence: 0.8, peak: -30))
      ])
  }

  func testWhisperingIsSpeech() {
    var detector = EventDetector()
    _ = detector.classification(["whispering": 0.9], from: 0, to: 1)
    let out = detector.finish(at: 5)
    guard case .ended(_, let event) = out.first else { return XCTFail("\(out)") }
    XCTAssertEqual(event.kind, .speech)
    XCTAssertEqual(event.label, "whispering")
  }

  func testUnmappedLabelsAreIgnored() {
    var detector = EventDetector()
    XCTAssertEqual(detector.classification(["dog": 0.95], from: 0, to: 1), [])
  }

  func testNoiseNeedsTwentyDecibelsForASecond() {
    var detector = EventDetector()
    XCTAssertEqual(detector.level(-40.1, floor: floor, at: 0, duration: 0.5), [])
    XCTAssertEqual(detector.level(-40, floor: floor, at: 0.5, duration: 0.5), [])
    XCTAssertEqual(detector.level(-30, floor: floor, at: 1, duration: 0.5), [.started(id: 1)])
    XCTAssertEqual(
      detector.level(-60, floor: floor, at: 1.5, duration: 0.5),
      [
        .ended(
          id: 1,
          event: SoundEvent(
            kind: .noise, at: 0.5, seconds: 1, label: nil, confidence: nil, peak: -30))
      ])
  }

  func testAShortNoiseIsNoEvent() {
    var detector = EventDetector()
    XCTAssertEqual(detector.level(-30, floor: floor, at: 0, duration: 0.5), [])
    XCTAssertEqual(detector.level(-60, floor: floor, at: 0.5, duration: 0.5), [])
  }

  func testALabelTakesOverANoise() {
    var detector = EventDetector()
    _ = detector.level(-30, floor: floor, at: 0, duration: 0.5)
    XCTAssertEqual(detector.level(-30, floor: floor, at: 0.5, duration: 0.5), [.started(id: 1)])
    XCTAssertEqual(
      detector.classification(["cough": 0.9], from: 0, to: 1),
      [.started(id: 2), .handedOver(from: 1, to: 2)])
    // The loud run ends with no noise event.
    XCTAssertEqual(detector.level(-60, floor: floor, at: 1, duration: 0.5), [])
  }

  func testNoNoiseWhileALabelIsOpen() {
    var detector = EventDetector()
    _ = detector.classification(["speech": 0.9], from: 0, to: 1)
    XCTAssertEqual(detector.level(-30, floor: floor, at: 1, duration: 0.5), [])
    XCTAssertEqual(detector.level(-30, floor: floor, at: 1.5, duration: 0.5), [])
  }

  func testFinishEndsWhatIsOpen() {
    var detector = EventDetector()
    _ = detector.level(-30, floor: floor, at: 0, duration: 1)
    XCTAssertEqual(
      detector.finish(at: 1),
      [
        .ended(
          id: 1,
          event: SoundEvent(
            kind: .noise, at: 0, seconds: 1, label: nil, confidence: nil, peak: -30))
      ])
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
  }

  func testGapLine() {
    XCTAssertEqual(
      NightLog.gap(fromI: 120, toI: 131),
      #"{"type":"gap","fromI":120,"toI":131,"reason":"interruption"}"# + "\n")
  }

  func testEventLines() {
    XCTAssertEqual(
      NightLog.event(
        SoundEvent(
          kind: .snoring, at: 1234.52, seconds: 11, label: "snoring", confidence: 0.834,
          peak: -31.21),
        clip: "night-20261205-231204-e003.m4a"),
      #"{"type":"event","at":1234.5,"seconds":11.0,"kind":"snoring","label":"snoring","confidence":0.83,"peak":-31.2,"clip":"night-20261205-231204-e003.m4a"}"#
        + "\n")
    XCTAssertEqual(
      NightLog.event(
        SoundEvent(kind: .noise, at: 3, seconds: 1, label: nil, confidence: nil, peak: -20),
        clip: nil),
      #"{"type":"event","at":3.0,"seconds":1.0,"kind":"noise","label":null,"confidence":null,"peak":-20.0,"clip":null}"#
        + "\n")
  }

  func testEndLine() {
    XCTAssertEqual(
      NightLog.end(
        i: 960, reason: .stopped, at: startedAt, timeZone: istanbul, battery: 0.61,
        charging: false),
      #"{"type":"end","i":960,"reason":"stopped","offset":"+03:00","battery":0.61,"charging":false}"#
        + "\n")
    XCTAssertTrue(
      NightLog.end(
        i: 0, reason: .limit, at: startedAt, timeZone: TimeZone(secondsFromGMT: -(4 * 3600 + 1800))!,
        battery: nil, charging: nil
      ).contains(#""offset":"-04:30""#))
  }

  func testNames() {
    let base = NightLog.baseName(startedAt: startedAt, timeZone: istanbul)
    XCTAssertEqual(base, "night-20261205-231204")
    XCTAssertEqual(NightLog.logName(base: base), "night-20261205-231204.jsonl")
    XCTAssertEqual(NightLog.clipName(base: base, number: 3), "night-20261205-231204-e003.m4a")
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
