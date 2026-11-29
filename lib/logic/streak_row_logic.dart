/// Jan–Dec month abbreviations for the header's month/range label.
/// Hardcoded because the `intl` package is not a project dependency.
const monthAbbreviations = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Shifts [date] by [days] using calendar-date arithmetic, so a DST
/// transition inside the shifted range can never throw the result off
/// by an hour or onto the wrong calendar day. Preserves the time of day.
DateTime addDaysCalendar(DateTime date, int days) {
  return DateTime(
    date.year,
    date.month,
    date.day + days,
    date.hour,
    date.minute,
    date.second,
    date.millisecond,
    date.microsecond,
  );
}

/// Returns the Sunday [weeksBack] weeks before [currentWeekStart] (0 is
/// the current week itself).
DateTime weekStartForWeeksBack({
  required DateTime currentWeekStart,
  required int weeksBack,
}) {
  assert(weeksBack >= 0, 'weeksBack cannot be negative');
  return addDaysCalendar(currentWeekStart, -7 * weeksBack);
}

/// Returns a date as "Mon D", e.g. "Oct 11".
String _monthDay(DateTime date) =>
    '${monthAbbreviations[date.month - 1]} ${date.day}';

/// Returns the streak panel header's right-side label: for the current
/// week, just the month (or "Mon – Mon" if it spans two months); for an
/// earlier week, the full day range, e.g. "Oct 11 – Oct 17".
String streakHeaderLabel({required DateTime weekStart, required bool isCurrent}) {
  final weekEnd = addDaysCalendar(weekStart, 6);
  if (isCurrent) {
    final startMonth = monthAbbreviations[weekStart.month - 1];
    if (weekStart.month == weekEnd.month) return startMonth;
    return '$startMonth – ${monthAbbreviations[weekEnd.month - 1]}';
  }
  return '${_monthDay(weekStart)} – ${_monthDay(weekEnd)}';
}

/// How a day cell is filled and bordered. A missed past day and a
/// locked future day both render as [otherEmpty]; only
/// [dayCellLabelOpacity] tells them apart.
enum DayCellFillState {
  /// A day (past or today) with real activity: solid fill, no border.
  active,

  /// Today, with no activity yet: a bright dashed outline.
  todayEmpty,

  /// Any other day with no activity: a dim dashed outline.
  otherEmpty,
}

/// Returns which fill/border state a day cell should use.
DayCellFillState dayCellFillState({
  required bool hasActivity,
  required bool isToday,
}) {
  if (hasActivity) return DayCellFillState.active;
  if (isToday) return DayCellFillState.todayEmpty;
  return DayCellFillState.otherEmpty;
}

/// Returns the day label's opacity, independent of whether the day has
/// activity: today is always full opacity; a future/locked day is
/// dimmer than a past day.
double dayCellLabelOpacity({required bool isToday, required bool isFuture}) {
  if (isToday) return 1.0;
  return isFuture ? 0.4 : 0.6;
}
