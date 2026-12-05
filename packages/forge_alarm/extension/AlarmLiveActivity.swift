import AlarmKit
import SwiftUI
import WidgetKit

/// Declared exactly as forge_alarm declares it: the two match by name.
struct ForgeAlarmMetadata: AlarmMetadata {}

@main
struct AlarmWidgets: WidgetBundle {
  var body: some Widget { AlarmLiveActivity() }
}

/// The alarm while snoozed, on the Lock Screen and in the Dynamic Island.
/// A starting point: its look is the app's.
struct AlarmLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: AlarmAttributes<ForgeAlarmMetadata>.self) { context in
      AlarmCountdown(context: context).padding()
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.center) { AlarmCountdown(context: context) }
      } compactLeading: {
        Image(systemName: "alarm")
      } compactTrailing: {
        AlarmTimer(state: context.state)
      } minimal: {
        Image(systemName: "alarm")
      }
    }
  }
}

struct AlarmCountdown: View {
  let context: ActivityViewContext<AlarmAttributes<ForgeAlarmMetadata>>

  var body: some View {
    HStack {
      if let title = context.attributes.presentation.countdown?.title { Text(title) }
      Spacer()
      AlarmTimer(state: context.state)
    }
  }
}

struct AlarmTimer: View {
  let state: AlarmPresentationState

  var body: some View {
    if case .countdown(let countdown) = state.mode {
      Text(timerInterval: Date.now...countdown.fireDate, countsDown: true).monospacedDigit()
    }
  }
}
