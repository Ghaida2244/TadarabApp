import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/calendar_event.dart';
import '../../models/course.dart';
import '../../services/calendar_service.dart';
import '../../services/courses_service.dart';
import '../../services/home_data_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/event_time.dart';
import '../../widgets/app_error_banner.dart';
import '../../widgets/status_bar_style.dart';
import 'add_event_screen.dart';
import 'calendar_styles.dart';
import 'widgets/calendar_header.dart';
import 'widgets/day_events_sheet.dart';
import 'widgets/delete_event_dialog.dart';
import 'widgets/month_grid.dart';
import 'widgets/year_grid.dart';

/// The Calendar tab: a month grid of the student's events with a color
/// dot per event, a year overview, month navigation, and a day-details
/// sheet for deleting.
///
/// Grid-only — the Upcoming Events list lives on Home instead.
class CalendarScreen extends StatefulWidget {
  /// Builds the tab for the signed-in student [uid].
  const CalendarScreen({
    super.key,
    required this.uid,
    required this.active,
    this.calendarService,
    this.coursesService,
    this.homeDataService,
    this.now,
    this.onEventsChanged,
  });

  /// The signed-in student's ID.
  final String uid;

  /// Whether this is the currently-selected bottom-nav tab. Home keeps
  /// this screen alive in a persistent `IndexedStack`, so its State
  /// survives tab switches. Reloading `_courses` on becoming active
  /// again catches a course created, renamed, or deleted on the Courses
  /// tab — otherwise it would stay stale here: missing from (or
  /// lingering in) Add Event's course dropdown and color exclusion, and
  /// the day sheet's course names. Mirrors the same pattern
  /// `CoursesListScreen` uses for the same problem.
  final bool active;

  /// Overridable for tests; defaults to the real Firestore-backed services.
  final CalendarService? calendarService;

  /// Source for the student's courses, used for the course name on an event
  /// row and for the Add Event dropdown. [CoursesService] rather than
  /// [HomeDataService] because it wraps its failures in a `CoursesFailure`
  /// with a readable message instead of throwing raw.
  final CoursesService? coursesService;

  /// Retained because `home_screen.dart` passes it in. No longer used:
  /// courses now come from [coursesService], which is the Courses
  /// feature's own source of truth.
  final HomeDataService? homeDataService;

  /// Overridable for tests, so the today marker and the initially shown
  /// month are deterministic.
  final DateTime? now;

  /// Called after an event is added or deleted. `home_screen.dart` wires
  /// this to bump its own refresh token, prompting the Home tab to
  /// re-read its Upcoming section instead of showing a stale list.
  final VoidCallback? onEventsChanged;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

/// Holds [CalendarScreen]'s currently viewed month or year and its loaded
/// courses, and drives month/year navigation, adding an event, and
/// deleting one from the day sheet.
class _CalendarScreenState extends State<CalendarScreen> {
  /// Real service unless [CalendarScreen.calendarService] overrides it.
  late final CalendarService _calendarService =
      widget.calendarService ?? CalendarService();

  /// Real service unless [CalendarScreen.coursesService] overrides it.
  late final CoursesService _coursesService =
      widget.coursesService ?? CoursesService();

  /// The first day of the month currently shown, in month view. Also
  /// used to derive the year shown in year view.
  late DateTime _month = firstOfMonth(_now);

  /// Whether the year view is showing, instead of the month grid.
  bool _yearView = false;

  /// Bumped to force the StreamBuilder to resubscribe after a retry.
  int _retryToken = 0;

  /// The student's courses, for the course name under an event and for the
  /// Add Event dropdown. Empty when the fetch failed — see [_loadCourses].
  List<Course> _courses = const [];

  /// [CalendarScreen.now] when given, otherwise the real current time.
  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  @override
  void didUpdateWidget(covariant CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Becoming the active tab again is the only trigger — a course may
    // have been created, renamed, or deleted on the Courses tab while this
    // one sat inactive. Staying active (or going inactive) never refetches.
    if (widget.active && !oldWidget.active) _loadCourses();
  }

  /// Course names are enrichment, not the screen's subject: a failure
  /// here leaves [_courses] empty, and rows simply omit the course line
  /// rather than blocking events that loaded perfectly well. The events
  /// themselves keep the full error-and-retry treatment below.
  Future<void> _loadCourses() async {
    try {
      final courses = await _coursesService.fetchCourses(widget.uid);
      if (!mounted) return;
      setState(() => _courses = courses);
    } on CoursesFailure {
      // Intentionally silent — see above.
    }
  }

  /// Courses keyed by ID. An event pointing at a course that has since been
  /// deleted simply won't be found here.
  Map<String, Course> get _coursesById => {
    for (final course in _courses) course.courseId: course,
  };

  /// Moves [_month] by [delta] months, or by [delta] years while the
  /// year view is showing.
  void _step(int delta) {
    setState(() {
      _month = _yearView
          ? DateTime(_month.year + delta, _month.month, 1)
          : addMonths(_month, delta);
    });
  }

  /// Switches between the month grid and the year view.
  void _toggleView() => setState(() => _yearView = !_yearView);

  /// Returns to the current month, in month view.
  void _backToToday() {
    setState(() {
      _month = firstOfMonth(_now);
      _yearView = false;
    });
  }

