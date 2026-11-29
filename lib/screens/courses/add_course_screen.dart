import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/course.dart';
import '../../services/calendar_service.dart';
import '../../services/courses_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/keyboard_safe_padding.dart';
import '../../widgets/app_button.dart';
import '../../widgets/color_picker_dialog.dart';
import '../../widgets/color_swatch_tile.dart';
import '../../widgets/dismiss_keyboard_on_tap.dart';
import '../../widgets/screen_header.dart';
import '../../widgets/status_bar_style.dart';
import '../calendar/calendar_styles.dart'
    show defaultEventColor, hexFromColor;
import 'widgets/course_icon.dart';

/// No real cap — just a sanity bound against a pathological account
/// returning an unbounded list. Only [kCoursePresetColors.length] presets
/// exist to check against; this only needs to comfortably exceed that.
const _kAllStandaloneColorsLimit = 500;

/// Create-a-course screen, full-screen with a navy header and an X close
/// button. Opened from `courses_list_screen.dart` (passes the real course
/// list, reloads on success) and from `home_screen.dart`'s zero-courses
/// onboarding card (passes an empty list, reloads and switches to the
/// Courses tab on success). Pops `true` if a course was created, `false`
/// or nothing otherwise.
class AddCourseScreen extends StatefulWidget {
  /// Builds the screen for the signed-in student [uid].
  const AddCourseScreen({
    super.key,
    required this.uid,
    required this.coursesService,
    required this.existingCourses,
    this.calendarService,
  });

  /// The signed-in student's ID.
  final String uid;

  /// Overridable for tests; the real Firebase-backed service is passed by
  /// both callers rather than created here.
  final CoursesService coursesService;

  /// The student's current courses, used to validate name uniqueness and
  /// lock already-used preset colors — fetched once by the caller; this
  /// screen needs no round trip of its own before it can render.
  final List<Course> existingCourses;

  /// Overridable for tests; defaults to the real Firebase-backed service.
  /// Used once, on open, to find which presets a standalone (course-less)
  /// calendar event already uses, and lock those too.
  final CalendarService? calendarService;

  @override
  State<AddCourseScreen> createState() => _AddCourseScreenState();
}

/// Owns the form's name/color state, the standalone-color lock, and the
/// section-gap measurement.
class _AddCourseScreenState extends State<AddCourseScreen> {
  /// Backs the course name field.
  final _nameController = TextEditingController();

  /// Real service unless [AddCourseScreen.calendarService] overrides it.
  late final CalendarService _calendarService =
      widget.calendarService ?? CalendarService();

  /// The currently chosen color, or null before anything is selected.
  String? _selectedColor;

  /// True once the student has picked a tile or a dialog color. After
  /// that, [_loadStandaloneTakenColors] never overrides the student's
  /// choice, even once it resolves, and even if that color is taken.
  bool _colorPickedByUser = false;

  /// Distinct colors (upper-case) of the student's own standalone
  /// (course-less) events, loaded once on open. A color any of these uses
  /// is locked the same way a course's own color is. Starts empty, the
  /// correct fallback before the load finishes or if it fails.
  Set<String> _standaloneTakenColors = {};

  /// Whether a save request is in flight.
  bool _saving = false;

  /// The message shown above the preview card after a failed save.
  String? _errorMessage;

  /// Key on the scrollable content's own `Column`, used once (see
  /// [_recordBaseContentHeight]) to measure its real rendered height for
  /// [_gapFor] to turn into a gap size.
  final _contentKey = GlobalKey();

  /// The smallest section gap: used before [_baseContentHeight] is known,
  /// and whenever free space is zero or negative.
  static const _compactGap = 22.0;

  /// The largest section gap [_gapFor] will ever return.
  static const _maxGap = 56.0;

  /// The content's true height *excluding* the two section gaps — derived
  /// once from a real layout pass (see [_recordBaseContentHeight]), then
  /// reused as a pure input to [_gapFor] for any available height
  /// afterwards (including a shrunk viewport once the keyboard opens),
  /// with no further measuring needed.
  double? _baseContentHeight;

