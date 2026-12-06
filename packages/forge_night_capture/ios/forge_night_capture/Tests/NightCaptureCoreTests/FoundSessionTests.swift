// Runs on a Mac, from the forge's root:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
import XCTest

@testable import NightCaptureCore

final class FoundSessionTests: XCTestCase {
  func testTheStartSaves() {
    var found = FoundSession<String>()
    found.save { "soloAmbient" }
    XCTAssertEqual(found.saved, "soloAmbient")
  }

  func testARestartKeepsWhatTheStartSaved() {
    var found = FoundSession<String>()
    found.save { "soloAmbient" }
    var read = false
    found.save {
      read = true
      return "playAndRecord"
    }
    // After a media services reset an alarm may have set its own first.
    found.save { "playback" }
    XCTAssertFalse(read)
    XCTAssertEqual(found.saved, "soloAmbient")
  }

  func testTheEndRestoresOnceAndClears() {
    var found = FoundSession<String>()
    found.save { "ambient" }
    XCTAssertEqual(found.take(), "ambient")
    XCTAssertNil(found.saved)
    XCTAssertNil(found.take())
  }

  func testTheNextNightSavesAgain() {
    var found = FoundSession<String>()
    found.save { "soloAmbient" }
    _ = found.take()
    found.save { "playback" }
    XCTAssertEqual(found.take(), "playback")
  }
}
