import 'package:flutter/material.dart';

import '../models/calendar_event.dart';
import '../models/enums.dart';
import '../services/streak_service.dart' show dateOnly;

// Pure date/time helpers behind the Calendar screens: month-grid math,
// event time parsing/formatting, and reminder lead-time arithmetic. Kept
// free of widgets and Firestore so this logic is directly unit-testable.

/// Weekday column headers, Sunday-first.
const List<String> kWeekdayHeaders = [
  'Sun',
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
];

/// Full month names, January to December.
const List<String> kMonthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Returns how many days are in [month] of [year]. Day 0 of the next
/// month is the last day of this one, which gets leap years right
/// without a special case.
int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Returns the first of the month containing [date], with time-of-day
/// stripped.
DateTime firstOfMonth(DateTime date) => DateTime(date.year, date.month, 1);

/// Steps [month] forward ([delta] positive) or back, rolling the year
/// over. Always returns the first of the resulting month, so repeatedly
/// stepping from a 31st never skips a short month.
DateTime addMonths(DateTime month, int delta) =>
    DateTime(month.year, month.month + delta, 1);

/// Returns the month grid's cells, Sunday-first: leading nulls for the
/// blank cells before the 1st, then one entry per day of the month.
List<DateTime?> monthGridCells(DateTime month) {
  final first = firstOfMonth(month);
  // DateTime.weekday is Monday=1..Sunday=7; `% 7` maps Sunday to column 0.
  final leadingBlanks = first.weekday % 7;
  final total = daysInMonth(first.year, first.month);
  return [
    for (var i = 0; i < leadingBlanks; i++) null,
    for (var day = 1; day <= total; day++) DateTime(first.year, first.month, day),
  ];
}

/// Returns whether [a] and [b] fall on the same local calendar day.
bool isSameDay(DateTime a, DateTime b) => dateOnly(a) == dateOnly(b);

/// Returns whether [a] and [b] fall in the same calendar month of the
/// same year.
bool isSameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

/// Parses the `"HH:mm"` form stored on [CalendarEvent.eventTime].
/// Returns null for anything malformed rather than throwing, so a bad
/// stored value degrades the display instead of crashing the Calendar.
TimeOfDay? parseEventTime(String value) {
  final parts = value.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return TimeOfDay(hour: hour, minute: minute);
}

/// Formats a [TimeOfDay] as `"HH:mm"` for storage.
String formatEventTimeForStorage(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

/// Formats a [TimeOfDay] for display as `"12:00 PM"`. Not locale-aware,
/// since the app is English-only.
String formatEventTimeForDisplay(TimeOfDay time) {
  final meridiem = time.hour < 12 ? 'AM' : 'PM';
  final hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return '$hour12:${time.minute.toString().padLeft(2, '0')} $meridiem';
}

/// Formats a stored `"HH:mm"` string straight to display form, falling
/// back to the raw stored value if it can't be parsed.
String formatStoredTimeForDisplay(String stored) {
  final parsed = parseEventTime(stored);
  return parsed == null ? stored : formatEventTimeForDisplay(parsed);
}

/// Formats a date as `"May 5, 2026"`.
String formatLongDate(DateTime date) =>
    '${kMonthNames[date.month - 1]} ${date.day}, ${date.year}';

/// Formats a month as `"May 2026"`.
String formatMonthTitle(DateTime month) =>
    '${kMonthNames[month.month - 1]} ${month.year}';

/// Returns an event's date and time-of-day combined into one local
/// [DateTime]. Falls back to midnight when the event's time is unparseable.
DateTime eventDateTime(CalendarEvent event) {
  final time = parseEventTime(event.eventTime);
  final date = dateOnly(event.eventDate);
  if (time == null) return date;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Returns [amount] of [unit] as a [Duration]. Weeks and days are fixed
/// 7×24h / 24h spans, not a wall-clock guarantee across a DST shift.
Duration reminderLeadTime(int amount, ReminderUnit unit) {
  switch (unit) {
    case ReminderUnit.minutes:
      return Duration(minutes: amount);
    case ReminderUnit.hours:
      return Duration(hours: amount);
    case ReminderUnit.days:
      return Duration(days: amount);
    case ReminderUnit.weeks:
      return Duration(days: 7 * amount);
  }
}

/// Returns when [event]'s reminder should fire, or null when it has no
/// usable reminder: disabled, or missing its amount/unit. Both are
/// nullable on the model, so an enabled-but-incomplete reminder is
/// representable and must not be scheduled.
DateTime? reminderFireTime(CalendarEvent event) {
  if (!event.reminderEnabled) return null;
  final amount = event.reminderBefore;
  final unit = event.reminderUnit;
  if (amount == null || unit == null) return null;
  return eventDateTime(event).subtract(reminderLeadTime(amount, unit));
}

/// Returns whether [event] has a usable reminder whose fire time is
/// already at or before [now], so it can never be delivered. An event
/// with no reminder, or an incomplete one, is not "passed".
bool reminderAlreadyPassed(CalendarEvent event, DateTime now) {
  final fireTime = reminderFireTime(event);
  if (fireTime == null) return false;
  return !fireTime.isAfter(now);
}

/// Returns a singular/plural unit label for the reminder row, e.g.
/// "1 Day", "2 Days".
String formatReminderUnitLabel(int amount, ReminderUnit unit) {
  final singular = switch (unit) {
    ReminderUnit.minutes => 'Minute',
    ReminderUnit.hours => 'Hour',
    ReminderUnit.days => 'Day',
    ReminderUnit.weeks => 'Week',
  };
  return amount == 1 ? singular : '${singular}s';
}

/// Returns "1 event" or "N events".
String formatEventCount(int count) =>
    count == 1 ? '1 event' : '$count events';

/// Returns "reminder N unit before", lowercase since it reads as part of
/// a sentence on the day sheet's event row.
String formatReminderSummary(int amount, ReminderUnit unit) =>
    'reminder $amount '
    '${formatReminderUnitLabel(amount, unit).toLowerCase()} before';

/// Returns [event]'s reminder summary, or null when it has no usable
/// reminder, so a caller can omit the clause entirely.
String? eventReminderSummary(CalendarEvent event) {
  if (!event.reminderEnabled) return null;
  final amount = event.reminderBefore;
  final unit = event.reminderUnit;
  if (amount == null || unit == null) return null;
  return formatReminderSummary(amount, unit);
}

/// Returns whether a reminder [amount] [unit] ahead of [date] at [time]
/// would fire at or before [now]. Used by Add Event to validate live,
/// before an event exists; [reminderAlreadyPassed] answers the same
/// question for an event already built. With no date or time picked
/// yet, there is nothing to check, so the answer is false.
bool reminderLeadPassed({
  required DateTime? date,
  required TimeOfDay? time,
  required int amount,
  required ReminderUnit unit,
  required DateTime now,
}) {
  if (date == null || time == null) return false;
  final at = DateTime(
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  ).subtract(reminderLeadTime(amount, unit));
  return !at.isAfter(now);
}

/// Returns the rejected-reminder message, e.g. "3 hours before this
/// event has already passed.", shown in the red reminder note box.
String formatReminderPassedMessage(int amount, ReminderUnit unit) =>
    '$amount ${formatReminderUnitLabel(amount, unit).toLowerCase()} '
    'before this event has already passed.';

/// Returns the confirmed-reminder message, e.g. "You will be notified
/// 3 hours before this event.", shown once the reminder is valid.
String formatReminderConfirmMessage(int amount, ReminderUnit unit) =>
    'You will be notified $amount '
    '${formatReminderUnitLabel(amount, unit).toLowerCase()} before this event.';
