import Foundation

/// Writes night log version 1, documented in forge_sleep's `NightLog`: one
/// JSON object per line, keys in the documented order. Activity is
/// rounded to 4 decimals, levels and times to 1, confidence and battery
/// to 2.
public enum NightLog {
  public static let version = 1
  public static let epochSeconds = 30
  /// 14 hours.
  public static let limitEpochs = 14 * 3600 / epochSeconds

  public enum EndReason: String {
    case stopped, limit
  }

  /// `night-<yyyyMMdd-HHmmss>` of the local start time; the log adds
  /// `.jsonl`, a segment `-s<NNNN>.m4a`.
  public static func baseName(startedAt: Date, timeZone: TimeZone = .current) -> String {
    "night-" + format(startedAt, "yyyyMMdd-HHmmss", timeZone)
  }

  public static func logName(base: String) -> String { base + ".jsonl" }

  /// Segments count from 1.
  public static func segmentName(base: String, number: Int) -> String {
    let digits = String(number)
    return base + "-s" + String(repeating: "0", count: max(0, 4 - digits.count)) + digits
      + ".m4a"
  }

  public static func start(
    startedAt: Date, timeZone: TimeZone = .current, device: String, battery: Double?,
    charging: Bool?
  ) -> String {
    line([
      ("type", string("start")),
      ("version", String(version)),
      ("startedAt", string(format(startedAt, "yyyy-MM-dd'T'HH:mm:ss.SSSxxxxx", timeZone))),
      ("epochSeconds", String(epochSeconds)),
      ("platform", string("ios")),
      ("device", string(device)),
      ("battery", battery.map { number($0, 2) } ?? "null"),
      ("charging", charging.map(String.init) ?? "null"),
    ])
  }

  public static func epoch(
    i: Int, activity: Double, moves: Int, levelMean: Double, levelPeak: Double, playing: Bool
  ) -> String {
    line(
      [
        ("type", string("epoch")),
        ("i", String(i)),
        ("activity", number(activity, 4)),
        ("moves", String(moves)),
        ("levelMean", number(levelMean, 1)),
        ("levelPeak", number(levelPeak, 1)),
      ] + (playing ? [("playing", "true")] : []))
  }

  /// Epochs [fromI] to [toI] - 1 are missing.
  public static func gap(fromI: Int, toI: Int) -> String {
    line([
      ("type", string("gap")),
      ("fromI", String(fromI)),
      ("toI", String(toI)),
      ("reason", string("interruption")),
    ])
  }

  public static func sound(_ segment: SoundSegment, file: String) -> String {
    line([
      ("type", string("sound")),
      ("at", number(segment.at, 1)),
      ("seconds", number(segment.seconds, 1)),
      ("peak", number(segment.peak, 1)),
      ("file", string(file)),
    ])
  }

  /// What happened to the audio, for whoever looks into the night later.
  public static func note(at: Double, _ text: String) -> String {
    line([("type", string("note")), ("at", number(at, 1)), ("text", string(text))])
  }

  /// `"unclassified":true` only on an event whose classifying failed;
  /// other events, and logs from before it, have no such field.
  public static func event(_ event: SoundEvent, clip: String?) -> String {
    line(
      [
        ("type", string("event")),
        ("at", number(event.at, 1)),
        ("seconds", number(event.seconds, 1)),
        ("kind", string(event.kind.rawValue)),
        ("label", event.label.map(string) ?? "null"),
        ("confidence", event.confidence.map { number($0, 2) } ?? "null"),
        ("peak", number(event.peak, 1)),
        ("clip", clip.map(string) ?? "null"),
        ("model", string(event.model)),
      ] + (event.unclassified ? [("unclassified", "true")] : []))
  }

  /// Written as capture stops, before the morning pass: everything the
  /// `end` line will carry. [at] gives it its local UTC offset.
  public static func stop(
    i: Int, reason: EndReason, at: Date, timeZone: TimeZone = .current, battery: Double?,
    charging: Bool?
  ) -> String {
    closing(
      "stop", i: i, reason: reason.rawValue, offset: format(at, "xxxxx", timeZone),
      battery: battery, charging: charging)
  }

  /// The `end` line, from its `stop` line's values.
  public static func end(
    i: Int, reason: String, offset: String, battery: Double?, charging: Bool?
  ) -> String {
    closing("end", i: i, reason: reason, offset: offset, battery: battery, charging: charging)
  }

  private static func closing(
    _ type: String, i: Int, reason: String, offset: String, battery: Double?, charging: Bool?
  ) -> String {
    line([
      ("type", string(type)),
      ("i", String(i)),
      ("reason", string(reason)),
      ("offset", string(offset)),
      ("battery", battery.map { number($0, 2) } ?? "null"),
      ("charging", charging.map(String.init) ?? "null"),
    ])
  }

  /// The line with its newline.
  private static func line(_ fields: [(String, String)]) -> String {
    "{" + fields.map { string($0.0) + ":" + $0.1 }.joined(separator: ",") + "}\n"
  }

  public static func number(_ value: Double, _ decimals: Int) -> String {
    let scale = pow(10, Double(decimals))
    var rounded = (value * scale).rounded() / scale
    if rounded == 0 { rounded = 0 }  // no "-0.0"
    return String(rounded)
  }

  static func string(_ value: String) -> String {
    var out = "\""
    for scalar in value.unicodeScalars {
      switch scalar {
      case "\"": out += "\\\""
      case "\\": out += "\\\\"
      case "\n": out += "\\n"
      case "\r": out += "\\r"
      case "\t": out += "\\t"
      case _ where scalar.value < 0x20:
        let hex = String(scalar.value, radix: 16)
        out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
      default: out.unicodeScalars.append(scalar)
      }
    }
    return out + "\""
  }

  private static func format(_ date: Date, _ pattern: String, _ timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = timeZone
    formatter.dateFormat = pattern
    return formatter.string(from: date)
  }
}
