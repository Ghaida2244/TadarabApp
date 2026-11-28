import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/enums.dart';
import '../../../models/study_material.dart';
import '../../../services/flashcard_generation_service.dart';
import '../../../services/flashcard_session_service.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/error_messages.dart';
import '../../../utils/keyboard_safe_padding.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_error_banner.dart';
import '../../../widgets/dismiss_keyboard_on_tap.dart';
import '../../../widgets/generation_loading_overlay.dart';
import '../widgets/header_circle_button.dart';
import '../widgets/limit_dialog.dart';
import 'flashcard_flip_deck_screen.dart';

/// The Flashcards setup screen's wording for the loading overlay shown
/// during a fresh generation.
const kFlashcardLoadingConfig = GenerationLoadingConfig(
  sentence: 'Preparing your flashcards...',
  tip: 'Say the answer out loud before you flip the card.',
  longWaitMessage:
      "Thanks for your patience. We're still putting it together.",
);

/// The loading overlay's wording for a Retake, used from
/// `flashcard_sessions_screen.dart`'s retake flow rather than from this
/// screen. Shares the same tip and long-wait message as
/// [kFlashcardLoadingConfig]; only the opening line differs.
const kFlashcardRetakeLoadingConfig = GenerationLoadingConfig(
  sentence: 'Creating new flashcards for you...',
  tip: 'Say the answer out loud before you flip the card.',
  longWaitMessage:
      "Thanks for your patience. We're still putting it together.",
);

/// The lowest card count the student can set.
const _kMinCount = 5;

/// The highest card count the student can set.
const _kMaxCount = 150;

/// The count shown when the screen first opens.
const _kDefaultCount = 10;

/// The custom prompt field's character cap.
const _kCustomPromptMaxLength = 300;

/// The suggestion chips offered above the custom prompt field.
const _kPromptChips = [
  'Include an example with each flashcard',
  'Focus on definitions',
  'Add real-world scenarios',
];

// Color constants local to this screen. Four repeat values that
// `AppColors` already defines: `_kEyebrowInk` (`placeholder`),
// `_kEyebrowFaint` (`textOnDisabled`), `_kMutedInk` (`disabledMuted`)
// and `_kAmber` (`pointsBadgeDot`).
const _kEyebrowInk = Color(0xFF9AA0C4);
const _kEyebrowFaint = Color(0xFFC9CEE8);
const _kFieldTint = Color(0xFFF4F6FF);
const _kMutedInk = Color(0xFF5B618F);
const _kAmber = Color(0xFFF5A524);

/// The Generate button's fill color while disabled but not loading, so it
/// stays visibly red rather than looking like the generic loading state.
/// Same value as `AppColors.disabledRedFill`.
const _kDisabledRedFill = Color(0xFFF3A8AC);

/// Lets the student pick materials, difficulty levels, a target card
/// count, and an optional custom prompt, then generate a flashcard deck.
/// Opened only from `flashcard_sessions_screen.dart`.
class FlashcardSetupScreen extends StatefulWidget {
  /// Builds the screen for the course to generate flashcards in.
  const FlashcardSetupScreen({
    super.key,
    required this.uid,
    required this.courseId,
    required this.email,
    this.service,
  });

  /// The signed-in student's ID.
  final String uid;

  /// The course to generate flashcards for.
  final String courseId;

  /// The signed-in student's email, stored on the new session.
  final String email;

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final FlashcardSessionService? service;

  @override
  State<FlashcardSetupScreen> createState() => _FlashcardSetupScreenState();
}

/// Holds [FlashcardSetupScreen]'s form state and drives generation.
class _FlashcardSetupScreenState extends State<FlashcardSetupScreen> {
  /// The service actually used, resolved once.
  late final FlashcardSessionService _service =
      widget.service ??
      FlashcardSessionService(uid: widget.uid, courseId: widget.courseId);

  /// The course's materials, fetched once when the screen opens.
  late final Future<List<StudyMaterial>> _materialsFuture = _service
      .fetchMaterials();

  /// Which materials are checked.
  final Set<String> _selectedMaterialIds = {};

  /// The difficulty levels chosen for generation. Easy starts selected so
  /// Generate is not blocked on difficulty before the student chooses.
  /// At least one level always stays selected (see the `onChanged`
  /// callback in `build`).
  final Set<DifficultyLevel> _selectedDifficulties = {DifficultyLevel.easy};

  /// The target card count.
  int _count = _kDefaultCount;

  /// The custom-prompt field's text.
  final _promptController = TextEditingController();

