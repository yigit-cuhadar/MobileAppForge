import 'dart:math' as math;

import 'sleep_constants.dart';

/// Minutes short of [goalMinutes] over the [SleepConstants.sleepDebtDays]
/// days ending [today], never below zero. [nights] maps a night's day to
/// its minutes asleep; only the date of a day counts, and days without a
/// night count nothing.
int sleepDebt(Map<DateTime, int> nights, int goalMinutes, DateTime today) {
  final last = DateTime.utc(today.year, today.month, today.day);
  var debt = 0;
  nights.forEach((day, asleep) {
    final ago = last
        .difference(DateTime.utc(day.year, day.month, day.day))
        .inDays;
    if (ago >= 0 && ago < SleepConstants.sleepDebtDays) {
      debt += goalMinutes - asleep;
    }
  });
  return math.max(0, debt);
}