  /// Switches to month view, showing [month] of the year currently open
  /// in the year view.
  void _openMonthFromYear(int month) {
    setState(() {
      _month = DateTime(_month.year, month, 1);
      _yearView = false;
    });
  }

  /// Pushes [AddEventScreen] for the student's courses, then calls
  /// [CalendarScreen.onEventsChanged] if an event was actually saved.
  Future<void> _openAddEvent() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddEventScreen(
          uid: widget.uid,
          calendarService: _calendarService,
          courses: _courses,
          now: _now,
        ),
      ),
    );
    if (saved == true) widget.onEventsChanged?.call();
  }

  /// Opens [DayEventsSheet] for [day], capped at 62% of the screen
  /// height. A no-op when [events] is empty — only a day that already
  /// has events is tappable on the grid, but this guards the call site
  /// directly too.
  Future<void> _openDay(DateTime day, List<CalendarEvent> events) async {
    if (events.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.navy.withValues(alpha: 0.5),
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.62,
      ),
      builder: (sheetContext) => DayEventsSheet(
        day: day,
        events: events,
        coursesById: _coursesById,
        onDeleteRequested: (event) => _confirmDelete(sheetContext, event),
        now: _now,
      ),
    );
  }

  /// Confirms through [showDeleteEventDialog], then deletes [event]
  /// through `CalendarService.deleteEvent` (which also cancels its
  /// reminder). Closes the sheet on success and calls
  /// [CalendarScreen.onEventsChanged]; shows a snackbar on failure and
  /// leaves the sheet open.
  Future<void> _confirmDelete(
    BuildContext sheetContext,
    CalendarEvent event,
  ) async {
    final confirmed = await showDeleteEventDialog(sheetContext, event: event);
    if (!confirmed) return;

    try {
      await _calendarService.deleteEvent(widget.uid, event.eventId);
      // Close the sheet: the student sees the updated grid underneath,
      // rather than a list still showing the event they just deleted.
      if (sheetContext.mounted) Navigator.of(sheetContext).pop();
      widget.onEventsChanged?.call();
    } on CalendarFailure catch (failure) {
      if (!sheetContext.mounted) return;
      ScaffoldMessenger.of(sheetContext).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.error,
          content: Text(
            failure.message,
            style: CalendarText.save.copyWith(fontSize: 14),
          ),
        ),
      );
    }
  }

  /// Builds the header, then a [StreamBuilder] showing the loading,
  /// error, year, or month layout for the currently viewed period.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Container(
        color: Colors.white,
        child: Column(
          children: [
            CalendarHeader(
              month: _month,
              isYearView: _yearView,
              showBackToToday: !isSameMonth(_month, _now),
              onPrevious: () => _step(-1),
              onNext: () => _step(1),
              onToggleView: _toggleView,
              onBackToToday: _backToToday,
              onAddEvent: _openAddEvent,
            ),
            Expanded(
              child: StreamBuilder<List<CalendarEvent>>(
                key: ValueKey(
                  _yearView
                      ? 'year-${_month.year}-$_retryToken'
                      : 'month-$_month-$_retryToken',
                ),
                stream: _yearView
                    ? _calendarService.watchEventsForYear(
                        widget.uid,
                        _month.year,
                      )
                    : _calendarService.watchEventsForMonth(widget.uid, _month),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _CalendarError(
                      message: snapshot.error is CalendarFailure
                          ? (snapshot.error as CalendarFailure).message
                          : "Couldn't load your calendar. Please try again.",
                      onRetry: () => setState(() => _retryToken++),
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final events = snapshot.data ?? const <CalendarEvent>[];
                  final grouped = groupEventsByDay(events);

                  return Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                    child: _yearView
                        ? YearGrid(
                            year: _month.year,
                            eventsByDay: grouped,
                            today: _now,
                            onMonthSelected: _openMonthFromYear,
                          )
                        : Column(
                            children: [
                              Expanded(
                                child: MonthGrid(
                                  month: _month,
                                  eventsByDay: grouped,
                                  today: _now,
                                  onDayTap: (day) =>
                                      _openDay(day, grouped[day] ?? const []),
                                ),
                              ),
                              // Kept so a blank month doesn't read as a
                              // failed load.
                              if (events.isEmpty) ...[
                                const SizedBox(height: 14),
                                Text(
                                  'No events yet. Tap "Add Event" to schedule '
                                  'your first one.',
                                  textAlign: TextAlign.center,
                                  style: CalendarText.monthEmpty,
                                ),
                              ],
                            ],
                          ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when the events stream errors out: a message and a retry link.
class _CalendarError extends StatelessWidget {
  /// Builds the error state.
  const _CalendarError({required this.message, required this.onRetry});

  /// The message to show in the error banner's body.
  final String message;

  /// Called when "Retry" is tapped.
  final VoidCallback onRetry;

  /// Builds the error banner and the retry link below it.
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppErrorBanner(
              heading: "Couldn't load your calendar",
              body: message,
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: onRetry,
              behavior: HitTestBehavior.opaque,
              child: Text('Retry', style: AppTypography.link),
            ),
          ],
        ),
      ),
    );
  }
}
