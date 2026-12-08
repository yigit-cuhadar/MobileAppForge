// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import Foundation
import XCTest

@testable import NightCaptureCore

/// Gives each file the confidences its name maps to; a file it does not
/// know fails.
private final class FakeClassifier: SoundClassifier {
  var answers: [String: [String: Double]] = [:]
  var asked: [String] = []
  let model = "fake-1"

  func confidences(of url: URL) throws -> [String: Double] {
    asked.append(url.lastPathComponent)
    guard let answer = answers[url.lastPathComponent] else {
      throw CocoaError(.fileReadUnknown)
    }
    return answer
  }
}

/// [Morning.run] over real files in a temporary folder.
final class MorningTests: XCTestCase {
  private var folder: URL!
  private var logURL: URL!
  private let classifier = FakeClassifier()
  private let base = "night-20261205-231204"

  override func setUpWithError() throws {
    folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("morning-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    logURL = folder.appendingPathComponent(base + ".jsonl")
  }

  override func tearDownWithError() throws {
    try FileManager.default.removeItem(at: folder)
  }

  private func name(_ n: Int) -> String { NightLog.segmentName(base: base, number: n) }

  /// A log of [count] sound lines with their files, a second apart.
  private func writeNight(_ count: Int, extra: String = "") throws {
    var text = #"{"type":"start","version":1}"# + "\n"
    for n in 1...count {
      text += NightLog.sound(SoundSegment(at: Double(n), seconds: 3, peak: -Double(n)), file: name(n))
      try Data("audio".utf8).write(to: folder.appendingPathComponent(name(n)))
    }
    try (text + extra).write(to: logURL, atomically: true, encoding: .utf8)
  }

  private func events() throws -> [[String: Any]] {
    try String(contentsOf: logURL, encoding: .utf8).split(separator: "\n").compactMap {
      try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]
    }.filter { $0["type"] as? String == "event" }
  }

  private func exists(_ file: String) -> Bool {
    FileManager.default.fileExists(atPath: folder.appendingPathComponent(file).path)
  }

  func testClassifiesEverySoundAndDeletesTheUnkept() throws {
    try writeNight(3)
    classifier.answers = [name(1): ["snoring": 0.9], name(3): ["speech": 0.2]]
    var failed: [String] = []
    XCTAssertTrue(
      try Morning.run(logURL: logURL, classifier: classifier) { file, _ in failed.append(file) })
    let events = try events()
    XCTAssertEqual(events.map { $0["kind"] as? String }, ["snoring", "noise", "noise"])
    // The failed file is unclassified noise, and the pass went on.
    XCTAssertEqual(failed, [name(2)])
    XCTAssertEqual(events.map { $0["unclassified"] as? Bool }, [nil, true, nil])
    // Every sound keeps its clip, the failed one too.
    XCTAssertEqual(events.compactMap { $0["clip"] as? String }, [name(1), name(2), name(3)])
    // Every event records the model, the failed one too.
    XCTAssertEqual(events.map { $0["model"] as? String }, ["fake-1", "fake-1", "fake-1"])
  }

  func testRunningTwiceChangesNothing() throws {
    try writeNight(2)
    classifier.answers = [name(1): ["cough": 0.8], name(2): [:]]
    try Morning.run(logURL: logURL, classifier: classifier)
    let once = try String(contentsOf: logURL, encoding: .utf8)
    classifier.asked = []
    try Morning.run(logURL: logURL, classifier: classifier)
    XCTAssertEqual(try String(contentsOf: logURL, encoding: .utf8), once)
    XCTAssertEqual(classifier.asked, [])
  }

  func testKeepsEveryClipAcrossChunks() throws {
    try writeNight(Morning.chunk + 10)
    for n in 1...Morning.chunk + 10 { classifier.answers[name(n)] = [:] }
    try Morning.run(logURL: logURL, classifier: classifier)
    let clips = try events().compactMap { $0["clip"] as? String }
    XCTAssertEqual(clips, (1...Morning.chunk + 10).map(name))
    for n in 1...Morning.chunk + 10 { XCTAssertTrue(exists(name(n))) }
  }

  func testGoesOnAfterAPartialWrite() throws {
    // A pass killed after writing the events of sounds 1-29.
    try writeNight(35)
    var done = ""
    for n in 1...29 {
      done += NightLog.event(
        MorningPass.event(SoundSegment(at: Double(n), seconds: 3, peak: -Double(n)), confidences: nil, model: "m"),
        clip: name(n))
    }
    try (String(contentsOf: logURL, encoding: .utf8) + done)
      .write(to: logURL, atomically: true, encoding: .utf8)
    for n in 30...35 { classifier.answers[name(n)] = ["snoring": 0.9] }
    try Morning.run(logURL: logURL, classifier: classifier)
    let clips = try events().compactMap { $0["clip"] as? String }
    XCTAssertEqual(clips, (1...35).map(name))
    XCTAssertEqual(classifier.asked, (30...35).map(name))
  }

  func testDeletesSegmentsNoSoundLineNames() throws {
    try writeNight(1)
    classifier.answers = [name(1): [:]]
    let orphan = name(2)
    try Data("half".utf8).write(to: folder.appendingPathComponent(orphan))
    let otherNight = "night-20261206-230000-s0001.m4a"
    try Data("other".utf8).write(to: folder.appendingPathComponent(otherNight))
    try Morning.run(logURL: logURL, classifier: classifier)
    XCTAssertFalse(exists(orphan))
    XCTAssertTrue(exists(name(1)))
    XCTAssertTrue(exists(otherNight))
  }

  func testStopsBetweenChunksAndGoesOnLater() throws {
    try writeNight(Morning.chunk + 5)
    for n in 1...(Morning.chunk + 5) { classifier.answers[name(n)] = [:] }
    var asks = 0
    // Active for the first chunk (asked before and after it), then not.
    XCTAssertFalse(
      try Morning.run(logURL: logURL, classifier: classifier, keepGoing: {
        asks += 1
        return asks <= 2
      }))
    XCTAssertEqual(try events().count, Morning.chunk)
    // Nothing is deleted before every sound has its event.
    for n in 1...(Morning.chunk + 5) { XCTAssertTrue(exists(name(n))) }
    XCTAssertTrue(try Morning.run(logURL: logURL, classifier: classifier))
    XCTAssertEqual(try events().count, Morning.chunk + 5)
  }

  func testAChunkClassifiedAfterGoingInactiveIsNotWritten() throws {
    try writeNight(2)
    classifier.answers = [name(1): [:], name(2): [:]]
    var asks = 0
    XCTAssertFalse(
      try Morning.run(logURL: logURL, classifier: classifier, keepGoing: {
        asks += 1
        return asks == 1
      }))
    XCTAssertEqual(try events().count, 0)
  }

  func testEndFollowsTheStopLine() throws {
    try writeNight(1)
    let stop = NightLog.stop(i: 4, reason: .stopped, at: Date(), battery: nil, charging: true)
    try (String(contentsOf: logURL, encoding: .utf8) + stop)
      .write(to: logURL, atomically: true, encoding: .utf8)
    classifier.answers = [name(1): [:]]
    try Morning.run(logURL: logURL, classifier: classifier)
    try Morning.end(logURL: logURL)
    try Morning.end(logURL: logURL)
    let last = try String(contentsOf: logURL, encoding: .utf8).split(separator: "\n")
    XCTAssertEqual(last.filter { $0.contains(#""type":"end""#) }.count, 1)
    XCTAssertTrue(last.last!.hasPrefix(#"{"type":"end","i":4,"reason":"stopped""#))
  }
}
