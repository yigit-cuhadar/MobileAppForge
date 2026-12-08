import Foundation

/// Classifies one recorded file: the highest confidence of each label
/// across its windows. The morning pass sees only this, so the model can
/// be swapped.
public protocol SoundClassifier {
  /// The model's id, which every event it classifies records.
  var model: String { get }
  func confidences(of url: URL) throws -> [String: Double]
}

/// The morning pass over one night log, after the microphone is off: an
/// `event` line for every `sound` line that has none, written in chunks so
/// progress outlasts a suspension, then the segment files no event keeps
/// (and those no `sound` line names) are deleted. Run again after a kill
/// or a stop, it goes on where it was.
public enum Morning {
  public static let chunk = 25

  /// Whether it finished; false when [keepGoing] (asked before and after
  /// each chunk is classified) said to stop, with that chunk unwritten. A
  /// file that fails to classify is an unclassified noise event. When the
  /// log cannot be written, the rest are written as unclassified noise if
  /// it can be, the files are
  /// cleaned up and the error is thrown.
  @discardableResult
  public static func run(
    logURL: URL, classifier: SoundClassifier, keepGoing: () -> Bool = { true },
    onFailure: (String, Error) -> Void = { _, _ in }
  ) throws -> Bool {
    let folder = logURL.deletingLastPathComponent()
    let text = try read(logURL)
    var pending = MorningPass.pending(log: text)
    var failure: Error?
    while !pending.isEmpty {
      guard keepGoing() else { return false }
      let classified = pending.prefix(chunk).map { sound in
        let url = folder.appendingPathComponent(sound.file)
        var confidences: [String: Double]?
        do {
          confidences = try classifier.confidences(of: url)
        } catch {
          onFailure(sound.file, error)
        }
        return (
          sound: sound, event: MorningPass.event(
            sound.segment, confidences: confidences, model: classifier.model),
          fileExists: FileManager.default.fileExists(atPath: url.path)
        )
      }
      guard keepGoing() else { return false }
      do {
        try append(MorningPass.lines(classified), to: logURL)
      } catch {
        failure = error
        break
      }
      pending.removeFirst(classified.count)
    }
    if failure != nil {
      let noise = pending.map { sound in
        (
          sound: sound, event: MorningPass.event(sound.segment, confidences: nil, model: classifier.model),
          fileExists: false
        )
      }
      try? append(MorningPass.lines(noise), to: logURL)
    }
    let after = (try? read(logURL)) ?? text
    let base = String(logURL.deletingPathExtension().lastPathComponent)
    let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    for name in MorningPass.unkept(log: after)
      + MorningPass.orphans(log: after, base: base, files: files)
    {
      try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
    }
    if let failure { throw failure }
    return true
  }

  /// Appends the `end` line from the `stop` line, once the pass is done;
  /// nothing without a `stop` line or with an `end` already.
  public static func end(logURL: URL) throws {
    if let end = MorningPass.end(log: try read(logURL)) { try append(end, to: logURL) }
  }

  private static func read(_ url: URL) throws -> String {
    String(decoding: try Data(contentsOf: url), as: UTF8.self)
  }

  /// One write, synced; on failure the log is cut back to where it was,
  /// so no half line stays in it.
  private static func append(_ text: String, to url: URL) throws {
    guard !text.isEmpty else { return }
    let file = try FileHandle(forWritingTo: url)
    defer { try? file.close() }
    let length = try file.seekToEnd()
    do {
      try file.write(contentsOf: Data(text.utf8))
      try file.synchronize()
    } catch {
      try? file.truncate(atOffset: length)
      throw error
    }
  }
}
