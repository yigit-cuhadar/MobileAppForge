// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import XCTest

@testable import NightCaptureCore

/// Buffers of 0.1 s with the floor at -60: loud is -45 and above.
final class SegmenterTests: XCTestCase {
  private let floor = -60.0
  private let loud = -40.0
  private let quiet = -50.0
  private var segmenter = Segmenter()
  private var t = 0.0

  override func setUp() {
    segmenter = Segmenter()
    t = 10
  }

  /// Feeds [count] buffers at [level] from the current time, with 3 s in
  /// the ring; what came out.
  private func feed(_ level: Double, _ count: Int = 1) -> [Segmenter.Output] {
    var out: [Segmenter.Output] = []
    for _ in 0..<count {
      out += segmenter.level(level, floor: floor, at: t, duration: 0.1, buffered: 3)
      t = (t * 10 + 1).rounded() / 10
    }
    return out
  }

  func testLoudIsFifteenDecibelsOverTheFloor() {
    XCTAssertEqual(feed(-45.1, 5), [])
    XCTAssertEqual(feed(-45, 2), [.open(at: 10.5 - 1)])
  }

  func testOpensAfterAFifthOfASecondWithASecondBefore() {
    XCTAssertEqual(feed(loud), [])
    // Loud from 10.0; at 10.2 the run is 0.2 s.
    XCTAssertEqual(feed(loud), [.open(at: 9)])
  }

  func testATenthOfASecondOpensNothing() {
    XCTAssertEqual(feed(loud), [])
    XCTAssertEqual(feed(quiet, 30), [])
    XCTAssertFalse(segmenter.isOpen)
  }

  func testThePreRollIsWhatTheRingHolds() {
    XCTAssertEqual(segmenter.level(loud, floor: floor, at: 0, duration: 0.1, buffered: 0.1), [])
    XCTAssertEqual(
      segmenter.level(loud, floor: floor, at: 0.1, duration: 0.1, buffered: 0.2), [.open(at: 0)])
  }

  func testACoughClosesTwoSecondsAfterItsLastLoudBuffer() {
    _ = feed(loud, 2)  // 10.0 to 10.2, opens from 9.0.
    XCTAssertEqual(feed(quiet, 19), [])  // to 12.1
    // Quiet 2 s after 10.2: closes at 12.2.
    XCTAssertEqual(
      feed(quiet), [.close(SoundSegment(at: 9, seconds: 12.2 - 9, peak: loud))])
  }

  func testALoudBufferKeepsItOpen() {
    _ = feed(loud, 2)
    _ = feed(quiet, 15)
    XCTAssertEqual(feed(-30), [])
    XCTAssertEqual(feed(quiet, 19), [])
    guard case .close(let segment) = feed(quiet).first else { return XCTFail() }
    XCTAssertEqual(segment.peak, -30)
    XCTAssertEqual(segment.at + segment.seconds, 13.8, accuracy: 1e-9)
  }

  func testStillLoudAtFifteenSecondsSplits() {
    _ = feed(loud, 2)  // opens from 9.0
    XCTAssertEqual(feed(loud, 137), [])  // to 23.9
    XCTAssertEqual(
      feed(loud),
      [.close(SoundSegment(at: 9, seconds: 15, peak: loud)), .open(at: 24)])
    // The next one runs its own 15 s.
    XCTAssertEqual(feed(loud, 149), [])
    XCTAssertEqual(
      feed(loud),
      [.close(SoundSegment(at: 24, seconds: 15, peak: loud)), .open(at: 39)])
  }

  func testQuietAtFifteenSecondsClosesWithoutASplit() {
    _ = feed(loud, 2)
    _ = feed(loud, 120)  // to 22.2, loud
    XCTAssertEqual(feed(quiet, 17), [])  // to 23.9
    XCTAssertEqual(
      feed(quiet), [.close(SoundSegment(at: 9, seconds: 15, peak: loud))])
    XCTAssertFalse(segmenter.isOpen)
  }

  func testFinishClosesWhatIsOpen() {
    XCTAssertEqual(segmenter.finish(at: 5), [])
    _ = feed(loud, 2)
    XCTAssertEqual(
      segmenter.finish(at: 11),
      [.close(SoundSegment(at: 9, seconds: 2, peak: loud))])
    XCTAssertFalse(segmenter.isOpen)
  }

  func testMutingClosesTheOpenSegmentAndOpensNothing() {
    _ = feed(loud, 2)  // opens from 9.0
    XCTAssertEqual(
      segmenter.setMuted(true, at: 10.5),
      [.close(SoundSegment(at: 9, seconds: 1.5, peak: loud))])
    XCTAssertEqual(feed(loud, 200), [])
    XCTAssertFalse(segmenter.isOpen)
    XCTAssertEqual(segmenter.setMuted(true, at: t), [])
  }

  func testUnmutedThePreRollStartsAtTheUnmute() {
    XCTAssertEqual(segmenter.setMuted(true, at: 10), [])
    _ = feed(loud, 10)  // to 11.0
    XCTAssertEqual(segmenter.setMuted(false, at: 11), [])
    XCTAssertEqual(feed(loud), [])
    // Loud from 11.0, opened at 11.2: a second before would be 10.0.
    XCTAssertEqual(feed(loud), [.open(at: 11)])
  }

  func testUnmutingTwiceKeepsTheFirstUnmute() {
    _ = segmenter.setMuted(true, at: 10)
    _ = segmenter.setMuted(false, at: 10.5)
    XCTAssertEqual(segmenter.setMuted(false, at: 12), [])
    t = 12
    _ = feed(loud)
    XCTAssertEqual(feed(loud), [.open(at: 11)])
  }
}

