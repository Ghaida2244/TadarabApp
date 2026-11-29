import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/course.dart';
import '../../services/courses_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/status_bar_style.dart';
import 'add_course_screen.dart';
import 'course_detail_screen.dart';
import 'widgets/course_icon.dart';

/// The Courses tab's entry screen: empty state or the course list, with the
/// `+` header button to add a course. No delete control here — deleting a
/// course only happens from inside Course Detail (`CoursesService
/// .deleteCourse` is called only from `course_detail_screen.dart`).
class CoursesListScreen extends StatefulWidget {
  /// Builds the screen for the signed-in student [uid].
  const CoursesListScreen({
    super.key,
    required this.uid,
    this.coursesService,
    this.active = true,
  });

  /// The signed-in student's ID.
  final String uid;

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final CoursesService? coursesService;

  /// Whether this is the currently-selected bottom-nav tab. When embedded
  /// in Home's persistent IndexedStack, this screen's State survives tab
  /// switches, so a course created elsewhere (e.g. Home's onboarding
  /// "Create my first course" button) wouldn't otherwise show up here
  /// until something else happened to trigger a reload. Defaults to true
  /// for standalone use (e.g. pushed directly, or in tests).
  final bool active;

  @override
  State<CoursesListScreen> createState() => _CoursesListScreenState();
}

/// Holds [CoursesListScreen]'s loaded courses and their material counts,
/// and drives adding a course, opening one, and reloading the list.
class _CoursesListScreenState extends State<CoursesListScreen> {
  /// Real service unless [CoursesListScreen.coursesService] overrides it.
  late final _service = widget.coursesService ?? CoursesService();

  /// The student's courses with their material counts, for the list.
  late Future<List<CourseListItem>> _courses = _service
      .fetchCoursesWithMaterialCounts(widget.uid);

  /// Reloads when this tab becomes active again, so a course created
  /// elsewhere (e.g. Home's onboarding button) shows up here without
  /// needing some other trigger.
  @override
  void didUpdateWidget(covariant CoursesListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _reload();
  }

  /// Re-fetches [_courses].
  void _reload() {
    setState(() {
      _courses = _service.fetchCoursesWithMaterialCounts(widget.uid);
    });
  }

  /// Pushes [AddCourseScreen] with the already-loaded course list, and
  /// reloads on a successful create.
  Future<void> _openAddCourse() async {
    final items = await _courses;
    if (!mounted) return;
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddCourseScreen(
          uid: widget.uid,
          coursesService: _service,
          existingCourses: [for (final item in items) item.course],
        ),
      ),
    );
    if (created == true) _reload();
  }

  /// Pushes [CourseDetailScreen] for [course], and reloads if anything
  /// changed there (a material added/deleted, or the course deleted).
  Future<void> _openCourseDetail(Course course) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CourseDetailScreen(
          uid: widget.uid,
          course: course,
          coursesService: _service,
        ),
      ),
    );
    if (changed == true) _reload();
  }

  /// Builds the empty, list, loading, or error state inside a
  /// [FutureBuilder] on [_courses].
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Scaffold(
        body: SafeArea(
          top: false,
          bottom: false,
          child: FutureBuilder<List<CourseListItem>>(
            future: _courses,
            builder: (context, snapshot) {
              final items = snapshot.data;
              final loading =
                  snapshot.connectionState != ConnectionState.done;
              final hasError = snapshot.hasError;

              return Column(
                children: [
                  _Header(
                    courseCount: loading || hasError ? null : items!.length,
                    onAdd: _openAddCourse,
                  ),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : hasError
                        ? _ErrorState(onRetry: _reload)
                        : items!.isEmpty
                        ? _EmptyState(onAdd: _openAddCourse)
                        : _CourseList(items: items, onTap: _openCourseDetail),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The navy header: title, course count, and (once there's at least one
/// course) the `+` add button.
class _Header extends StatelessWidget {
  /// Builds the header, showing [courseCount] once known.
  const _Header({required this.courseCount, required this.onAdd});

  /// The number of courses, or null while loading or on error.
  final int? courseCount;

  /// Called when the `+` button is tapped.
  final VoidCallback onAdd;

  /// Builds the title/count column and, when applicable, the add button.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
      decoration: const BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Courses',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.02 * 26,
                    color: Colors.white,
                  ),
                ),
                if (courseCount != null)
                  Text(
                    '$courseCount course${courseCount == 1 ? '' : 's'}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
              ],
            ),
            // Hidden at zero courses — the big "Add your first course"
            // button in the empty state is the only add action there.
            // Also hidden while courseCount is still unknown
            // (loading/error), since it's not yet known whether there's a
            // course to count.
            if (courseCount != null && courseCount! > 0)
              GestureDetector(
                onTap: onAdd,
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.red,
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.redShadow,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.add, size: 24, color: Colors.white),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The zero-courses layout: icon, heading, body text, and the
/// "Add your first course" button.
class _EmptyState extends StatelessWidget {
  /// Builds the empty state.
  const _EmptyState({required this.onAdd});

  /// Called when the button is tapped.
  final VoidCallback onAdd;

  /// Builds the icon, heading, body text, and button, centered.
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.cardTint,
              borderRadius: BorderRadius.circular(36),
            ),
            child: const Icon(
              Icons.menu_book_outlined,
              size: 52,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No courses yet',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          const Text(
            'A course holds your material, quizzes and flashcards '
            'sessions for one subject.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.55,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          AppButton(
            label: 'Add your first course',
            onPressed: onAdd,
            variant: AppButtonVariant.accent,
            borderRadius: 18,
          ),
        ],
      ),
    );
  }
}

/// Shown when the course fetch fails: a message and a retry button.
class _ErrorState extends StatelessWidget {
  /// Builds the error state.
  const _ErrorState({required this.onRetry});

  /// Called when "Retry" is tapped.
  final VoidCallback onRetry;

  /// Builds the centered message and retry button.
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Couldn't load your courses.",
              style: AppTypography.subtitle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Retry',
              onPressed: onRetry,
              variant: AppButtonVariant.outlinedBrand,
              height: AppDimens.secondaryButtonHeight,
            ),
          ],
        ),
      ),
    );
  }
}

/// The scrollable list of course rows.
class _CourseList extends StatelessWidget {
  /// Builds the list for [items].
  const _CourseList({required this.items, required this.onTap});

  /// The courses to list, each with its material count.
  final List<CourseListItem> items;

  /// Called with the tapped row's course.
  final ValueChanged<Course> onTap;

  /// Builds one [_CourseRow] per item, with gaps between them.
  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = items[index];
        return _CourseRow(item: item, onTap: () => onTap(item.course));
      },
    );
  }
}

/// One course's row: its icon, name, material count, and a chevron.
class _CourseRow extends StatelessWidget {
  /// Builds the row for [item].
  const _CourseRow({required this.item, required this.onTap});

  /// The course and its material count.
  final CourseListItem item;

  /// Called when the row is tapped.
  final VoidCallback onTap;

  /// Builds the icon, name/count column, and chevron.
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [
            BoxShadow(
              color: Color(0x140B0F5B),
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            CourseIcon(
              color: parseHexColor(item.course.color),
              courseName: item.course.courseName,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.course.courseName,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.materialCount} material${item.materialCount == 1 ? '' : 's'}',
                    style: AppTypography.subtitle.copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.textOnDisabled,
            ),
          ],
        ),
      ),
    );
  }
}
