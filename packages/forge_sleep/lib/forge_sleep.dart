/// Sleep from a night log, in pure Dart: a night log in, a night out.
///
/// ## Main pieces
///
/// - [NightLog.parse] reads a night log; [NightLog] holds the format.
/// - [analyseNight] turns a log and the user's [SleepTargets] into a
///   [NightAnalysis]: the [StageSegment] timeline, [SleepMetrics] and a
///   [SleepScore]. Minutes are scored sleep or wake from their
///   accelerometer activity in the manner of Cole-Kripke, normalised to
///   the night's own median and 95th percentile; sleep is light or deep.
///   A night without movement signal is flagged low signal and reports
///   only its times.
/// - [scoreManualNight] scores a night known only by its bed and wake
///   times; [fullScore] scores a night measured elsewhere (a watch's
///   stages) with the same formula, its clock times from [clockMinutes];
///   [sleepDebt] sums the last two weeks' shortfall.
/// - [smartWakeNow] says whether a smart alarm rings now, from the
///   epochs of a night still being recorded: inside the wake window, when
///   the latest minutes say light sleep or awake.
/// - [SleepConstants] holds every tunable number and the score's version.
///
/// No setup outside Dart.
library;

export 'src/night_analysis.dart'
    show NightAnalysis, SleepMetrics, SleepStage, StageSegment, analyseNight;
export 'src/night_log.dart'
    show NightEnd, NightEndReason, NightEpoch, NightGap, NightLog, SoundEvent;
export 'src/sleep_constants.dart' show SleepConstants;
export 'src/sleep_debt.dart' show sleepDebt;
export 'src/sleep_score.dart'
    show SleepScore, SleepTargets, clockMinutes, fullScore, scoreManualNight;
export 'src/smart_wake.dart' show smartWakeNow;