  /// True while a [_recordBaseContentHeight] post-frame callback is
  /// pending. Stops a second call from scheduling a duplicate one.
  bool _measurementScheduled = false;

  @override
  void initState() {
    super.initState();
    _loadStandaloneTakenColors();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  /// True if [hex] is already claimed by another of the student's courses
  /// or standalone (course-less) calendar events, compared
  /// case-insensitively. The sole rule for whether a preset is locked and
  /// whether a dialog-picked color is accepted.
  bool _isTaken(String hex) =>
      isColorTaken(hex, widget.existingCourses) ||
      _standaloneTakenColors.contains(hex.toUpperCase());

  /// The default preselection: [kDefaultCourseColor] (green) if free,
  /// else amber, else the first free preset in [kCoursePresetColors]'
  /// own order — the same priority `defaultEventColor` uses for Add
  /// Course. Null if every preset is taken; the student must then use
  /// "+".
  String? get _defaultPreselection {
    final taken = {
      for (final course in widget.existingCourses) course.color.toUpperCase(),
      ..._standaloneTakenColors,
    };
    final pick = defaultEventColor(taken);
    final isFreePreset =
        kCoursePresetColors.any((p) => p.toUpperCase() == pick.toUpperCase()) &&
        !_isTaken(pick);
    return isFreePreset ? pick : null;
  }

  /// Loads which colors a standalone event already uses. Best-effort: a
  /// failed read falls back to locking by course colors only, the same
  /// state as before this resolves. Never blocks the screen or shows an
  /// error.
  Future<void> _loadStandaloneTakenColors() async {
    var standalone = const <String>[];
    try {
      standalone = await _calendarService.standaloneEventColorsMostRecentFirst(
        widget.uid,
        limit: _kAllStandaloneColorsLimit,
        fetchCap: null,
      );
    } catch (_) {
      // Falls back to the course-only lock above.
    }
    if (!mounted) return;
    setState(() {
      _standaloneTakenColors = standalone.map((h) => h.toUpperCase()).toSet();
      // Preselect only when the student has not picked one already.
      if (!_colorPickedByUser) _selectedColor = _defaultPreselection;
    });
  }

  /// How big to make each inter-section gap, given the real available
  /// height (from the outer `LayoutBuilder`, not the always-unbounded
  /// `SingleChildScrollView` slot). Spreads a quarter of the free space
  /// above the content's height into the gaps, clamped to
  /// [_compactGap]..[_maxGap]. The page sits inside a
  /// `SingleChildScrollView`; a too-large gap just makes it scroll.
  double _gapFor(double availableHeight) {
    final base = _baseContentHeight;
    if (base == null) return _compactGap;
    final freeSpace = availableHeight - base;
    return (_compactGap + freeSpace * 0.25).clamp(_compactGap, _maxGap);
  }

  /// Measures the content's real height once, right after the current
  /// frame, then stores it with the gaps backed out for [_gapFor] to
  /// reuse. A no-op once [_baseContentHeight] is set or while a
  /// measurement is already pending.
  void _recordBaseContentHeight() {
    if (_baseContentHeight != null || _measurementScheduled) return;
    _measurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      if (!mounted) return;
      final height = _contentKey.currentContext?.size?.height;
      if (height == null) return;
      setState(() => _baseContentHeight = height - 2 * _compactGap);
    });
  }

  /// The trimmed course name typed so far.
  String get _name => _nameController.text.trim();

  /// Whether [_name] matches an existing course's name exactly.
  bool get _isDuplicateName =>
      _name.isNotEmpty && isCourseNameTaken(_name, widget.existingCourses);

  /// Whether the form is valid enough to save.
  bool get _canSave =>
      _name.isNotEmpty && !_isDuplicateName && _selectedColor != null;

  /// Selects [color], marking it as the student's own explicit choice.
  void _pickColor(String color) {
    setState(() {
      _selectedColor = color;
      _colorPickedByUser = true;
      _errorMessage = null;
    });
  }

  /// Opens the custom color dialog and selects the result, unless it's
  /// already taken.
  Future<void> _pickCustomColor() async {
    final initial = parseHexColor(_selectedColor ?? kDefaultCourseColor);
    final picked = await showColorPicker(context: context, initial: initial);
    if (picked == null) return;
    final hex = hexFromColor(picked);
    // The same lock that keeps a preset untappable also blocks a
    // dialog-picked color that matches a taken one, silently ignored,
    // same as tapping a locked preset tile.
    if (_isTaken(hex)) return;
    _pickColor(hex);
  }

  /// Saves the course through [AddCourseScreen.coursesService], popping
  /// `true` on success.
  Future<void> _save() async {
    if (!_canSave || _saving) return;
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      await widget.coursesService.createCourse(
        widget.uid,
        courseName: _name,
        color: _selectedColor!,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on CoursesFailure catch (e) {
      setState(() {
        _saving = false;
        _errorMessage = e.message;
      });
    }
  }

  /// Builds the header, the scrollable name/color/preview form, and the
  /// pinned Save footer.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Scaffold(
      // The Save course footer is pinned outside the scroll area, at the
      // bottom of the Column. Without this, opening the keyboard shrinks
      // the Scaffold's body and drags the footer up instead of letting
      // the keyboard cover it. See keyboardSafePadding for the matching
      // fix on the scroll view's padding.
      resizeToAvoidBottomInset: false,
      body: DismissKeyboardOnTap(
        child: SafeArea(
        top: false,
        child: Column(
          children: [
            ScreenHeader(
              title: 'Add course',
              subtitle: 'Create a course to organize your studies',
              backgroundColor: AppColors.navy,
              onClose: () => Navigator.of(context).pop(false),
            ),
            Expanded(
              // LayoutBuilder sits outside the SingleChildScrollView:
              // `constraints.maxHeight` is the real, bounded viewport
              // height, unlike the scroll view's own unbounded child slot.
              // `_gapFor` turns that into a proportional gap once the
              // content's height is known (see `_recordBaseContentHeight`);
              // until then it uses the compact spacing.
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final sectionGap = _gapFor(constraints.maxHeight);
                  _recordBaseContentHeight();
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: keyboardSafePadding(
                      context,
                      const EdgeInsets.all(20),
                    ),
                    child: Column(
                      key: _contentKey,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Course name',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _NameField(
                          controller: _nameController,
                          hasError: _isDuplicateName,
                          onChanged: (_) => setState(() {}),
                        ),
                        if (_isDuplicateName) ...[
                          const SizedBox(height: 8),
                          const Text(
                            'You already have a course named this',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.errorText,
                            ),
                          ),
                        ],
                        SizedBox(
                          key: const ValueKey('section-gap-1'),
                          height: sectionGap,
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Course color',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              'Any color',
                              style: AppTypography.subtitle.copyWith(
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _ColorGrid(
                          selectedColor: _selectedColor,
                          isTaken: _isTaken,
                          onPick: _pickColor,
                          onPickCustom: _pickCustomColor,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Colors already in use are locked.',
                          style: AppTypography.subtitle.copyWith(fontSize: 12),
                        ),
                        SizedBox(
                          key: const ValueKey('section-gap-2'),
                          height: sectionGap,
                        ),
                        const Text(
                          'Preview',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _PreviewCard(name: _name, colorHex: _selectedColor),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            _errorMessage!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.errorText,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
              color: Colors.white,
              child: AppButton(
                label: 'Save course',
                onPressed: _canSave ? _save : null,
                loading: _saving,
                height: 58,
              ),
            ),
          ],
        ),
        ),
      ),
      ),
    );
  }
}