  /// Whether the materials list is expanded.
  bool _materialsOpen = true;

  /// Whether a generation request is in flight.
  bool _generating = false;

  /// The error banner's text, or null to show no banner.
  String? _errorMessage;

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  /// Whether Generate is enabled. Does not check [_count]: a typed value
  /// still being clamped in `_generate` must not briefly disable Generate
  /// before that clamp runs.
  bool get _canGenerate =>
      _selectedMaterialIds.isNotEmpty &&
      _selectedDifficulties.isNotEmpty &&
      !_generating;

  /// Clamps the count, shows the loading overlay, calls generation, and
  /// routes the result: starts the session directly if the count matches,
  /// shows the fewer/more-cards dialog if it doesn't, or shows the
  /// matching error banner on failure.
  Future<void> _generate(List<StudyMaterial> materials) async {
    // Clamp the count first. Generate can be tapped before a typed value
    // is committed, so the raw state may still be outside the allowed range.
    final clampedCount = _count.clamp(_kMinCount, _kMaxCount);

    setState(() {
      _count = clampedCount;
      _generating = true;
      _errorMessage = null;
    });
    // Close the keyboard. This lets the count field show the clamped value.
    FocusScope.of(context).unfocus();

    try {
      final result = await _service.generateFlashcards(
        materialIds: _selectedMaterialIds.toList(),
        difficulties: _selectedDifficulties.toList(),
        count: _count,
        customPrompt: _promptController.text.trim().isEmpty
            ? null
            : _promptController.text.trim(),
      );

      if (!mounted) return;
      setState(() => _generating = false);

      // Show the generation service's own note, if it sent one, alongside
      // whichever path below runs next.
      if (result.note != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.note!)),
        );
      }

      if (result.items.length == _count) {
        // Got exactly what was asked for: start studying right away.
        await _startSession(materials, result.items, result.coveredTopics);
      } else if (result.items.length < _count) {
        // Got fewer cards than asked for: let the student start with
        // what generated, or go back and change the setup.
        await showFewerCardsDialog(
          context,
          actualCount: result.items.length,
          requestedCount: _count,
          onStartWithActual: () =>
              _startSession(materials, result.items, result.coveredTopics),
          // Nothing to do: the student stays on this screen to change the setup.
          onChangeSetup: () {},
        );
      } else {
        // Got more cards than asked for: same choice, the other direction.
        await showMoreCardsDialog(
          context,
          actualCount: result.items.length,
          requestedCount: _count,
          onStartWithActual: () =>
              _startSession(materials, result.items, result.coveredTopics),
          // Nothing to do: the student stays on this screen to change the setup.
          onChangeSetup: () {},
        );
      }
    } on WorkerUnreachableException {
      // The generation service could not be reached at all.
      if (!mounted) return;
      setState(() {
        _generating = false;
        _errorMessage = kNetworkFailureMessage;
      });
    } catch (_) {
      // Any other failure (bad response, not signed in, etc).
      if (!mounted) return;
      setState(() {
        _generating = false;
        _errorMessage = kGenericFailureMessage;
      });
    }
  }

  /// Creates the session for [items], fetches its cards, and replaces
  /// this screen with the Flip Deck to start studying. Shows the error
  /// banner instead if the session can't be created.
  Future<void> _startSession(
    List<StudyMaterial> materials,
    List<FlashcardGenerationItem> items,
    List<String> coveredTopics,
  ) async {
    final selected = materials
        .where((m) => _selectedMaterialIds.contains(m.materialId))
        .toList();
    try {
      final sessionId = await _service.createSession(
        email: widget.email,
        materialIds: selected.map((m) => m.materialId).toList(),
        materialTitles: selected.map((m) => m.title).toList(),
        difficultyLevels: _selectedDifficulties.toList(),
        customPrompt: _promptController.text.trim().isEmpty
            ? null
            : _promptController.text.trim(),
        items: items,
        coveredTopics: coveredTopics,
      );
      final flashcards = await _service.fetchFlashcards(sessionId);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => FlashcardFlipDeckScreen(
            uid: widget.uid,
            courseId: widget.courseId,
            sessionId: sessionId,
            initialFlashcards: flashcards,
            initialIndex: 0,
            initialKnownCount: 0,
            initialNeedsReviewCount: 0,
            service: _service,
          ),
        ),
      );
    } on FlashcardFailure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    }
  }

  /// Returns the materials picker's closed-state summary text: a prompt
  /// to select materials, the one selected material's title, or a count.
  String _materialsSummary(List<StudyMaterial> materials) {
    if (_selectedMaterialIds.isEmpty) return 'Select materials';
    if (_selectedMaterialIds.length == 1) {
      final material = materials.firstWhere(
        (m) => m.materialId == _selectedMaterialIds.first,
        orElse: () => materials.first,
      );
      return material.title;
    }
    return '${_selectedMaterialIds.length} materials selected';
  }

  /// Builds the header, the scrollable form (materials, difficulty,
  /// count, custom prompt), the pinned Generate footer, and the loading
  /// overlay while generating.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      // Keeps the Generate footer pinned at the bottom of the Column
      // instead of letting the keyboard drag it up above the content
      // when the count field or prompt field is focused; keyboardSafePadding
      // below makes the scroll view's own padding account for the keyboard
      // instead.
      resizeToAvoidBottomInset: false,
      body: FutureBuilder<List<StudyMaterial>>(
        future: _materialsFuture,
        builder: (context, snapshot) {
          final materials = snapshot.data ?? const <StudyMaterial>[];
          return DismissKeyboardOnTap(
            child: Stack(
            children: [
              Column(
                children: [
                  _Header(onBack: () => Navigator.of(context).maybePop()),
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: keyboardSafePadding(
                        context,
                        const EdgeInsets.fromLTRB(22, 18, 22, 16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_errorMessage != null) ...[
                            AppErrorBanner(
                              heading: 'Could not generate flashcards',
                              body: _errorMessage!,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],
                          const _EyebrowLabel('MATERIALS'),
                          const SizedBox(height: 9),
                          _MaterialsPicker(
                            materials: materials,
                            selected: _selectedMaterialIds,
                            open: _materialsOpen,
                            summary: _materialsSummary(materials),
                            onToggle: () =>
                                setState(() => _materialsOpen = !_materialsOpen),
                            onChanged: (id, value) => setState(() {
                              value
                                  ? _selectedMaterialIds.add(id)
                                  : _selectedMaterialIds.remove(id);
                            }),
                          ),
                          const SizedBox(height: 22),
                          const _EyebrowLabel('DIFFICULTY', suffix: ' · PICK ANY'),
                          const SizedBox(height: 9),
                          _DifficultyPicker(
                            selected: _selectedDifficulties,
                            onChanged: (level, value) => setState(() {
                              if (value) {
                                _selectedDifficulties.add(level);
                              } else if (_selectedDifficulties.length > 1) {
                                // Same rule as Quiz setup: never let the
                                // last remaining selected level be removed.
                                _selectedDifficulties.remove(level);
                              }
                            }),
                          ),
                          const SizedBox(height: 22),
                          const _EyebrowLabel('CARDS TO AIM FOR'),
                          const SizedBox(height: 9),
                          _CountStepper(
                            count: _count,
                            onChanged: (value) => setState(() => _count = value),
                          ),
                          const SizedBox(height: 22),
                          const _EyebrowLabel('EXTRA INSTRUCTIONS', suffix: ' · OPTIONAL'),
                          const SizedBox(height: 9),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final chip in _kPromptChips)
                                _PromptChip(
                                  label: chip,
                                  // Replaces the prompt field's text outright,
                                  // capped at the field's own character limit.
                                  onTap: () => setState(() {
                                    _promptController.text = chip.length > 300
                                        ? chip.substring(0, 300)
                                        : chip;
                                  }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 9),
                          _PromptField(
                            controller: _promptController,
                            onChanged: () => setState(() {}),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _Footer(
                    canGenerate: _canGenerate,
                    onGenerate: () => _generate(materials),
                  ),
                ],
              ),
              if (_generating)
                GenerationLoadingOverlay(
                  config: kFlashcardLoadingConfig,
                  fixedLine: buildGenerationFixedLine(
                    count: _count,
                    noun: 'flashcards',
                    difficulties: _selectedDifficulties,
                  ),
                ),
            ],
            ),
          );
        },
      ),
    );
  }
}

