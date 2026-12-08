// Classifies audio files as forge_night_capture's morning pass does: each
// label's highest confidence across SoundAnalysis' windows, with Apple's
// built-in classifier or a `.mlmodel` sound classifier.
//
//   classify (builtin | <model.mlmodel>) < paths, one per line
//
// Prints one JSON array, in the paths' order: each file's confidences by
// label, or null when it could not be classified. It prints no path.
import CoreML
import Foundation
import SoundAnalysis

final class Highest: NSObject, SNResultsObserving {
  var highest: [String: Double] = [:]
  var failed = false

  func request(_ request: SNRequest, didProduce result: SNResult) {
    guard let result = result as? SNClassificationResult else { return }
    for classification in result.classifications {
      highest[classification.identifier] = max(
        highest[classification.identifier] ?? 0, classification.confidence)
    }
  }

  func request(_ request: SNRequest, didFailWithError error: Error) {
    failed = true
  }
}

func classify(_ path: String, _ request: () throws -> SNClassifySoundRequest) -> [String: Double]? {
  do {
    let analyzer = try SNAudioFileAnalyzer(url: URL(fileURLWithPath: path))
    let observer = Highest()
    try analyzer.add(try request(), withObserver: observer)
    analyzer.analyze()
    return observer.failed ? nil : observer.highest
  } catch {
    return nil
  }
}

let model = CommandLine.arguments[1]
let compiled: MLModel?
if model == "builtin" {
  compiled = nil
} else {
  let url = try MLModel.compileModel(at: URL(fileURLWithPath: model))
  compiled = try MLModel(contentsOf: url)
  try? FileManager.default.removeItem(at: url)
}
var results: [Any] = []
while let line = readLine() {
  let found = classify(line) {
    if let compiled { return try SNClassifySoundRequest(mlModel: compiled) }
    return try SNClassifySoundRequest(classifierIdentifier: .version1)
  }
  results.append(found.map { $0 as Any } ?? NSNull())
}
let data = try JSONSerialization.data(withJSONObject: results)
FileHandle.standardOutput.write(data)
