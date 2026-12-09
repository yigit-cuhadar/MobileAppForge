import CoreML
import Foundation
import NightCaptureCore
import SoundAnalysis

/// A classifier whose request also classifies a live stream, for
/// listening.
protocol RequestingSoundClassifier: SoundClassifier {
  func request() throws -> SNClassifySoundRequest
}

extension RequestingSoundClassifier {
  func confidences(of url: URL) throws -> [String: Double] {
    try highestConfidences(of: url, request: request())
  }
}

/// Apple's built-in classifier (`.version1`), the morning pass's model
/// unless the app gives one ([CoreMLSoundClassifier]). It fails on a file
/// while the app records and needs the GPU, which iOS refuses in the
/// background, so /// the morning pass runs it only after the microphone is off and while
/// the app is active. Listening runs it on its stream, in the foreground.
struct AppleSoundClassifier: RequestingSoundClassifier {
  let model = "apple-sound-v1"

  static func labels() throws -> [String] {
    try SNClassifySoundRequest(classifierIdentifier: .version1).knownClassifications
  }

  func request() throws -> SNClassifySoundRequest {
    try SNClassifySoundRequest(classifierIdentifier: .version1)
  }
}

/// A sound classifier model the app gives as a `.mlmodel` file (a Create
/// ML sound classifier, or one shaped like it), compiled when created. Its
/// labels name the kinds as Apple's do (`snoring`, `cough`, `speech`).
struct CoreMLSoundClassifier: RequestingSoundClassifier {
  let model: String
  private let compiled: MLModel

  init(model: String, path: String) throws {
    self.model = model
    let url = try MLModel.compileModel(at: URL(fileURLWithPath: path))
    defer { try? FileManager.default.removeItem(at: url) }
    compiled = try MLModel(contentsOf: url)
  }

  func request() throws -> SNClassifySoundRequest {
    try SNClassifySoundRequest(mlModel: compiled)
  }
}

/// The highest confidence of each label across the windows of [url].
private func highestConfidences(
  of url: URL, request: SNClassifySoundRequest
) throws -> [String: Double] {
  let analyzer = try SNAudioFileAnalyzer(url: url)
  let observer = HighestConfidences()
  try analyzer.add(request, withObserver: observer)
  analyzer.analyze()
  if let error = observer.error { throw error }
  return observer.highest
}

private final class HighestConfidences: NSObject, SNResultsObserving {
  var highest: [String: Double] = [:]
  var error: Error?

  func request(_ request: SNRequest, didProduce result: SNResult) {
    guard let result = result as? SNClassificationResult else { return }
    for classification in result.classifications {
      highest[classification.identifier] = max(
        highest[classification.identifier] ?? 0, classification.confidence)
    }
  }

  func request(_ request: SNRequest, didFailWithError error: Error) {
    self.error = error
  }
}
