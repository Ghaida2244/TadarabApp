import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/flashcards/flashcard_navigation.dart';
import '../../features/flashcards/screens/flashcard_sessions_screen.dart';
import '../../logic/materials_search.dart';
import '../../models/course.dart';
import '../../models/study_material.dart';
import '../../services/courses_service.dart';
import '../../services/flashcard_session_service.dart';
import '../../services/quiz_session_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/status_bar_style.dart';
import '../quiz/quiz_navigation.dart';
import '../quiz/quiz_sessions_screen.dart';
import 'widgets/upload_material_sheet.dart';

/// A course's detail screen: Study Tools (locked until the first material
/// exists), the materials list with search and sort, and the header's
/// trash icon that starts the delete-course flow. Opened from
/// `courses_list_screen.dart`'s course rows and from `home_screen.dart`'s
/// course picker, when a picked course turns out to have no materials
/// yet.
///
/// Pops `true` if the course was deleted or its materials changed, so the
/// caller knows to reload its own course/material counts. The system back
/// gesture closes the screen the same way: see the `PopScope` in [build].
class CourseDetailScreen extends StatefulWidget {
  /// Builds the screen for [course].
  const CourseDetailScreen({
    super.key,
    required this.uid,
    required this.course,
    this.coursesService,
    this.flashcardService,
    this.pickFile,
  });

  /// The signed-in student's ID.
  final String uid;

  /// The course this screen shows.
  final Course course;

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final CoursesService? coursesService;

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final FlashcardSessionService? flashcardService;

  /// Overridable for tests — see [showUploadMaterialSheet]'s `pickFile`.
  final Future<PickedFile?> Function()? pickFile;

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

/// Holds [CourseDetailScreen]'s loaded materials, the search text and
/// sort order applied to them, and which delete (the whole course or one
/// material) is currently in flight.
class _CourseDetailScreenState extends State<CourseDetailScreen> {
  /// Real service unless [CourseDetailScreen.coursesService] overrides it.
  late final _service = widget.coursesService ?? CoursesService();

  /// This course's materials, for the materials list and Study Tools'
  /// lock state.
  late Future<List<StudyMaterial>> _materials = _service.fetchMaterials(
    widget.uid,
    widget.course.courseId,
  );

  /// True once the course was deleted or a material was added or
  /// deleted. Returned as the pop result so the caller knows to reload.
  bool _changed = false;

  /// True while the whole-course delete request is in flight.
  bool _deleting = false;

  /// IDs of materials currently being deleted — tracked per-row (not one
  /// screen-wide flag like [_deleting]) so deleting one material doesn't
  /// freeze the rest of the list.
  final Set<String> _deletingMaterialIds = {};

  /// Backs the search field. Search text and sort choice live as plain
  /// State fields, not persisted: this screen is always pushed, never
  /// kept alive in an `IndexedStack` the way Home's tabs are, and leaving
  /// it disposes this whole State, resetting both with no extra code.
  final TextEditingController _searchController = TextEditingController();

  /// The current search text, matched by `filterMaterialsByQuery`.
  String _searchQuery = '';

