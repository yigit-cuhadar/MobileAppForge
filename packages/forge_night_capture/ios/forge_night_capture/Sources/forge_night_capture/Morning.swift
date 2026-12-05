import Foundation
import NightCaptureCore

/// The morning pass over one night log, after the microphone is off: an
/// `event` line for every `sound` line that has none, then the segment
/// files no event keeps are deleted. Safe to run again after a kill.
enum Morning {
  /// Throws only when the log cannot be read or written; a file that fails
  /// to classify is a noise event.
  static func run(logURL: URL, classifier: SoundClassifier = AppleSoundClassifier()) throws {
    let folder = logURL.deletingLastPathComponent()
    let pending = MorningPass.pending(log: try text(of: logURL))
    if !pending.isEmpty {
      let classified = pending.map { sound in
        let url = folder.appendingPathComponent(sound.file)
        var confidences: [String: Double]?
        do {
          confidences = try classifier.confidences(of: url)
        } catch {
          log.error("Not classified \(sound.file): \(error.localizedDescription)")
        }
        return (
          sound: sound, event: MorningPass.event(sound.segment, confidences: confidences),
          fileExists: FileManager.default.fileExists(atPath: url.path)
        )
      }
      let file = try FileHandle(forWritingTo: logURL)
      defer { try? file.close() }
      try file.seekToEnd()
      try file.write(contentsOf: Data(MorningPass.lines(classified).utf8))
      try file.synchronize()
    }
    for name in MorningPass.unkept(log: try text(of: logURL)) {
      try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
    }
  }

  private static func text(of url: URL) throws -> String {
    String(decoding: try Data(contentsOf: url), as: UTF8.self)
  }
}
