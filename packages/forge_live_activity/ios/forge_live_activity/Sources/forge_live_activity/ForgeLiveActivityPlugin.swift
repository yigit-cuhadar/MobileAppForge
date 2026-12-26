import ActivityKit
import Flutter
import UIKit
import os

private let log = OSLog(subsystem: "forge_live_activity", category: "presses")

/// The app's Live Activities, driven from Dart (`LiveActivity`), at most
/// one per id the app names.
///
/// The attributes type is shared with the app's widget extension by name:
/// the extension cannot link this plugin, so it declares the same type,
/// exactly as follows, and decodes `json` into the app's own content,
/// picking the content and view by `id`:
///
/// ```swift
/// struct ForgeLiveActivityAttributes: ActivityAttributes {
///   struct ContentState: Codable, Hashable {
///     var json: String
///   }
///
///   var id: String?
/// }
/// ```
///
/// `id` is the one Dart's `LiveActivity` was made with, nil in an activity
/// started by a version before ids (drawn as before, and ended by the next
/// `show` or `end` of any id); `json` is the content Dart passed to
/// `show`, JSON-encoded.
@available(iOS 16.1, *)
struct ForgeLiveActivityAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    var json: String
  }

  var id: String?
}

/// Channels: `forge_live_activity` ("show", "end" with an id, "takeTap";
/// "tapped" to Dart) and `forge_live_activity/presses` ("takePresses" with
/// an id; "press" to Dart). Below iOS 16.2 nothing shows and "show"
/// answers nil.
///
/// Set by the app in `application(_:didFinishLaunchingWithOptions:)`:
/// [tapURLs], and, with buttons, [contentAfterPress]; the app's button
/// intents call [press(_:activity:)].
public class ForgeLiveActivityPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  /// The extension's widgetURLs. Taken here, not through Flutter's deep
  /// linking (`FlutterDeepLinkingEnabled` off), and the last one tapped is
  /// kept until Dart takes it, so a tap that launched the app is not lost.
  public static var tapURLs: Set<URL> = []

  /// The content to show at once when a button is pressed, before Dart
  /// handles it: given the activity's id, the button's action and the
  /// shown content's JSON, the new JSON and its stale date; nil leaves it
  /// as it is.
  @MainActor public static var contentAfterPress:
    ((_ id: String, _ action: String, _ json: String) -> (json: String, staleDate: Date?)?)?

  /// The registrar keeps neither the scene delegate nor the channels.
  private static var instance: ForgeLiveActivityPlugin?
  @MainActor private static var presses: FlutterMethodChannel?

  private let channel: FlutterMethodChannel
  private var tapped: URL?

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "forge_live_activity", binaryMessenger: registrar.messenger())
    let instance = ForgeLiveActivityPlugin(channel: channel)
    Self.instance = instance
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addSceneDelegate(instance)
    let presses = FlutterMethodChannel(
      name: "forge_live_activity/presses", binaryMessenger: registrar.messenger())
    presses.setMethodCallHandler { call, result in
      guard call.method == "takePresses", let id = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(KeptPresses.take(id))
    }
    MainActor.assumeIsolated { Self.presses = presses }
    KeptPresses.dropUnsorted()
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "takeTap" {
      result(tapped?.absoluteString)
      tapped = nil
      return
    }
    guard #available(iOS 16.2, *) else {
      result(nil)
      return
    }
    guard let args = call.arguments as? [String: Any], let id = args["id"] as? String else {
      result(FlutterError(code: "bad-args", message: "\(call.method) needs an id", details: nil))
      return
    }
    switch call.method {
    case "show":
      guard let json = args["json"] as? String else {
        result(FlutterError(code: "bad-args", message: "show needs json", details: nil))
        return
      }
      let staleDate = (args["staleAt"] as? NSNumber).map {
        Date(timeIntervalSince1970: $0.doubleValue / 1000)
      }
      Task { @MainActor in
        do {
          result(try await Activities.show(id: id, json: json, staleDate: staleDate))
        } catch {
          result(FlutterError(code: "show-failed", message: error.localizedDescription, details: nil))
        }
      }
    case "end":
      Task { @MainActor in
        await Activities.end(id: id)
        result(nil)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// A button on the activity [id] pressed ([action] is the app's name
  /// for it), from the app's `LiveActivityIntent`, which runs in the app's
  /// process, also when it launched the app in the background without a
  /// scene, so without Flutter: the activity, active or stale, shows
  /// [contentAfterPress] at once, and Dart gets the press now when it
  /// listens to that id's presses, else once it does (kept until then,
  /// also across launches), with the time it was pressed; Dart drops those
  /// it finds too old. Returns once Dart has handled it, so iOS keeps the
  /// app awake until then.
  @MainActor public static func press(_ action: String, activity id: String) async {
    let at = Int((Date().timeIntervalSince1970 * 1000).rounded())
    if #available(iOS 16.2, *), let contentAfterPress {
      await Activities.update(id: id) { contentAfterPress(id, action, $0) }
    }
    guard let presses else {
      os_log("%{public}@ on %{public}@ kept: Flutter does not run", log: log, action, id)
      KeptPresses.keep(action, of: id, at: at)
      return
    }
    let taken = await withCheckedContinuation { continuation in
      presses.invokeMethod("press", arguments: ["id": id, "action": action, "at": at]) { result in
        continuation.resume(
          returning: !(result is FlutterError)
            && (result as AnyObject?) !== FlutterMethodNotImplemented
        )
      }
    }
    os_log(
      "%{public}@ on %{public}@ %{public}@ after %.0f ms", log: log, action, id,
      taken ? "answered" : "kept, as nobody listens,",
      Date().timeIntervalSince1970 * 1000 - Double(at))
    if !taken {
      KeptPresses.keep(action, of: id, at: at)
    }
  }

  // Selectors pinned, so a renamed Swift signature cannot silently stop
  // matching the optional protocol methods.
  @objc(scene:willConnectToSession:options:)
  public func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    // Only noted: the launch is left to the others.
    _ = open(connectionOptions?.urlContexts ?? [])
    return false
  }

  @objc(scene:openURLContexts:)
  public func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    open(URLContexts)
  }

  private func open(_ contexts: Set<UIOpenURLContext>) -> Bool {
    guard let url = contexts.map(\.url).first(where: { Self.tapURLs.contains($0) }) else {
      return false
    }
    tapped = url
    channel.invokeMethod("tapped", arguments: nil)
    return true
  }
}

