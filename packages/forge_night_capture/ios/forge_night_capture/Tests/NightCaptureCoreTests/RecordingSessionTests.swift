import XCTest

@testable import NightCaptureCore

final class RecordingSessionTests: XCTestCase {
  private final class Session: RecordingSession {
    var calls: [(mode: SessionMode, options: Set<SessionOption>)] = []

    func setPlayAndRecord(_ mode: SessionMode, options: Set<SessionOption>) {
      calls.append((mode, options))
    }
  }

  func testEveryModeIsSetWithBothOptions() throws {
    let session = Session()
    for mode in [SessionMode.playback, .measurement, .playback] { try session.record(in: mode) }
    XCTAssertEqual(session.calls.map(\.mode), [.playback, .measurement, .playback])
    for call in session.calls {
      XCTAssertEqual(call.options, [.mixWithOthers, .defaultToSpeaker])
    }
  }
}
