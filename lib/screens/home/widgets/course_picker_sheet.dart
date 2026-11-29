import 'package:flutter/material.dart';

import '../../../models/course.dart';
import '../../../services/home_data_service.dart';
import '../../../theme/app_theme.dart';

/// Shows the "Choose a course" bottom sheet, opened from `home_screen.dart`
/// when "New Quiz" or "New Flashcards" is tapped. Reads the student's
/// courses straight from Firestore via [HomeDataService.fetchCourses]. An
/// empty course list is treated as a normal state, not an error, and shown
/// with its own explanatory message.
Future<void> showCoursePickerSheet({
  required BuildContext context,
  required HomeDataService dataService,
  required String uid,
  required SessionKind kind,
  required ValueChanged<Course> onCourseSelected,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (context) => _CoursePickerSheet(
      dataService: dataService,
      uid: uid,
      kind: kind,
      onCourseSelected: onCourseSelected,
    ),
  );
}

/// The sheet's body: a heading, a loading state, an empty-courses message,
/// or the list of course rows.
class _CoursePickerSheet extends StatefulWidget {
  /// Builds the sheet for [kind] (quiz or flashcards), fetching [uid]'s
  /// courses through [dataService].
  const _CoursePickerSheet({
    required this.dataService,
    required this.uid,
    required this.kind,
    required this.onCourseSelected,
  });

  /// Source of the student's course list.
  final HomeDataService dataService;

  /// The signed-in student's ID.
  final String uid;

  /// Whether this picker is for starting a quiz or a flashcard set, which
  /// only changes the heading subtitle.
  final SessionKind kind;

  /// Called with the tapped course, after the sheet has already closed
  /// itself.
  final ValueChanged<Course> onCourseSelected;

  @override
  State<_CoursePickerSheet> createState() => _CoursePickerSheetState();
}

/// Holds [_CoursePickerSheet]'s fetched course list, loaded once when the
/// sheet opens.
class _CoursePickerSheetState extends State<_CoursePickerSheet> {
  /// Fetched once, when the sheet first opens.
  late final Future<List<Course>> _courses = widget.dataService.fetchCourses(
    widget.uid,
  );

  /// Builds the heading and, once [_courses] resolves, either the
  /// empty-state message or the list of course rows.
  @override
  Widget build(BuildContext context) {
    final kindLabel = widget.kind == SessionKind.quiz ? 'Quiz' : 'Flashcards';

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.borderLight,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Choose a course',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '$kindLabel · pick the subject to study',
              style: AppTypography.subtitle.copyWith(fontSize: 13),
            ),
            const SizedBox(height: 14),
            FutureBuilder<List<Course>>(
              future: _courses,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final courses = snapshot.data ?? const <Course>[];
                if (courses.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'No courses yet. Once courses are added, they\'ll show up here.',
                      textAlign: TextAlign.center,
                      style: AppTypography.subtitle,
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final course in courses) ...[
                      _CourseRow(
                        course: course,
                        onTap: () => widget.onCourseSelected(course),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Text(
                      'Next step: pick chapters, difficulty and question count.',
                      textAlign: TextAlign.center,
                      style: AppTypography.subtitle.copyWith(fontSize: 12),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// One course's row: its color initial, name, and a chevron.
class _CourseRow extends StatelessWidget {
  /// Builds the row for [course].
  const _CourseRow({required this.course, required this.onTap});

  /// The course this row represents.
  final Course course;

  /// Called when the row is tapped.
  final VoidCallback onTap;

  /// Builds the initial badge, the course name, and the chevron.
  @override
  Widget build(BuildContext context) {
    // The badge letter: the course name's first character, or "?" if the
    // name is blank.
    final initials = course.courseName.trim().isEmpty
        ? '?'
        : course.courseName.trim().substring(0, 1).toUpperCase();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceFaint,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.cardTint, width: 2),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: parseHexColor(course.color),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                initials,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                course.courseName,
                style: AppTypography.fieldLabel.copyWith(fontSize: 16),
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.textOnDisabled,
            ),
          ],
        ),
      ),
    );
  }
}
