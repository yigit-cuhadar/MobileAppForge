import Foundation
import SoundAnalysis

/// Classifies one recorded file: the highest confidence of each label
/// across its windows. The morning pass sees only this, so the model can
/// be swapped here.
protocol SoundClassifier {
  func confidences(of url: URL) throws -> [String: Double]
}

/// Apple's built-in classifier (`.version1`). It fails while the app
/// records, so it runs only after the microphone is off.
struct AppleSoundClassifier: SoundClassifier {
  static func labels() throws -> [String] {
    try SNClassifySoundRequest(classifierIdentifier: .version1).knownClassifications
  }

  func confidences(of url: URL) throws -> [String: Double] {
    let analyzer = try SNAudioFileAnalyzer(url: url)
    let observer = HighestConfidences()
    try analyzer.add(SNClassifySoundRequest(classifierIdentifier: .version1), withObserver: observer)
    analyzer.analyze()
    if let error = observer.error { throw error }
    return observer.highest
  }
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
