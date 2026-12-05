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

/// A finished sound event as the night log's `event` line holds it. Times
/// are seconds from the session's start.
public struct SoundEvent: Equatable {
  public let kind: SoundKind
  public let at: Double
  public let seconds: Double
  /// The classifier's label with the highest confidence; nil for noise.
  public let label: String?
  public let confidence: Double?
  /// The loudest buffer from the event's start until it was closed.
  public let peak: Double
}

public enum DetectorOutput: Equatable {
  /// An event began; the session may start its clip.
  case started(id: Int)
  case ended(id: Int, event: SoundEvent)
  /// A loud stretch turned out to carry a label: noise event [from] is
  /// dropped and its clip belongs to event [to].
  case handedOver(from: Int, to: Int)
}

/// Decides when sound events start and end, from each audio buffer's level
/// and from the classifier's results, all in seconds from the start.
///
/// - A labelled event of a kind starts with a result whose confidence for
///   one of the kind's labels is at least 0.6 and ends once 2 s pass with
///   no such result; it spans from its first result's start to its last
///   result's end.
/// - A noise event is a run of buffers at least 20 dB above the floor for
///   at least 1 s while no labelled event is open; it ends with the first
///   buffer under that.
public struct EventDetector {
  static let confident = 0.6
  static let quietToEnd = 2.0
  static let noiseAbove = 20.0
  static let noiseSeconds = 1.0
  static let classifyAbove = 10.0
  static let history = 10.0

  /// Whether a buffer at [level] is worth classifying.
  public static func shouldClassify(level: Double, floor: Double) -> Bool {
    level >= floor + classifyAbove
  }

  private struct Labelled {
    let id: Int
    let at: Double
    var lastAbove: Double
    var label: String
    var confidence: Double
    var peak: Double
  }

  private struct Loud {
    var id: Int?
    let start: Double
    var end: Double
    var peak: Double
    /// A labelled event covered it, so it is no noise event.
    var labelled: Bool
  }

  private var open: [SoundKind: Labelled] = [:]
  private var loud: Loud?
  private var recent: [(at: Double, level: Double)] = []
  private var lastID = 0
  private var now = 0.0

  public init() {}

  public mutating func level(
    _ level: Double, floor: Double, at t: Double, duration: Double
  ) -> [DetectorOutput] {
    var out: [DetectorOutput] = []
    now = max(now, t + duration)
    recent.append((t, level))
    recent.removeAll { $0.at < now - Self.history }
    for kind in open.keys { open[kind]!.peak = max(open[kind]!.peak, level) }
    if level >= floor + Self.noiseAbove {
      if var run = loud {
        run.end = t + duration
        run.peak = max(run.peak, level)
        loud = run
      } else {
        loud = Loud(start: t, end: t + duration, peak: level, labelled: !open.isEmpty)
      }
      if let run = loud, run.id == nil, !run.labelled,
        run.end - run.start >= Self.noiseSeconds
      {
        lastID += 1
        loud!.id = lastID
        out.append(.started(id: lastID))
      }
    } else if let run = loud {
      loud = nil
      out += endNoise(run)
    }
    return out + closeQuiet()
  }

  public mutating func classification(
    _ confidences: [String: Double], from t0: Double, to t1: Double
  ) -> [DetectorOutput] {
    var out: [DetectorOutput] = []
    now = max(now, t1)
    var best: [SoundKind: (label: String, confidence: Double)] = [:]
    for (label, confidence) in confidences {
      guard confidence >= Self.confident, let kind = SoundKind.of(label: label) else {
        continue
      }
      if confidence > best[kind]?.confidence ?? 0 { best[kind] = (label, confidence) }
    }
    for kind in SoundKind.allCases {
      guard let found = best[kind] else { continue }
      if var event = open[kind] {
        event.lastAbove = max(event.lastAbove, t1)
        if found.confidence > event.confidence {
          event.label = found.label
          event.confidence = found.confidence
        }
        open[kind] = event
        continue
      }
      lastID += 1
      let peak = recent.filter { $0.at >= t0 }.map(\.level).max() ?? Level.silence
      open[kind] = Labelled(
        id: lastID, at: t0, lastAbove: t1, label: found.label,
        confidence: found.confidence, peak: peak)
      out.append(.started(id: lastID))
      if var run = loud, !run.labelled {
        run.labelled = true
        loud = run
        if let noise = run.id { out.append(.handedOver(from: noise, to: lastID)) }
      }
    }
    return out + closeQuiet()
  }

  /// Ends every open event, as the session stops at [t].
  public mutating func finish(at t: Double) -> [DetectorOutput] {
    now = max(now, t)
    var out = open.values.sorted { $0.id < $1.id }.map(ended)
    open = [:]
    if let run = loud { out += endNoise(run) }
    loud = nil
    return out
  }

  private mutating func closeQuiet() -> [DetectorOutput] {
    let done = open.filter { now >= $0.value.lastAbove + Self.quietToEnd }
    for kind in done.keys { open[kind] = nil }
    return done.values.sorted { $0.id < $1.id }.map(ended)
  }

  private func ended(_ event: Labelled) -> DetectorOutput {
    let kind = SoundKind.of(label: event.label)!
    return .ended(
      id: event.id,
      event: SoundEvent(
        kind: kind, at: event.at, seconds: event.lastAbove - event.at,
        label: event.label, confidence: event.confidence, peak: event.peak))
  }

  private func endNoise(_ run: Loud) -> [DetectorOutput] {
    guard let id = run.id, !run.labelled else { return [] }
    return [
      .ended(
        id: id,
        event: SoundEvent(
          kind: .noise, at: run.start, seconds: run.end - run.start,
          label: nil, confidence: nil, peak: run.peak))
    ]
  }
}
