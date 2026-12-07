import 'package:forge_core/forge_core.dart';

import 'health_models.dart';
import 'health_steps.dart';
import 'sleep_models.dart';
import 'sleep_night.dart';

class GetHealthAvailability implements UseCase<HealthAvailability, NoParams> {
  const GetHealthAvailability(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<HealthAvailability>> call([
    NoParams params = const NoParams(),
  ]) => _repository.availability();
}

class GetStepsPermission implements UseCase<HealthPermission, NoParams> {
  const GetStepsPermission(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<HealthPermission>> call([NoParams params = const NoParams()]) =>
      _repository.permission();
}

/// Asks for steps, workouts and heart rate; answers for steps.
class RequestHealthPermission implements UseCase<HealthPermission, NoParams> {
  const RequestHealthPermission(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<HealthPermission>> call([NoParams params = const NoParams()]) =>
      _repository.requestPermission();
}

class GetStepsOn implements UseCase<int, DateTime> {
  const GetStepsOn(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<int>> call(DateTime params) => _repository.stepsOn(params);
}

class GetDailySteps
    implements UseCase<List<DailySteps>, ({DateTime first, DateTime last})> {
  const GetDailySteps(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<List<DailySteps>>> call(
    ({DateTime first, DateTime last}) params,
  ) => _repository.dailySteps(params.first, params.last);
}

class OpenHealthSettings implements UseCase<void, NoParams> {
  const OpenHealthSettings(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<void>> call([NoParams params = const NoParams()]) =>
      _repository.openSettings();
}

class GetWorkoutsPermission implements UseCase<HealthPermission, NoParams> {
  const GetWorkoutsPermission(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<HealthPermission>> call([NoParams params = const NoParams()]) =>
      _repository.workoutsPermission();
}

class GetHealthWorkouts
    implements UseCase<List<HealthWorkout>, ({DateTime first, DateTime last})> {
  const GetHealthWorkouts(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<List<HealthWorkout>>> call(
    ({DateTime first, DateTime last}) params,
  ) => _repository.workouts(params.first, params.last);
}

class GetSleepPermission implements UseCase<HealthPermission, NoParams> {
  const GetSleepPermission(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<HealthPermission>> call([NoParams params = const NoParams()]) =>
      _repository.sleepPermission();
}

/// The nights ending on the local wake days from [first] to [last]
/// inclusive, oldest first, read at once with a day more on each side;
/// days without sleep are left out. At most [maxStepDays] days.
class GetSleepNights
    implements UseCase<List<SleepNight>, ({DateTime first, DateTime last})> {
  const GetSleepNights(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<List<SleepNight>>> call(
    ({DateTime first, DateTime last}) params,
  ) async {
    final first = params.first.toLocal();
    final last = params.last.toLocal();
    final days = [
      for (
        var day = DateTime(first.year, first.month, first.day);
        !day.isAfter(last);
        day = DateTime(day.year, day.month, day.day + 1)
      )
        day,
    ];
    if (days.isEmpty) {
      return Err(ValidationFailure('$last is before $first'));
    }
    if (days.length > maxStepDays) {
      return Err(
        ValidationFailure(
          '${days.length} days requested, at most $maxStepDays',
        ),
      );
    }
    final samples = await _repository.sleepSamples(
      _around(days.first).start,
      _around(days.last).end,
    );
    return samples.map(
      (samples) => [
        for (final day in days)
          ?buildNight(_overlapping(samples, _around(day)), day),
      ],
    );
  }

  /// A day around [day]'s [nightWindow] on each side: runs that began before
  /// it count whole, and runs going on past it are not cut short and filed a
  /// day early.
  static ({DateTime start, DateTime end}) _around(DateTime day) {
    final window = nightWindow(day);
    final (start, end) = (window.start, window.end);
    return (
      start: DateTime(start.year, start.month, start.day - 1, 18),
      end: DateTime(end.year, end.month, end.day + 1, 18),
    );
  }

  static List<SleepSample> _overlapping(
    List<SleepSample> samples,
    ({DateTime start, DateTime end}) range,
  ) => [
    for (final s in samples)
      if (s.start.isBefore(range.end) && s.end.isAfter(range.start)) s,
  ];
}

class GetSleepVitals
    implements UseCase<SleepVitals, ({DateTime start, DateTime end})> {
  const GetSleepVitals(this._repository);
  final HealthSteps _repository;

  @override
  Future<Result<SleepVitals>> call(({DateTime start, DateTime end}) params) =>
      _repository.vitals(params.start, params.end);
}
