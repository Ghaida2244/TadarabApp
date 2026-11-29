import 'package:flutter/material.dart';

import '../../../models/calendar_event.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/event_time.dart';
import '../calendar_styles.dart';

/// How many event dots a day cell shows before collapsing the rest into a
/// "+N" label.
const int kMaxDayDots = 2;

/// Space between the dots, and between the last dot and the "+N" label.
const double kDayDotGap = 4;

/// The white month card: Sunday-first weekday headers, one cell per day,
/// an outlined today marker, and up to [kMaxDayDots] color dots per day
/// plus a "+N" overflow label.
///
/// The grid stretches to fill whatever height it is given rather than
/// scrolling, so a 6-row month compresses instead of pushing the nav
/// off-screen.
///
/// Dots render for every day with events, including today and days
/// already in the past: a past event is still a real thing the student
/// scheduled, and hiding its dot would make the month look wrong.
class MonthGrid extends StatelessWidget {
  /// Builds the grid for [month].
  const MonthGrid({
    super.key,
    required this.month,
    required this.eventsByDay,
    required this.today,
    required this.onDayTap,
  });

  /// Any date inside the month being shown; only year/month are used.
  final DateTime month;

  /// Events keyed by local calendar day, as built by `groupEventsByDay`.
  final Map<DateTime, List<CalendarEvent>> eventsByDay;

  /// "Today" for the outlined marker, injected so tests are deterministic.
  final DateTime today;

  /// Fires with the tapped day. Only days that actually hold events are
  /// tappable; an empty cell has no tap handler at all.
  final ValueChanged<DateTime> onDayTap;

  @override
  Widget build(BuildContext context) {
    final cells = monthGridCells(month);
    // Pad the final row so the last week's cells keep the same width as
    // every other row rather than stretching to fill it.
    final padded = [
      ...cells,
      ...List<DateTime?>.filled((7 - cells.length % 7) % 7, null),
    ];
    final rows = <List<DateTime?>>[
      for (var i = 0; i < padded.length; i += 7) padded.sublist(i, i + 7),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 20, 14, 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          // A spread-only shadow draws as a flat ring around the card,
          // separate from the hard drop shadow beneath it.
          const BoxShadow(
            color: AppColors.cardTint,
            spreadRadius: 2,
          ),
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (final label in kWeekdayHeaders)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Center(
                      child: Text(label, style: CalendarText.weekday),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final row in rows)
            Expanded(
              child: Row(
                children: [
                  for (final day in row)
                    Expanded(
                      child: day == null
                          ? const SizedBox.shrink()
                          : _DayCell(
                              day: day,
                              isToday: isSameDay(day, today),
                              events: eventsByDay[day] ?? const [],
                              onTap: () => onDayTap(day),
                            ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// One day button: the number, then its dot row.
///
/// Today is drawn as an outline — a pale red fill with a 2px red border
/// and red text — not a solid red tile.
class _DayCell extends StatelessWidget {
  /// Builds the cell for [day].
  const _DayCell({
    required this.day,
    required this.isToday,
    required this.events,
    required this.onTap,
  });

  /// The date this cell shows.
  final DateTime day;

  /// Whether this is the real-world current date.
  final bool isToday;

  /// This day's events, for the dot row and overflow count.
  final List<CalendarEvent> events;

  /// Called when the cell is tapped. Only wired up when [events] is
  /// non-empty (see [MonthGrid.onDayTap]).
  final VoidCallback onTap;

  /// Builds the day number and its dot row, scaling both down to fit a
  /// compressed cell.
  @override
  Widget build(BuildContext context) {
    final hasEvents = events.isNotEmpty;
    final overflow = events.length - kMaxDayDots;

    return Padding(
      padding: const EdgeInsets.all(3),
      child: GestureDetector(
        onTap: hasEvents ? onTap : null,
        behavior: HitTestBehavior.opaque,
        child: Container(
          decoration: BoxDecoration(
            color: isToday ? AppColors.errorBannerBackground : null,
            borderRadius: BorderRadius.circular(14),
            border: isToday
                ? Border.all(color: AppColors.red, width: 2)
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              // The grid compresses to fit the screen; a short month row
              // can leave less height than the 18px number plus its dot
              // row wants. Shrinking the number is the right give: it
              // stays at its normal size whenever there is room, and
              // never overflows when there isn't.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    day.day.toString(),
                    textAlign: TextAlign.center,
                    style: CalendarText.dayNumber(
                      isToday ? AppColors.red : AppColors.navy,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              // Sized by its tallest child, not pinned to the dots' 6px: a
              // fixed 6px box once clipped the 9px "+N" label with no
              // visible error, because cross-axis overflow throws none.
              // Scaled down, like the number above, for the narrow case:
              // two dots plus a two-digit "+N" need about 38px, more than
              // a 320dp phone's ~31px cell gives. Scaling keeps
              // everything on one line instead of clipping a digit, and
              // does nothing when there is room.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    for (final (index, event)
                        in events.take(kMaxDayDots).indexed) ...[
                      if (index > 0) const SizedBox(width: kDayDotGap),
                      Container(
                        key: ValueKey('day-dot-${event.eventId}'),
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: parseHexColor(event.color),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                    if (overflow > 0) ...[
                      if (events.isNotEmpty)
                        const SizedBox(width: kDayDotGap),
                      Text(
                        '+$overflow',
                        style: CalendarText.dayOverflow,
                        maxLines: 1,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
