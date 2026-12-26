import Foundation

/// One second of silence as a WAV file: 16-bit mono PCM at 8 kHz.
public enum Silence {
  public static let wav: Data = {
    let rate: UInt32 = 8000
    let bytes = rate * 2
    var data = Data()
    func text(_ value: String) { data.append(contentsOf: value.utf8) }
    func number<T: FixedWidthInteger>(_ value: T) {
      withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
    text("RIFF")
    number(36 + bytes)
    text("WAVEfmt ")
    number(UInt32(16))
    number(UInt16(1))  // PCM
    number(UInt16(1))  // channels
    number(rate)
    number(bytes)  // a second
    number(UInt16(2))  // a frame
    number(UInt16(16))  // bits
    text("data")
    number(bytes)
    data.append(Data(count: Int(bytes)))
    return data
  }()
}