final class MorningPassTests: XCTestCase {
  private func segment(_ at: Double, peak: Double = -30) -> SoundSegment {
    SoundSegment(at: at, seconds: 3, peak: peak)
  }

  func testTheBestKeptLabelOverSixtyPercent() {
    let event = MorningPass.event(
      segment(1), confidences: ["speech": 0.7, "whispering": 0.8, "dog": 0.99, "cough": 0.2])
    XCTAssertEqual(event.kind, .speech)
    XCTAssertEqual(event.label, "whispering")
    XCTAssertEqual(event.confidence, 0.8)
    XCTAssertEqual(event.peak, -30)
  }

  func testUnderSixtyPercentIsNoise() {
    let event = MorningPass.event(segment(1), confidences: ["snoring": 0.59, "dog": 0.9])
    XCTAssertEqual(event.kind, .noise)
    XCTAssertNil(event.label)
    XCTAssertNil(event.confidence)
  }

  func testAFailedFileIsNoise() {
    XCTAssertEqual(MorningPass.event(segment(1), confidences: nil).kind, .noise)
  }

  func testPendingSoundsHaveNoEventYet() {
    let log =
      NightLog.sound(segment(10.04), file: "s1.m4a")
      + NightLog.sound(segment(20), file: "s2.m4a")
      + NightLog.event(MorningPass.event(segment(10.04), confidences: nil), clip: nil)
    XCTAssertEqual(
      MorningPass.pending(log: log).map(\.file), ["s2.m4a"])
  }

  func testKeepsThirtyClipsLabelledFirstThenLoudestNoise() {
    var classified: [(sound: MorningPass.Sound, event: SoundEvent, fileExists: Bool)] = []
    for i in 0..<40 {
      let seg = segment(Double(i), peak: -Double(i))
      let sound = MorningPass.Sound(segment: seg, file: "s\(i).m4a")
      // Every fourth is snoring, with confidence rising with i.
      let confidences = i % 4 == 0 ? ["snoring": 0.6 + Double(i) / 1000] : nil
      classified.append((sound, MorningPass.event(seg, confidences: confidences), i != 1))
    }
    let written = MorningPass.lines(classified, budget: 30)
    XCTAssertEqual(written.kept, 30)
    let lines = written.text.split(separator: "\n")
    XCTAssertEqual(lines.count, 40)
    let clips = lines.compactMap { line -> String? in
      let json = try! JSONSerialization.jsonObject(with: Data(line.utf8)) as! [String: Any]
      return json["clip"] as? String
    }
    XCTAssertEqual(clips.count, 30)
    // The 10 snoring segments, then the 20 loudest noises that exist:
    // 2, 3, 5, 6, 7, 9, ... (1 has no file).
    let snoring: [Int] = (0..<40).filter { $0 % 4 == 0 }
    let noise: [Int] = Array((0..<40).filter { $0 % 4 != 0 && $0 != 1 }.prefix(20))
    let expected: [String] = (snoring + noise).map { "s\($0).m4a" }
    XCTAssertEqual(Set(clips), Set(expected))
  }

  func testUnkeptFilesOnlyOnceEverySoundHasItsEvent() {
    let sounds =
      NightLog.sound(segment(1), file: "s1.m4a") + NightLog.sound(segment(2), file: "s2.m4a")
    let first = NightLog.event(MorningPass.event(segment(1), confidences: nil), clip: "s1.m4a")
    XCTAssertEqual(MorningPass.unkept(log: sounds + first), [])
    let second = NightLog.event(MorningPass.event(segment(2), confidences: nil), clip: nil)
    XCTAssertEqual(MorningPass.unkept(log: sounds + first + second), ["s2.m4a"])
  }

  func testTheBudgetLimitsTheClips() {
    let classified = (0..<5).map { i -> (sound: MorningPass.Sound, event: SoundEvent, fileExists: Bool) in
      let seg = segment(Double(i), peak: -Double(i))
      return (MorningPass.Sound(segment: seg, file: "s\(i).m4a"), MorningPass.event(seg, confidences: nil), true)
    }
    XCTAssertEqual(MorningPass.lines(classified, budget: 2).kept, 2)
    XCTAssertEqual(MorningPass.lines(classified, budget: 0).kept, 0)
    XCTAssertEqual(MorningPass.lines(classified, budget: -3).kept, 0)
  }

  func testEndComesFromTheStopLine() {
    let stop = NightLog.stop(
      i: 12, reason: .limit, at: Date(), timeZone: TimeZone(secondsFromGMT: 3600)!, battery: 0.5,
      charging: nil)
    XCTAssertEqual(
      MorningPass.end(log: stop),
      #"{"type":"end","i":12,"reason":"limit","offset":"+01:00","battery":0.5,"charging":null}"#
        + "\n")
    XCTAssertNil(MorningPass.end(log: ""))
    XCTAssertNil(
      MorningPass.end(
        log: stop + NightLog.end(i: 12, reason: "limit", offset: "+01:00", battery: nil, charging: nil)))
  }

  func testOrphansAreThisLogsUnnamedSegments() {
    let log = NightLog.sound(segment(1), file: "night-a-s0001.m4a")
    XCTAssertEqual(
      MorningPass.orphans(
        log: log, base: "night-a",
        files: ["night-a-s0001.m4a", "night-a-s0002.m4a", "night-b-s0001.m4a", "night-a.jsonl"]),
      ["night-a-s0002.m4a"])
  }
}