/// The red header with the back button and the screen's title.
class _Header extends StatelessWidget {
  /// Builds the header, calling [onBack] when the back button is tapped.
  const _Header({required this.onBack});

  /// Called when the back button is tapped.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
      decoration: const BoxDecoration(
        color: AppColors.red,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            HeaderCircleButton(icon: Icons.arrow_back_ios_new, onTap: onBack),
            const SizedBox(width: 13),
            // Ellipsis keeps a long title on one line instead of pushing the Row wider than the screen.
            Expanded(
              child: Text(
                'Flashcard setup',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small all-caps section label, with an optional dimmer suffix.
class _EyebrowLabel extends StatelessWidget {
  /// Builds the label, with an optional [suffix].
  const _EyebrowLabel(this.label, {this.suffix});

  /// The label's main text.
  final String label;

  /// Extra text shown after [label] in a dimmer color, or null for none.
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(
          fontFamily: 'Nunito',
          fontSize: 12,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.06 * 12,
          color: _kEyebrowInk,
        ),
        children: [
          TextSpan(text: label),
          if (suffix != null) TextSpan(text: suffix, style: const TextStyle(color: _kEyebrowFaint)),
        ],
      ),
    );
  }
}

/// The collapsible materials list: a closed-state summary row that
/// expands into the full checkable list.
class _MaterialsPicker extends StatelessWidget {
  /// Builds the picker.
  const _MaterialsPicker({
    required this.materials,
    required this.selected,
    required this.open,
    required this.summary,
    required this.onToggle,
    required this.onChanged,
  });

