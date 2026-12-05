import AVFoundation

/// One segment file: mono samples at the input's rate in, mono AAC at 16 kHz out.
final class SegmentWriter {
  private let file: AVAudioFile
  private let input: AVAudioFormat
  private let converter: AVAudioConverter

  init(url: URL, sampleRate: Double) throws {
    input = AVAudioFormat(
      commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false)!
    file = try AVAudioFile(
      forWriting: url,
      settings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: 16_000,
        AVNumberOfChannelsKey: 1,
      ],
      commonFormat: .pcmFormatFloat32,
      interleaved: false)
    guard let converter = AVAudioConverter(from: input, to: file.processingFormat) else {
      throw CaptureError.audioUnavailable("No converter for segments")
    }
    self.converter = converter
  }

  func write<C: Collection>(_ samples: C) throws where C.Element == Float {
    guard !samples.isEmpty,
      let buffer = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: AVAudioFrameCount(samples.count))
    else { return }
    let channel = buffer.floatChannelData![0]
    for (index, sample) in samples.enumerated() { channel[index] = sample }
    buffer.frameLength = AVAudioFrameCount(samples.count)
    try convert(buffer)
  }

  func close() {
    try? convert(nil)
    file.close()
  }

  /// Converts [buffer], or with nil drains the converter's last samples.
  private func convert(_ buffer: AVAudioPCMBuffer?) throws {
    let ratio = file.processingFormat.sampleRate / input.sampleRate
    let capacity = AVAudioFrameCount(Double(buffer?.frameLength ?? 0) * ratio) + 1024
    guard let out = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity)
    else { return }
    var given = false
    var error: NSError?
    let status = converter.convert(to: out, error: &error) { _, inputStatus in
      if let buffer, !given {
        given = true
        inputStatus.pointee = .haveData
        return buffer
      }
      inputStatus.pointee = buffer == nil ? .endOfStream : .noDataNow
      return nil
    }
    if status == .error {
      throw error ?? CaptureError.audioUnavailable("Segment conversion failed")
    }
    if out.frameLength > 0 { try file.write(from: out) }
  }
}
