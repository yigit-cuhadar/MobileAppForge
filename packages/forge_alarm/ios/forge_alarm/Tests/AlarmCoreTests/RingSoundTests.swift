import Foundation
import XCTest

@testable import AlarmCore

final class RingSoundTests: XCTestCase {
  let now = Date(timeIntervalSince1970: 1_800_000_000)

  func testAPlayingToneLeavesTheNotificationSilent() {
    var sound = RingSound()
    XCTAssertNil(sound.check(playing: true, at: now) { XCTFail("not restarted"); return true })
    XCTAssertFalse(sound.fallback)
  }

  /// A night ending or headphones unplugged stop the tone with no
  /// interruption: the check starts it again.
  func testAToneStoppedWithoutAnInterruptionIsRestarted() {
    var sound = RingSound()
    var restarts = 0
    let post = sound.check(playing: false, at: now) {
      restarts += 1
      return true
    }
    XCTAssertEqual(restarts, 1)
    XCTAssertNil(post, "the tone plays again: nothing to sound")
    XCTAssertFalse(sound.fallback)
  }

  func testAToneThatWillNotRestartSoundsTheNotificationOnce() {
    var sound = RingSound()
    XCTAssertEqual(sound.check(playing: false, at: now) { false }, .sounding)
    XCTAssertTrue(sound.fallback)
    XCTAssertNil(sound.check(playing: false, at: now + 5) { false }, "once")
    XCTAssertNil(sound.toneStopped())
  }

  /// The tone back: the sounding notification is replaced by a silent
  /// one, so the two never play together.
  func testTheToneBackSilencesTheNotification() {
    var sound = RingSound()
    XCTAssertEqual(sound.toneStopped(), .sounding)
    XCTAssertEqual(sound.check(playing: false, at: now) { true }, .silent)
    XCTAssertFalse(sound.fallback)
    XCTAssertNil(sound.toneStarted())
    XCTAssertEqual(sound.toneStopped(), .sounding, "a later stop sounds again")
  }

  func testATonePlayingOnItsOwnAlsoSilencesTheNotification() {
    var sound = RingSound()
    _ = sound.toneStopped()
    XCTAssertEqual(sound.check(playing: true, at: now) { false }, .silent)
  }

  /// A player can say it plays while nothing is heard.
  func testAToneThatStandsStillDoesNotMove() {
    var sound = RingSound()
    XCTAssertTrue(sound.moves(position: 0, at: now), "the first look tells nothing")
    XCTAssertTrue(sound.moves(position: 5, at: now + 5))
    XCTAssertTrue(sound.moves(position: 5, at: now + 5.2), "too soon to tell")
    XCTAssertFalse(sound.moves(position: 5, at: now + 10))
    XCTAssertFalse(sound.moves(position: 5, at: now + 15))
    XCTAssertTrue(sound.moves(position: 2, at: now + 20), "looped")
  }

  func testAToneStartedAgainIsLookedAtAfresh() {
    var sound = RingSound()
    _ = sound.moves(position: 0, at: now)
    XCTAssertFalse(sound.moves(position: 0, at: now + 5))
    XCTAssertNil(sound.check(playing: false, at: now + 5) { true })
    XCTAssertTrue(sound.moves(position: 0, at: now + 6.5))
  }

  /// Opening the app for the notification's Stop or Snooze must not start
  /// the tone first.
  func testTheToneWaitsAfterTheAppBecomesActive() {
    var sound = RingSound()
    _ = sound.toneStopped()
    sound.becameActive(at: now)
    XCTAssertTrue(sound.held(at: now + RingSound.hold - 0.1))
    XCTAssertNil(
      sound.check(playing: false, at: now + 1) { XCTFail("held"); return true })
    XCTAssertTrue(sound.fallback)
    XCTAssertFalse(sound.held(at: now + RingSound.hold))
    XCTAssertEqual(sound.check(playing: false, at: now + RingSound.hold) { true }, .silent)
  }

  func testACheckWithinTheHoldDoesNotSoundTheNotification() {
    var sound = RingSound()
    sound.becameActive(at: now)
    XCTAssertNil(
      sound.check(playing: false, at: now + 1) { XCTFail("held"); return false })
    XCTAssertFalse(sound.fallback)
    XCTAssertEqual(sound.check(playing: false, at: now + RingSound.hold) { false }, .sounding)
  }
}