  /// The course's materials to list.
  final List<StudyMaterial> materials;

  /// Which materials are checked.
  final Set<String> selected;

  /// Whether the full list is expanded.
  final bool open;

  /// The closed-state summary text.
  final String summary;

  /// Called when the summary row is tapped, to expand or collapse.
  final VoidCallback onToggle;

  /// Called when a material's checked state changes.
  final void Function(String id, bool value) onChanged;

  /// Builds the summary row, bordered red when nothing is selected yet
  /// and navy while expanded, plus the checkable list when expanded.
  @override
  Widget build(BuildContext context) {
    final noMats = selected.isEmpty;
    final edgeColor = open ? AppColors.navy : (noMats ? AppColors.red : AppColors.borderLight);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: onToggle,
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: edgeColor, width: 2),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.cardTint,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(Icons.menu_book_outlined, size: 17, color: AppColors.navy),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    summary,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: noMats ? AppColors.placeholder : AppColors.navy,
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: const Icon(Icons.expand_more, size: 20, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
        if (open) ...[
          const SizedBox(height: 8),
          if (materials.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('No materials in this course yet.', style: AppTypography.subtitle),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.cardTint, width: 2),
                boxShadow: [
                  BoxShadow(color: AppColors.navy.withValues(alpha: 0.06), offset: const Offset(0, 3)),
                ],
              ),
              child: Column(
                children: [
                  for (final material in materials) ...[
                    _MaterialRow(
                      material: material,
                      selected: selected.contains(material.materialId),
                      onChanged: (value) => onChanged(material.materialId, value),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// One material's row in the expanded materials list: a checkbox, its
/// title, and its file-type tag.
class _MaterialRow extends StatelessWidget {
  /// Builds the row for [material].
  const _MaterialRow({
    required this.material,
    required this.selected,
    required this.onChanged,
  });

  /// The material this row represents.
  final StudyMaterial material;

  /// Whether this material is checked.
  final bool selected;

  /// Called with the new checked state when the row is tapped.
  final ValueChanged<bool> onChanged;

  /// Builds the row, toggling [selected] on tap.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: ValueKey('material-${material.materialId}'),
      onTap: () => onChanged(!selected),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? _kFieldTint : Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppColors.navy : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: selected ? AppColors.navy : AppColors.borderLight, width: 2),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                material.title,
                style: const TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  height: 1.3,
                  color: AppColors.navy,
                ),
              ),
            ),
            Text(
              material.type.toUpperCase(),
              style: const TextStyle(
                fontFamily: 'Nunito',
                fontSize: 10,
                fontWeight: FontWeight.w900,
                color: _kEyebrowInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The row of three difficulty toggle buttons (easy/medium/hard).
class _DifficultyPicker extends StatelessWidget {
  /// Builds the row.
  const _DifficultyPicker({required this.selected, required this.onChanged});

  /// Which difficulty levels are on.
  final Set<DifficultyLevel> selected;

  /// Called with a level and its new on/off state when tapped.
  final void Function(DifficultyLevel level, bool value) onChanged;

  /// The display text for each difficulty level.
  static const _labels = {
    DifficultyLevel.easy: 'Easy',
    DifficultyLevel.medium: 'Medium',
    DifficultyLevel.hard: 'Hard',
  };

  /// Builds one button per difficulty level.
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final level in DifficultyLevel.values) ...[
          if (level != DifficultyLevel.values.first) const SizedBox(width: 8),
          Expanded(
            child: _DifficultyButton(
              key: ValueKey('difficulty-${level.name}'),
              label: _labels[level]!,
              on: selected.contains(level),
              onTap: () => onChanged(level, !selected.contains(level)),
            ),
          ),
        ],
      ],
    );
  }
}

/// One difficulty toggle button, styled to match Quiz setup's own
/// difficulty button exactly.
class _DifficultyButton extends StatelessWidget {
  /// Builds the button, shown on when [on] is true.
  const _DifficultyButton({super.key, required this.label, required this.on, required this.onTap});