  /// The current sort choice, applied by `sortMaterials`.
  MaterialSortOrder _sortOrder = MaterialSortOrder.newestFirst;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Updates the search query.
  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value);
  }

  /// Clears the search field and query.
  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  /// Updates the sort choice.
  void _onSortChanged(MaterialSortOrder order) {
    setState(() => _sortOrder = order);
  }

  /// Re-fetches [_materials].
  void _reload() {
    setState(() {
      _materials = _service.fetchMaterials(widget.uid, widget.course.courseId);
    });
  }

  /// Opens the Upload Material sheet with [existingMaterials] (for its own
  /// duplicate-title check), and reloads if a material was actually added.
  Future<void> _openUpload(List<StudyMaterial> existingMaterials) async {
    final added = await showUploadMaterialSheet(
      context: context,
      uid: widget.uid,
      courseId: widget.course.courseId,
      courseName: widget.course.courseName,
      coursesService: _service,
      existingMaterials: existingMaterials,
      pickFile: widget.pickFile,
    );
    if (added) {
      _changed = true;
      _reload();
    }
  }

  /// Pushes `QuizSessionsScreen` for this course, named
  /// [quizSessionsRouteName] so a deeper Quiz screen can pop straight
  /// back to it.
  void _openQuiz() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizSessionsScreen(
          courseId: widget.course.courseId,
          courseName: widget.course.courseName,
          service: QuizSessionService(),
        ),
        settings: const RouteSettings(name: quizSessionsRouteName),
      ),
    );
  }

  /// Pushes [FlashcardSessionsScreen] for this course, named
  /// [flashcardSessionsRouteName] so a deeper Flashcards screen can pop
  /// straight back to it.
  void _openFlashcards() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FlashcardSessionsScreen(
          uid: widget.uid,
          courseId: widget.course.courseId,
          email: widget.course.email,
          service: widget.flashcardService,
        ),
        settings: const RouteSettings(name: flashcardSessionsRouteName),
      ),
    );
  }

  /// Confirms, then deletes the whole course through `CoursesService
  /// .deleteCourse`: its materials (Firestore and Storage), its calendar
  /// events (with their reminders), and its quiz and flashcard sessions
  /// (with their questions or flashcards), then the course document
  /// itself. Pops `true` on success; shows a retryable error on failure.
  Future<void> _confirmDelete() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete ${widget.course.courseName}?',
      message:
          'Deleting this course will also delete all its materials, '
          'quizzes, flashcard sessions, and calendar events with their '
          "reminders. This can't be undone.",
      confirmLabel: 'Delete course',
    );
    if (!confirmed || _deleting) return;

    setState(() => _deleting = true);
    try {
      await _service.deleteCourse(widget.uid, widget.course.courseId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on CoursesFailure catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          action: SnackBarAction(label: 'Retry', onPressed: _confirmDelete),
        ),
      );
    }
  }

  /// Confirms, then deletes one material through `CoursesService
  /// .deleteMaterial`: its Firestore document and its Storage file.
  /// Leaves the course, its other materials, and any sessions made from
  /// it untouched. Tracks the deleting state per material in
  /// [_deletingMaterialIds], not [_deleting].
  Future<void> _confirmDeleteMaterial(StudyMaterial material) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete ${material.title}?',
      message:
          'This material will be permanently deleted. '
          "This can't be undone.",
      confirmLabel: 'Delete material',
    );
    if (!confirmed || _deletingMaterialIds.contains(material.materialId)) {
      return;
    }

    setState(() => _deletingMaterialIds.add(material.materialId));
    try {
      await _service.deleteMaterial(
        widget.uid,
        widget.course.courseId,
        material,
      );
      if (!mounted) return;
      _changed = true;
      setState(() => _deletingMaterialIds.remove(material.materialId));
      _reload();
    } on CoursesFailure catch (e) {
      if (!mounted) return;
      setState(() => _deletingMaterialIds.remove(material.materialId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () => _confirmDeleteMaterial(material),
          ),
        ),
      );
    }
  }

  /// Builds the header and, for the materials future, the loading,
  /// error, has-materials, or empty-materials layout.
  @override
  Widget build(BuildContext context) {
    final courseColor = parseHexColor(widget.course.color);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(courseColor),
      child: PopScope(
        canPop: false,
        // Replays every pop attempt (the header's back button, or the
        // system back gesture) as a pop carrying [_changed], instead of
        // letting the system pop with no result.
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          Navigator.of(context).pop(_changed);
        },
        child: Scaffold(
          body: SafeArea(
            top: false,
            child: FutureBuilder<List<StudyMaterial>>(
              future: _materials,
              builder: (context, snapshot) {
                final loading =
                    snapshot.connectionState != ConnectionState.done;
                final hasError = snapshot.hasError;
                final materials = snapshot.data ?? const <StudyMaterial>[];
                final hasMaterials =
                    !loading && !hasError && materials.isNotEmpty;

                return Column(
                  children: [
                    _Header(
                      course: widget.course,
                      color: courseColor,
                      onBack: () => Navigator.of(context).pop(_changed),
                      onDelete: _deleting ? null : _confirmDelete,
                    ),
                    Expanded(
                      child: loading
                          ? const Center(child: CircularProgressIndicator())
                          : hasError
                          ? _ErrorState(onRetry: _reload)
                          : hasMaterials
                          ? _MaterialsScrollView(
                              materials: materials,
                              searchController: _searchController,
                              searchQuery: _searchQuery,
                              onSearchChanged: _onSearchChanged,
                              onClearSearch: _clearSearch,
                              sortOrder: _sortOrder,
                              onSortChanged: _onSortChanged,
                              onUpload: () => _openUpload(materials),
                              onDeleteMaterial: _confirmDeleteMaterial,
                              deletingMaterialIds: _deletingMaterialIds,
                              onQuizTap: _openQuiz,
                              onFlashcardsTap: _openFlashcards,
                            )
                          // No materials yet: Study Tools stays fixed at
                          // the top (locked); [_EmptyMaterials] centers
                          // below it, both ways. LayoutBuilder needs a
                          // bounded parent (this Column sits in the
                          // grandparent's own Expanded); centering itself
                          // uses ConstrainedBox(minHeight:) plus a
                          // centered Column — a short screen scrolls
                          // instead of overflowing.
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    18,
                                    20,
                                    0,
                                  ),
                                  child: _StudyTools(
                                    unlocked: false,
                                    onQuizTap: _openQuiz,
                                    onFlashcardsTap: _openFlashcards,
                                  ),
                                ),
                                Expanded(
                                  child: LayoutBuilder(
                                    builder: (context, constraints) {
                                      return SingleChildScrollView(
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            minHeight: constraints.maxHeight,
                                          ),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.all(
                                                  20,
                                                ),
                                                child: _EmptyMaterials(
                                                  onUpload: () =>
                                                      _openUpload(materials),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The colored header: back and delete buttons, then the course name.
class _Header extends StatelessWidget {
  /// Builds the header for [course], tinted [color].
  const _Header({
    required this.course,
    required this.color,
    required this.onBack,
    required this.onDelete,
  });

  /// The course this header names.
  final Course course;

  /// The header's background — the course's own color.
  final Color color;

  /// Called when the back button is tapped.
  final VoidCallback onBack;

  /// Called when the delete button is tapped, or null to disable it
  /// while a delete is already in flight.
  final VoidCallback? onDelete;

  /// Builds the back/delete row and the course name below it.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _CircleButton(icon: Icons.arrow_back, onTap: onBack),
                _CircleButton(icon: Icons.delete_outline, onTap: onDelete),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              course.courseName,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.02 * 28,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A translucent-white circle icon button, dimmed when [onTap] is null.
class _CircleButton extends StatelessWidget {
  /// Builds the button for [icon].
  const _CircleButton({required this.icon, required this.onTap});

  /// The icon to show.
  final IconData icon;

  /// Called when tapped, or null to show it disabled.
  final VoidCallback? onTap;

  /// Builds the circle and its icon.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 20,
          color: onTap == null
              ? Colors.white.withValues(alpha: 0.5)
              : Colors.white,
        ),
      ),
    );
  }
}

/// Shown when the materials fetch fails: a message and a retry button.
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
              "Couldn't load this course's materials.",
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

/// The "Study tools" heading and its Quiz/Flashcards tiles. Dimmed and
/// untappable while [unlocked] is false — the course has no materials yet.
class _StudyTools extends StatelessWidget {
  /// Builds the row, unlocked when the course has at least one material.
  const _StudyTools({
    required this.unlocked,
    required this.onQuizTap,
    required this.onFlashcardsTap,
  });

  /// Whether the tiles are tappable.
  final bool unlocked;

  /// Called when the Quiz tile is tapped. The tile ignores taps while
  /// locked.
  final VoidCallback onQuizTap;

  /// Called when the Flashcards tile is tapped. The tile ignores taps
  /// while locked.
  final VoidCallback onFlashcardsTap;

  /// Builds the heading, the two tiles, and (while locked) the hint text.
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Study tools',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 10),
        Opacity(
          opacity: unlocked ? 1 : 0.45,
          child: Row(
            children: [
              Expanded(
                child: _StudyToolTile(
                  icon: Icons.menu_book,
                  label: 'Quiz',
                  background: AppColors.cardTint,
                  iconColor: AppColors.navy,
                  labelColor: AppColors.navy,
                  shadowColor: AppColors.navy.withValues(alpha: 0.1),
                  onTap: unlocked ? onQuizTap : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StudyToolTile(
                  icon: Icons.style,
                  label: 'Flashcards',
                  background: AppColors.errorBannerBackground,
                  iconColor: AppColors.red,
                  labelColor: AppColors.errorBannerHeading,
                  shadowColor: AppColors.red.withValues(alpha: 0.18),
                  onTap: unlocked ? onFlashcardsTap : null,
                ),
              ),
            ],
          ),
        ),
        if (!unlocked) ...[
          const SizedBox(height: 8),
          Text(
            'Upload a material to unlock quizzes and flashcards.',
            style: AppTypography.subtitle.copyWith(fontSize: 12),
          ),
        ],
      ],
    );
  }
}

/// One Study Tools tile (Quiz or Flashcards). Drops its shadow while
/// [onTap] is null: the whole row is already dimmed by [_StudyTools]'s
/// `Opacity` when locked, so a disabled tile stays flat rather than
/// showing a faded shadow.
class _StudyToolTile extends StatelessWidget {
  /// Builds the tile.
  const _StudyToolTile({
    required this.icon,
    required this.label,
    required this.background,
    required this.iconColor,
    required this.labelColor,
    required this.shadowColor,
    required this.onTap,
  });

  /// The tile's icon.
  final IconData icon;

  /// The tile's label ("Quiz" or "Flashcards").
  final String label;

  /// The icon badge's background.
  final Color background;

  /// The icon's color.
  final Color iconColor;

  /// The label text's color.
  final Color labelColor;

  /// The tile's shadow color, shown only while [onTap] is set.
  final Color shadowColor;

  /// Called when tapped, or null to show the tile disabled.
  final VoidCallback? onTap;

  /// Builds the icon badge and label, tappable when [onTap] is set.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 18),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(22),
          boxShadow: onTap == null
              ? null
              : [BoxShadow(color: shadowColor, offset: const Offset(0, 3))],
        ),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 24, color: iconColor),
            ),
            const SizedBox(height: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: labelColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The "has materials" state's whole scrollable body: Study Tools and the
/// "Course materials"/Upload row scroll away normally, while the search +
/// sort row stays pinned under the course header. A single outer
/// `GestureDetector` dismisses the keyboard on any tap not already
/// claimed by something more specific (the search field, the sort
/// button, a row's delete button, ...) — `translucent` so it still lets
/// those claim the tap rather than racing them.
class _MaterialsScrollView extends StatelessWidget {
  /// Builds the body for [materials] (unfiltered; filtering and sorting
  /// happen in [build]).
  const _MaterialsScrollView({
    required this.materials,
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.sortOrder,
    required this.onSortChanged,
    required this.onUpload,
    required this.onDeleteMaterial,
    required this.deletingMaterialIds,
    required this.onQuizTap,
    required this.onFlashcardsTap,
  });

  /// This course's materials, before search/sort are applied.
  final List<StudyMaterial> materials;

  /// Backs the search field.
  final TextEditingController searchController;

  /// The current search text.
  final String searchQuery;

  /// Called on every search keystroke.
  final ValueChanged<String> onSearchChanged;

  /// Called when the search field's clear button is tapped.
  final VoidCallback onClearSearch;

  /// The current sort choice.
  final MaterialSortOrder sortOrder;

  /// Called when a sort option is chosen.
  final ValueChanged<MaterialSortOrder> onSortChanged;

  /// Called when "+ Upload" is tapped.
  final VoidCallback onUpload;

  /// Called with the row whose delete button was tapped.
  final ValueChanged<StudyMaterial> onDeleteMaterial;

  /// IDs of materials currently being deleted, for their rows' spinners.
  final Set<String> deletingMaterialIds;

  /// Called when the Quiz tile is tapped.
  final VoidCallback onQuizTap;

  /// Called when the Flashcards tile is tapped.
  final VoidCallback onFlashcardsTap;

  /// Filters and sorts [materials], then builds the pinned search/sort
  /// header and the scrolling Study Tools, upload row, and material rows.
  @override
  Widget build(BuildContext context) {
    final visible = sortMaterials(
      filterMaterialsByQuery(materials, searchQuery),
      sortOrder,
    );
    // Scales with the system text size (not a fixed 46dp), so the pinned
    // row can't clip or overflow under a large accessibility font; 46 is
    // this row's own height at the default (1.0) scale.
    final scaledFontSize = MediaQuery.textScalerOf(context)
        .scale(_kSearchFieldFontSize);
    final fieldHeight = math.max(46.0, scaledFontSize * 1.6 + 20.0);
    final headerExtent = 12 + fieldHeight + 10;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StudyTools(
                    unlocked: true,
                    onQuizTap: onQuizTap,
                    onFlashcardsTap: onFlashcardsTap,
                  ),
                  const SizedBox(height: 18),
                  _MaterialsSectionHeader(onUpload: onUpload),
                ],
              ),
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _SearchSortHeaderDelegate(
              extent: headerExtent,
              child: _SearchSortRow(
                controller: searchController,
                query: searchQuery,
                onChanged: onSearchChanged,
                onClear: onClearSearch,
                sortOrder: sortOrder,
                onSortChanged: onSortChanged,
                fieldHeight: fieldHeight,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            sliver: visible.isEmpty
                ? SliverToBoxAdapter(
                    child: _NoResultsCard(
                      query: searchQuery,
                      onClear: onClearSearch,
                    ),
                  )
                : SliverList.separated(
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final material = visible[i];
                      return _MaterialRow(
                        material: material,
                        query: searchQuery,
                        onDelete: () => onDeleteMaterial(material),
                        isDeleting: deletingMaterialIds.contains(
                          material.materialId,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// The search field's font size, used both to style it and to compute
/// [_MaterialsScrollView]'s pinned-header height.
const _kSearchFieldFontSize = 15.0;

/// Fixed-height sliver that pins the search + sort row under the header.
/// [extent] is computed by the caller (see [_MaterialsScrollView]) from
/// the current text scale; never a compile-time constant here.
class _SearchSortHeaderDelegate extends SliverPersistentHeaderDelegate {
  /// Builds the delegate, pinning [child] at [extent] tall.
  _SearchSortHeaderDelegate({required this.extent, required this.child});

  /// The pinned header's fixed height.
  final double extent;

  /// The pinned header's content.
  final Widget child;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  /// Builds [child] on a white background.
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
      child: child,
    );
  }

  /// Rebuilds when [extent] or [child] changes.
  @override
  bool shouldRebuild(covariant _SearchSortHeaderDelegate oldDelegate) {
    return extent != oldDelegate.extent || child != oldDelegate.child;
  }
}

/// The "Course materials" heading and "+ Upload" pill.
class _MaterialsSectionHeader extends StatelessWidget {
  /// Builds the header.
  const _MaterialsSectionHeader({required this.onUpload});

  /// Called when "+ Upload" is tapped.
  final VoidCallback onUpload;

  /// Builds the heading and the upload pill, spaced apart.
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          'Course materials',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
        ),
        GestureDetector(
          onTap: onUpload,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [
                BoxShadow(color: AppColors.navyShadow, offset: Offset(0, 3)),
              ],
            ),
            child: const Text(
              '+ Upload',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The filled-pill search field plus round sort button. Owns its own
/// [FocusNode] purely for the field's focused-vs-not visual state
/// (border/background) — the query text itself is fully controlled by
/// the caller via [controller]/[onChanged], so nothing here is lost if
/// this widget rebuilds.
class _SearchSortRow extends StatefulWidget {
  /// Builds the row at [fieldHeight] tall.
  const _SearchSortRow({
    required this.controller,
    required this.query,
    required this.onChanged,
    required this.onClear,
    required this.sortOrder,
    required this.onSortChanged,
    required this.fieldHeight,
  });

  /// Backs the search field.
  final TextEditingController controller;

  /// The current search text, used only to show or hide the clear button.
  final String query;

  /// Called on every search keystroke.
  final ValueChanged<String> onChanged;

  /// Called when the clear button is tapped.
  final VoidCallback onClear;

  /// The current sort choice.
  final MaterialSortOrder sortOrder;

  /// Called when a sort option is chosen.
  final ValueChanged<MaterialSortOrder> onSortChanged;

  /// Height of the search field and the sort button, computed by the
  /// caller from the current text scale.
  final double fieldHeight;

  @override
  State<_SearchSortRow> createState() => _SearchSortRowState();
}

/// Tracks whether the search field has focus, for its border/background.
class _SearchSortRowState extends State<_SearchSortRow> {
  final FocusNode _focusNode = FocusNode();

  /// Whether the search field currently has focus.
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  /// Updates [_focused] to match the field's real focus state.
  void _handleFocusChange() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  /// Builds the search field and the sort button beside it.
  @override
  Widget build(BuildContext context) {
    final hasQuery = widget.query.isNotEmpty;
    final iconInk = _focused || hasQuery
        ? AppColors.navy
        : AppColors.placeholder;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Container(
            height: widget.fieldHeight,
            padding: const EdgeInsets.only(left: 14, right: 8),
            decoration: BoxDecoration(
              color: _focused ? Colors.white : AppColors.chipBackground,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _focused ? AppColors.navy : Colors.transparent,
                width: 2,
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.search, size: 18, color: iconInk),
                const SizedBox(width: 9),
                Expanded(
                  child: Semantics(
                    label: 'Search materials',
                    textField: true,
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focusNode,
                      onChanged: widget.onChanged,
                      style: const TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: _kSearchFieldFontSize,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Search materials',
                        hintStyle: TextStyle(
                          fontFamily: 'Nunito',
                          fontWeight: FontWeight.w700,
                          color: AppColors.placeholder,
                        ),
                        isDense: true,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ),
                if (hasQuery) ...[
                  const SizedBox(width: 6),
                  Semantics(
                    button: true,
                    label: 'Clear search',
                    child: GestureDetector(
                      onTap: widget.onClear,
                      child: Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AppColors.borderLight,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 12,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        _SortButton(
          sortOrder: widget.sortOrder,
          onSortChanged: widget.onSortChanged,
          size: widget.fieldHeight,
        ),
      ],
    );
  }
}

/// Menu label for each [MaterialSortOrder].
const _kSortOptionLabels = {
  MaterialSortOrder.newestFirst: 'Newest first',
  MaterialSortOrder.oldestFirst: 'Oldest first',
  MaterialSortOrder.aToZ: 'A to Z',
};

/// The round sort button: a `PopupMenuButton` that turns solid navy once
/// a non-default sort is chosen.
class _SortButton extends StatelessWidget {
  /// Builds the button at [size] square.
  const _SortButton({
    required this.sortOrder,
    required this.onSortChanged,
    required this.size,
  });

  /// The current sort choice, and the menu's initial selection.
  final MaterialSortOrder sortOrder;

  /// Called when a sort option is chosen.
  final ValueChanged<MaterialSortOrder> onSortChanged;

  /// The button's width and height, matching the search field's height.
  final double size;

  /// Builds the button, then its popup menu's "SORT BY" label and one
  /// row per [MaterialSortOrder].
  @override
  Widget build(BuildContext context) {
    // The default (newestFirst) looks like the field's own idle fill;
    // any other choice turns the button solid navy.
    final applied = sortOrder != MaterialSortOrder.newestFirst;

    return Semantics(
      label: 'Sort materials',
      button: true,
      child: PopupMenuButton<MaterialSortOrder>(
        tooltip: '',
        initialValue: sortOrder,
        onSelected: onSortChanged,
        offset: Offset(0, size + 8),
        color: Colors.white,
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.cardTint, width: 2),
        ),
        itemBuilder: (context) => [
          const PopupMenuItem<MaterialSortOrder>(
            enabled: false,
            height: 30,
            child: Text(
              'SORT BY',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.06 * 11,
                color: AppColors.placeholder,
              ),
            ),
          ),
          for (final order in MaterialSortOrder.values)
            PopupMenuItem<MaterialSortOrder>(
              value: order,
              padding: EdgeInsets.zero,
              child: _SortMenuRow(
                label: _kSortOptionLabels[order]!,
                selected: order == sortOrder,
              ),
            ),
        ],
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: applied ? AppColors.navy : AppColors.chipBackground,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(
            Icons.sort,
            size: 19,
            color: applied ? Colors.white : AppColors.navy,
          ),
        ),
      ),
    );
  }
}

/// One row in the sort popup menu: tinted and checked when [selected].
class _SortMenuRow extends StatelessWidget {
  /// Builds the row for [label].
  const _SortMenuRow({required this.label, required this.selected});

  /// The sort option's display text.
  final String label;

  /// Whether this is the current sort choice.
  final bool selected;

  /// Builds the label and, when selected, the checkmark.
  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        height: 44,
        decoration: BoxDecoration(
          color: selected ? AppColors.cardTint : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w900 : FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ),
            if (selected)
              const Icon(Icons.check, size: 17, color: AppColors.navy),
          ],
        ),
      ),
    );
  }
}

/// Shown when a search query matches no material. Same calm-empty-state
/// look as [_EmptyMaterials] (reuses `AppColors.textOnDisabled` for the
/// border, not a new color).
class _NoResultsCard extends StatelessWidget {
  /// Builds the card for [query].
  const _NoResultsCard({required this.query, required this.onClear});

  /// The search text shown in the "no results" message.
  final String query;

  /// Called when "Clear search" is tapped.
  final VoidCallback onClear;

  /// Builds the icon, message, and clear-search link.
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.textOnDisabled, width: 2),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.cardTint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.search, size: 26, color: AppColors.navy),
          ),
          const SizedBox(height: 12),
          const Text(
            'No materials match',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 230),
            child: Text(
              'Nothing in this course has "${query.trim()}" in its name. '
              'Check the spelling or try a shorter word.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: onClear,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 6, horizontal: 10),
              child: Text(
                'Clear search',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: AppColors.red,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One material's row: its type badge, title (with [query] highlighted),
/// and a delete button that becomes a spinner while [isDeleting].
class _MaterialRow extends StatelessWidget {
  /// Builds the row for [material].
  const _MaterialRow({
    required this.material,
    required this.query,
    required this.onDelete,
    required this.isDeleting,
  });

  /// The material this row shows.
  final StudyMaterial material;

  /// The current search text, used to highlight a matching title.
  final String query;

  /// Called when the delete button is tapped.
  final VoidCallback onDelete;

  /// Whether this specific material is being deleted.
  final bool isDeleting;

  /// The title's base style, reused across the highlighted and
  /// unhighlighted spans so both render identically apart from color.
  static const _titleStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w900,
    height: 1.25,
  );

  /// Builds the type badge, the (possibly highlighted) title, and the
  /// delete button or spinner.
  @override
  Widget build(BuildContext context) {
    final highlight = highlightMatch(material.title, query);
    final titleSpan = highlight == null
        ? TextSpan(text: material.title, style: _titleStyle)
        : TextSpan(
            children: [
              TextSpan(text: highlight.before, style: _titleStyle),
              TextSpan(
                text: highlight.match,
                style: _titleStyle.copyWith(color: AppColors.red),
              ),
              TextSpan(text: highlight.after, style: _titleStyle),
            ],
          );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x140B0F5B), offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.cardTint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              material.type.toUpperCase(),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: AppColors.navy,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text.rich(titleSpan)),
          const SizedBox(width: 8),
          if (isDeleting)
            const Padding(
              padding: EdgeInsets.all(7),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation(AppColors.navy),
                ),
              ),
            )
          else
            GestureDetector(
              onTap: onDelete,
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.errorBannerBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.delete_outline,
                  size: 17,
                  color: AppColors.red,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The "Course materials" heading and the zero-materials card: icon,
/// message, upload button, and the accepted types/size line.
class _EmptyMaterials extends StatelessWidget {
  /// Builds the empty state.
  const _EmptyMaterials({required this.onUpload});

  /// Called when "Upload material" is tapped.
  final VoidCallback onUpload;

  /// Builds the heading, then the bordered card.
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Course materials',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.textOnDisabled, width: 2),
          ),
          child: Column(
            children: [
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.cardTint,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.note_add_outlined,
                  size: 28,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Add your first material',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 14),
              AppButton(
                label: 'Upload material',
                onPressed: onUpload,
                variant: AppButtonVariant.accent,
                height: 54,
              ),
              const SizedBox(height: 8),
              Text(
                'PPTX · DOCX · TXT · up to '
                '${kMaxMaterialFileSizeBytes ~/ (1024 * 1024)} MB',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.placeholder,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