/// One activity at a time per id; each call acts only on its id's. Without
/// push updates the app updates and ends it only while it runs; its stale
/// date lets the extension draw it differently from then on by itself.
/// When the user swiped it away or iOS ended it (8 hours), the next show
/// starts a new one.
@available(iOS 16.2, *)
private enum Activities {
  typealias Attributes = ForgeLiveActivityAttributes

  /// Whether it shows; false with Live Activities turned off. Throws when
  /// the app may not start one (not in front).
  @MainActor static func show(id: String, json: String, staleDate: Date?) async throws -> Bool {
    await endUnnamed()
    let content = ActivityContent(state: Attributes.ContentState(json: json), staleDate: staleDate)
    let running = activities(id).filter {
      $0.activityState == .active || $0.activityState == .stale
    }
    if let current = running.first {
      await current.update(content)
      for extra in running.dropFirst() {
        await extra.end(nil, dismissalPolicy: .immediate)
      }
      return true
    }
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
    // One iOS ended (8 hours) stays on the lock screen up to 4 hours more:
    // removed, so it is not shown next to the new one.
    for ended in activities(id) where ended.activityState == .ended {
      await ended.end(nil, dismissalPolicy: .immediate)
    }
    _ = try Activity<Attributes>.request(
      attributes: Attributes(id: id), content: content, pushType: nil)
    return true
  }

  /// Each active or stale one shown as [change] makes its JSON, where it
  /// gives one; a stale one is active again until its new stale date.
  @MainActor static func update(
    id: String, _ change: (String) -> (json: String, staleDate: Date?)?
  ) async {
    for activity in activities(id)
    where activity.activityState == .active || activity.activityState == .stale {
      guard let changed = change(activity.content.state.json) else { continue }
      await activity.update(
        ActivityContent(
          state: Attributes.ContentState(json: changed.json), staleDate: changed.staleDate))
    }
  }

  @MainActor static func end(id: String) async {
    await endUnnamed()
    for activity in activities(id) {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }

  /// Those started by a version before ids, which no id reaches.
  @MainActor private static func endUnnamed() async {
    for activity in Activity<Attributes>.activities where activity.attributes.id == nil {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }

  @MainActor private static func activities(_ id: String) -> [Activity<Attributes>] {
    Activity<Attributes>.activities.filter { $0.attributes.id == id }
  }
}

/// Presses Dart has not taken yet, per activity id, kept across launches:
/// one pressed while the app did not run reaches Dart when it next listens
/// to that id's presses.
private enum KeptPresses {
  private static let key = "forgeLiveActivityKeptPresses"

  private static var kept: [String: [String]] {
    get { UserDefaults.standard.dictionary(forKey: key) as? [String: [String]] ?? [:] }
    set { UserDefaults.standard.set(newValue, forKey: key) }
  }

  /// As "<milliseconds since the epoch>:<action>".
  static func keep(_ action: String, of id: String, at: Int) {
    kept[id, default: []].append("\(at):\(action)")
  }

  static func take(_ id: String) -> [String] {
    defer { kept[id] = nil }
    return kept[id] ?? []
  }

  /// Drops those a version before ids kept, which name no activity.
  static func dropUnsorted() {
    UserDefaults.standard.removeObject(forKey: "forgeLiveActivityPresses")
  }
}