  /// The button's text.
  final String label;

  /// Whether this level is currently selected.
  final bool on;

  /// Called when the button is tapped.
  final VoidCallback onTap;

  /// Builds the button, filled navy with a shadow when on, white and
  /// flat when off.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? AppColors.navy : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? AppColors.navy : AppColors.borderDefault, width: 2),
          // The selected button's shadow must stay the same as Quiz
          // setup's own difficulty button shadow (quiz_setup_screen.dart's
          // _buildDifficultySection) — update both together.
          boxShadow: on
              ? [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.15),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: AppTypography.quizOption(
            FontWeight.w900,
            color: on ? Colors.white : AppColors.disabledMuted,
          ),
        ),
      ),
    );
  }
}

/// The target card count control: a decrement circle, a typable number
/// field, and an increment circle.
class _CountStepper extends StatefulWidget {
  /// Builds the stepper at [count].
  const _CountStepper({required this.count, required this.onChanged});

  /// The current target count.
  final int count;

  /// Called with the new count whenever it changes.
  final ValueChanged<int> onChanged;

  @override
  State<_CountStepper> createState() => _CountStepperState();
}

/// Owns [_CountStepper]'s text field, so typed digits can be tracked
/// separately from the committed, clamped count in [_CountStepper.count].
class _CountStepperState extends State<_CountStepper> {
  /// The field's text, starting at the initial count.
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.count}',
  );

  /// Tracks whether the field is focused, to commit on losing it.
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant _CountStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only resync from outside (the +/- buttons) while the field isn't
    // being actively edited, so mid-typing text is never clobbered.
    if (widget.count != oldWidget.count && !_focusNode.hasFocus) {
      _controller.text = '${widget.count}';
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Commits the field's value once it loses focus.
  void _onFocusChange() {
    if (!_focusNode.hasFocus) _commit();
  }

  /// Updates the count as the student types. Skips an empty or invalid
  /// value, and never clamps here, so a partial number is not changed.
  void _onChangedText(String text) {
    final parsed = int.tryParse(text);
    if (parsed != null) widget.onChanged(parsed);
  }

  /// Invalid or empty input reverts to the last valid count; a valid number
  /// is clamped to the same [_kMinCount, _kMaxCount] range as the +/- buttons.
  void _commit() {
    final parsed = int.tryParse(_controller.text);
    final next = parsed == null
        ? widget.count
        : parsed.clamp(_kMinCount, _kMaxCount);
    _controller.text = '$next';
    if (next != widget.count) widget.onChanged(next);
  }

  /// Builds the decrement circle, the typable field, and the increment
  /// circle, disabling either circle once its bound is reached.
  @override
  Widget build(BuildContext context) {
    final atMin = widget.count <= _kMinCount;
    final atMax = widget.count >= _kMaxCount;

    return Row(
      children: [
        _StepCircle(
          valueKey: const ValueKey('count-decrement'),
          symbol: '−',
          enabled: !atMin,
          onTap: () => widget.onChanged(widget.count - 1),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: TextField(
            key: const ValueKey('count-field'),
            controller: _controller,
            focusNode: _focusNode,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: _onChangedText,
            onSubmitted: (_) => _focusNode.unfocus(),
            style: const TextStyle(
              fontFamily: 'Nunito',
              fontSize: 30,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
            ),
          ),
        ),
        const SizedBox(width: 14),
        _StepCircle(
          valueKey: const ValueKey('count-increment'),
          symbol: '+',
          enabled: !atMax,
          onTap: () => widget.onChanged(widget.count + 1),
        ),
      ],
    );
  }
}

/// One of the count stepper's +/- circular buttons.
class _StepCircle extends StatelessWidget {
  /// Builds the circle showing [symbol], disabled when [enabled] is false.
  const _StepCircle({required this.valueKey, required this.symbol, required this.enabled, required this.onTap});