/// The course name text field, bordered red on a duplicate name.
class _NameField extends StatelessWidget {
  /// Builds the field.
  const _NameField({
    required this.controller,
    required this.hasError,
    required this.onChanged,
  });

  /// Backs the typed text.
  final TextEditingController controller;

  /// Whether to show the red error border.
  final bool hasError;

  /// Called on every keystroke.
  final ValueChanged<String> onChanged;

  /// Builds the bordered box and the centered text field inside it.
  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('course-name-field-box'),
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasError ? AppColors.error : AppColors.borderDefault,
          width: 2,
        ),
      ),
      // A bare `TextField` as this Container's direct child has nothing to
      // center *within*: with no `alignment` set, Container inserts no
      // `Align`, and the field paints at its own single-line height from
      // the box's top edge. `AppTextField` avoids this by wrapping the
      // field in a `Row`; mirroring that here centers it in the full
      // height instead.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: AppTypography.fieldInput,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'e.g. IS230',
                hintStyle: AppTypography.fieldInput.copyWith(
                  color: AppColors.placeholder,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// All five [kCoursePresetColors], shown in the pool's own order, plus
/// the "+" tile: a preset [isTaken] is locked (dimmed, an "x",
/// untappable) rather than hidden, and "+" itself shows as selected once
/// the current color is a custom pick.
///
/// Uses the shared [ColorSwatchTile]/[CustomColorSwatchTile]: their
/// rendering is pixel-identical to this screen's original private
/// swatches, confirmed by diffing the two.
class _ColorGrid extends StatelessWidget {
  /// Builds the grid, highlighting [selectedColor].
  const _ColorGrid({
    required this.selectedColor,
    required this.isTaken,
    required this.onPick,
    required this.onPickCustom,
  });

  /// The currently chosen color, or null.
  final String? selectedColor;

  /// Whether a given preset is already claimed, and locked.
  final bool Function(String hex) isTaken;

  /// Called with the tapped preset's hex.
  final ValueChanged<String> onPick;

  /// Called when the "+" tile is tapped.
  final VoidCallback onPickCustom;

  /// Whether [preset] is the current selection.
  bool _isPresetSelected(String preset) =>
      selectedColor != null &&
      selectedColor!.toUpperCase() == preset.toUpperCase();

  /// Whether the current selection is a dialog-picked color rather than
  /// one of the presets.
  bool _isCustomSelected() =>
      selectedColor != null &&
      !kCoursePresetColors.any(
        (p) => p.toUpperCase() == selectedColor!.toUpperCase(),
      );

  /// Builds the five preset tiles plus the "+" custom-color tile.
  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 5,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // Not currently visible here — this screen's whole body is already
      // wrapped in a SafeArea, which consumes the ambient MediaQuery
      // padding before it reaches this grid. Set explicitly anyway, in
      // case that SafeArea ever moves or narrows. See
      // add_event_screen.dart's identical grid for the full explanation.
      padding: EdgeInsets.zero,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1,
      children: [
        for (final preset in kCoursePresetColors)
          ColorSwatchTile(
            key: ValueKey(preset),
            color: parseHexColor(preset),
            hex: preset,
            locked: isTaken(preset),
            selected: _isPresetSelected(preset),
            onTap: () => onPick(preset),
          ),
        CustomColorSwatchTile(
          key: const ValueKey('custom-color'),
          selected: _isCustomSelected(),
          onTap: onPickCustom,
        ),
      ],
    );
  }
}

/// A live preview of the course row this will become once saved. Shows
/// placeholder text/color until a name is typed and a color is picked.
class _PreviewCard extends StatelessWidget {
  /// Builds the preview for the form's current [name] and [colorHex].
  const _PreviewCard({required this.name, required this.colorHex});

  /// The typed name so far, or '' before anything is typed.
  final String name;

  /// The selected color's hex, or null before anything is picked.
  final String? colorHex;

  /// Builds the icon (or a placeholder tint) and the name/material-count
  /// column.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CourseIcon(
            color: colorHex == null ? AppColors.cardTint : parseHexColor(colorHex!),
            courseName: name,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name.isEmpty ? 'Course name' : name,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: name.isEmpty
                        ? AppColors.textOnDisabled
                        : AppColors.navy,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '0 materials',
                  style: AppTypography.subtitle.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
