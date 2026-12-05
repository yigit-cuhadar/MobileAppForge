import Foundation

public enum SoundKind: String, CaseIterable {
  case snoring, cough, speech, noise

  /// The kind a classifier label stands for; nil for the labels not kept.
  public static func of(label: String) -> SoundKind? {
    switch label {
    case "snoring": .snoring
    case "cough": .cough
    case "speech", "whispering": .speech
    default: nil
    }
  }
}

/// A classified segment as the night log's `event` line holds it.
public struct SoundEvent: Equatable {
  public let kind: SoundKind
  public let at: Double
  public let seconds: Double
  /// The classifier's label; nil for noise.
  public let label: String?
  public let confidence: Double?
  public let peak: Double
}

/// The morning pass's decisions, after the microphone is off: which
/// segments still need an event, what each one is, and which clips stay.
public enum MorningPass {
  static let confident = 0.6
  public static let clipLimit = 30

  /// A `sound` line of the log.
  public struct Sound: Equatable {
    public let segment: SoundSegment
    public let file: String
  }

  /// The `sound` lines that have no `event` line yet (matched by `at`),
  /// in log order.
  public static func pending(log text: String) -> [Sound] {
    let lines = parse(text)
    let done = Set(lines.filter { $0["type"] as? String == "event" }.compactMap(at))
    return lines.compactMap(sound).filter { !done.contains(key($0.segment.at)) }
  }

  /// The segment files no event keeps, once every `sound` line has its
  /// event: they are deleted. Repeating it changes nothing.
  public static func unkept(log text: String) -> [String] {
    let lines = parse(text)
    let sounds = lines.compactMap(sound)
    let events = lines.filter { $0["type"] as? String == "event" }
    let done = Set(events.compactMap(at))
    guard sounds.allSatisfy({ done.contains(key($0.segment.at)) }) else { return [] }
    let kept = Set(events.compactMap { $0["clip"] as? String })
    return sounds.map(\.file).filter { !kept.contains($0) }
  }

  /// Of [files] in the log's folder, the segments of this log (named
  /// `<base>-s….m4a`) that no `sound` line names: half-written at a kill,
  /// or their line was cut.
  public static func orphans(log text: String, base: String, files: [String]) -> [String] {
    let named = Set(parse(text).compactMap(sound).map(\.file))
    return files.filter {
      $0.hasPrefix(base + "-s") && $0.hasSuffix(".m4a") && !named.contains($0)
    }
  }

  /// How many clips the log's `event` lines keep already.
  public static func keptCount(log text: String) -> Int {
    parse(text).filter { $0["type"] as? String == "event" && $0["clip"] is String }.count
  }

  /// The `end` line from the log's `stop` line; nil without one, or when
  /// it has its `end` already.
  public static func end(log text: String) -> String? {
    let lines = parse(text)
    guard !lines.contains(where: { $0["type"] as? String == "end" }),
      let stop = lines.last(where: { $0["type"] as? String == "stop" }),
      let i = stop["i"] as? Int, let reason = stop["reason"] as? String,
      let offset = stop["offset"] as? String
    else { return nil }
    return NightLog.end(
      i: i, reason: reason, offset: offset, battery: stop["battery"] as? Double,
      charging: stop["charging"] as? Bool)
  }

  /// What a segment is from the classifier's highest confidence per label
  /// across its windows: the kept label with the highest confidence if it
  /// reaches 0.6, else noise. Nil confidences (classifying failed) are
  /// noise.
  public static func event(_ segment: SoundSegment, confidences: [String: Double]?)
    -> SoundEvent
  {
    let best = (confidences ?? [:])
      .filter { SoundKind.of(label: $0.key) != nil }
      .max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }
    guard let best, best.value >= confident, let kind = SoundKind.of(label: best.key) else {
      return SoundEvent(
        kind: .noise, at: segment.at, seconds: segment.seconds, label: nil, confidence: nil,
        peak: segment.peak)
    }
    return SoundEvent(
      kind: kind, at: segment.at, seconds: segment.seconds, label: best.key,
      confidence: best.value, peak: segment.peak)
  }

  /// The `event` lines, in the order given, each with its clip, and how
  /// many clips they keep: at most [budget], labelled events first by
  /// confidence, then noise by peak, and only files that exist.
  public static func lines(
    _ classified: [(sound: Sound, event: SoundEvent, fileExists: Bool)], budget: Int
  ) -> (text: String, kept: Int) {
    let ranked = classified.indices
      .filter { classified[$0].fileExists }
      .sorted { a, b in
        let (x, y) = (classified[a].event, classified[b].event)
        switch (x.confidence, y.confidence) {
        case (let p?, let q?): return p != q ? p > q : a < b
        case (.some, nil): return true
        case (nil, .some): return false
        case (nil, nil): return x.peak != y.peak ? x.peak > y.peak : a < b
        }
      }
    let kept = Set(ranked.prefix(max(0, budget)))
    let text = classified.indices.map { index in
      NightLog.event(
        classified[index].event, clip: kept.contains(index) ? classified[index].sound.file : nil)
    }.joined()
    return (text, kept.count)
  }

  private static func parse(_ text: String) -> [[String: Any]] {
    text.split(separator: "\n").compactMap { line in
      (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
    }
  }

  private static func sound(_ json: [String: Any]) -> Sound? {
    guard json["type"] as? String == "sound", let at = json["at"] as? Double,
      let seconds = json["seconds"] as? Double, let peak = json["peak"] as? Double,
      let file = json["file"] as? String
    else { return nil }
    return Sound(segment: SoundSegment(at: at, seconds: seconds, peak: peak), file: file)
  }

  private static func at(_ json: [String: Any]) -> String? {
    (json["at"] as? Double).map(key)
  }

  /// Times as the log writes them.
  private static func key(_ at: Double) -> String { NightLog.number(at, 1) }
}