  /// The key used to find this circle in tests. Named valueKey rather
  /// than key because it is applied to the inner GestureDetector, not to
  /// this widget itself (this widget takes no key of its own).
  final Key valueKey;

  /// The circle's "+" or "−" text.
  final String symbol;

  /// Whether the circle responds to taps.
  final bool enabled;

  /// Called when the circle is tapped.
  final VoidCallback onTap;

  /// Builds the circle, filled navy when enabled and tinted when not.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: valueKey,
      onTap: enabled ? onTap : null,
      child: Container(
        width: 46,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? AppColors.navy : AppColors.cardTint,
          shape: BoxShape.circle,
        ),
        child: Text(
          symbol,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 26,
            fontWeight: FontWeight.w900,
            height: 1,
            color: enabled ? Colors.white : _kEyebrowFaint,
          ),
        ),
      ),
    );
  }
}

/// One tappable suggestion chip that fills the custom prompt field with
/// its own text.
class _PromptChip extends StatelessWidget {
  /// Builds the chip showing [label].
  const _PromptChip({required this.label, required this.onTap});

  /// The chip's text, also the text it fills the prompt field with.
  final String label;

  /// Called when the chip is tapped.
  final VoidCallback onTap;

  /// Builds the pill-shaped chip.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: AppColors.borderDefault, width: 2),
        ),
        child: Text(
          label,
          style: const TextStyle(fontFamily: 'Nunito', fontSize: 12, fontWeight: FontWeight.w900, color: _kMutedInk),
        ),
      ),
    );
  }
}

/// The custom-prompt text box, with its character counter and the
/// warning/limit-reached states as the student approaches the cap.
class _PromptField extends StatelessWidget {
  /// Builds the field.
  const _PromptField({required this.controller, required this.onChanged});

  /// The field's text.
  final TextEditingController controller;

  /// Called on every text change, to let the screen rebuild its own state.
  final VoidCallback onChanged;

  /// Builds the field, switching to the warning color near the character
  /// cap and to the error color once the cap is reached.
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final len = controller.text.length;
        final atLimit = len >= _kCustomPromptMaxLength;
        final approaching = len >= 260;
        final edgeColor = atLimit ? AppColors.red : (approaching ? _kAmber : AppColors.borderLight);
        final hintColor = atLimit ? AppColors.errorText : AppColors.warningText;
        final countColor = atLimit ? AppColors.errorText : (approaching ? AppColors.warningText : _kEyebrowInk);
        final hint = atLimit
            ? 'Character limit reached'
            : (approaching ? 'Approaching the limit' : '');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: controller,
              maxLength: _kCustomPromptMaxLength,
              maxLines: 3,
              // Submits and closes the keyboard on Enter instead of
              // inserting a line break, since a multiline field is
              // otherwise the one control on this screen with no way to
              // close the keyboard from the keyboard itself.
              textInputAction: TextInputAction.done,
              // Hides the field's own counter; the Row below shows the
              // count with this screen's own colors instead.
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
              onChanged: (_) => onChanged(),
              style: const TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy, height: 1.5),
              decoration: InputDecoration(
                hintText: 'e.g. include an example with each flashcard',
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: edgeColor, width: 2)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: edgeColor, width: 2)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: AppColors.navy, width: 2)),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(hint, style: TextStyle(fontFamily: 'Nunito', fontSize: 11, fontWeight: FontWeight.w800, color: hintColor)),
                Text('$len/$_kCustomPromptMaxLength', style: TextStyle(fontFamily: 'Nunito', fontSize: 11, fontWeight: FontWeight.w900, color: countColor)),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// The pinned "Generate flashcards" button at the bottom of the screen.
class _Footer extends StatelessWidget {
  /// Builds the footer; the button is disabled while [canGenerate] is false.
  const _Footer({required this.canGenerate, required this.onGenerate});

  /// Whether the Generate button is enabled.
  final bool canGenerate;

  /// Called when Generate is tapped.
  final VoidCallback onGenerate;

  /// Builds the button, filled pale red when disabled rather than the
  /// generic grey loading look, so it still reads as the primary action.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.05), offset: const Offset(0, -3))],
      ),
      child: AppButton(
        label: 'Generate flashcards',
        variant: AppButtonVariant.accent,
        height: 56,
        borderRadius: 18,
        shadowColor: canGenerate ? AppColors.redShadow.withValues(alpha: 0.6) : Colors.transparent,
        disabledBackgroundColor: _kDisabledRedFill,
        onPressed: canGenerate ? onGenerate : null,
      ),
    );
  }
}

