import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/enums.dart';
import '../../models/study_material.dart';
import '../../services/quiz_generation_service.dart' show GenerationFailure;
import '../../services/quiz_session_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/error_messages.dart';
import '../../utils/keyboard_safe_padding.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_error_banner.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/dismiss_keyboard_on_tap.dart';
import '../../widgets/generation_loading_overlay.dart';
import '../../widgets/status_bar_style.dart';
import 'quiz_play_screen.dart';
import 'widgets/quiz_icon_button.dart';

/// The Quiz setup screen's wording for the loading overlay shown during
/// a fresh generation.
const kQuizLoadingConfig = GenerationLoadingConfig(
  sentence: 'Preparing your quiz...',
  tip: 'Try to answer before you look at the options.',
  longWaitMessage: "Thanks for your patience. We're still putting it together.",
);

/// The loading overlay's wording for a Retake, used from
/// `quiz_sessions_screen.dart`'s retake flow rather than from this
/// screen. Shares the same tip and long-wait message as
/// [kQuizLoadingConfig]; only the opening line differs.
const kQuizRetakeLoadingConfig = GenerationLoadingConfig(
  sentence: 'Creating new questions for you...',
  tip: 'Try to answer before you look at the options.',
  longWaitMessage: "Thanks for your patience. We're still putting it together.",
);

/// Lets the student pick materials, difficulty levels, a target question
/// count, a mode, and an optional custom prompt, then generate a quiz.
/// Opened only from `quiz_sessions_screen.dart`.
class QuizSetupScreen extends StatefulWidget {
  /// Builds the screen for the course to generate a quiz in.
  const QuizSetupScreen({
    super.key,
    required this.courseId,
    required this.courseName,
    required this.service,
  });

  /// The course to generate a quiz for.
  final String courseId;

  /// The course's display name, shown in the header.
  final String courseName;

  /// The service used for every Firestore and generation call.
  final QuizSessionService service;

  @override
  State<QuizSetupScreen> createState() => _QuizSetupScreenState();
}

/// The lowest question count the student can set.
const int _minQuestionCount = 5;

/// The highest question count the student can set.
const int _maxQuestionCount = 150;

/// The count shown when the screen first opens.
const int _defaultQuestionCount = 10;

/// The suggestion chips offered above the custom prompt field.
const List<String> _promptChips = [
  'Include an example with each question',
  'Focus on definitions',
  'Add real-world scenarios',
];

/// Holds [QuizSetupScreen]'s form state and drives generation.
class _QuizSetupScreenState extends State<QuizSetupScreen> {
  /// The course's materials, fetched once when the screen opens.
  late Future<List<StudyMaterial>> _materialsFuture;

  /// Which materials are checked.
  final Set<String> _selectedMaterialIds = {};

  /// Whether the materials list is expanded.
  bool _materialsOpen = true;

  /// The difficulty levels chosen for generation. Easy starts selected.
  final Set<DifficultyLevel> _selectedDifficulties = {DifficultyLevel.easy};

  /// The target question count.
  int _count = _defaultQuestionCount;

  /// The chosen quiz mode.
  Mode _mode = Mode.exam;

  /// The custom-prompt field's text.
  final _promptController = TextEditingController();

  /// Whether a generation request is in flight.
  bool _generating = false;

  /// The error banner's text, or null to show no banner.
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _materialsFuture = widget.service.fetchMaterials(widget.courseId);
    // Rebuilds on every keystroke, to update the character counter.
    _promptController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  /// Clamps the count, generates a quiz, and routes the result: shows
  /// the fewer/more-questions dialog when the count does not match,
  /// commits a Learning session once the decision is final, and opens
  /// the Play screen. Shows the matching error banner on failure.
  Future<void> _generate(List<StudyMaterial> allMaterials) async {
    final materials = allMaterials
        .where((m) => _selectedMaterialIds.contains(m.materialId))
        .toList();
    if (materials.isEmpty || _selectedDifficulties.isEmpty) return;

    // Clamp the count first. Generate can be tapped before a typed value
    // is committed, so the raw state may still be outside the allowed range.
    final clampedCount = _count.clamp(_minQuestionCount, _maxQuestionCount);

    setState(() {
      _count = clampedCount;
      _generating = true;
      _errorMessage = null;
    });
    // Close the keyboard. This lets the count field show the clamped value.
    FocusScope.of(context).unfocus();

    try {
      final result = await widget.service.createSession(
        courseId: widget.courseId,
        materials: materials,
        difficulties: _selectedDifficulties.toList(),
        count: _count,
        mode: _mode,
        customPrompt: _promptController.text.trim().isEmpty
            ? null
            : _promptController.text.trim(),
      );
      if (!mounted) return;
      setState(() => _generating = false);

      // One decision gate for both modes: `createSession` writes nothing,
      // so declining here leaves no trace to clean up either way.
      if (result.gotFewerThanRequested || result.gotMoreThanRequested) {
        final startAnyway = await _showLimitDialog(
          actual: result.session.numberOfQuestions,
          requested: result.requestedCount,
          isMore: result.gotMoreThanRequested,
        );
        if (!mounted || startAnyway != true) return;
      }
      if (!mounted) return;

      if (result.session.mode == Mode.learning) {
        // Held until the decision above is final, so a decline never
        // leaves an orphaned session behind.
        await widget.service.commitLearningSession(
          session: result.session,
          questions: result.questions,
        );
      }
      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          // Exam mode plays from an in-memory draft; its first write is
          // `QuizSessionService.submitExamSession`, at the end. Learning
          // mode was just committed above, so it plays by session ID.
          builder: (_) => result.session.mode == Mode.exam
              ? QuizPlayScreen.examDraft(
                  session: result.session,
                  questions: result.questions,
                  service: widget.service,
                )
              : QuizPlayScreen(
                  sessionId: result.session.sessionId,
                  service: widget.service,
                ),
        ),
      );
    } on NoQuestionsGeneratedException catch (e) {
      // The material could not support any questions. Unlike
      // `flashcard_setup_screen.dart`, which treats a zero-card result
      // as part of its fewer-than-requested dialog, Quiz generation
      // throws for this case instead.
      if (!mounted) return;
      setState(() {
        _generating = false;
        _errorMessage = e.note ?? kQuizNoItemsMessage;
      });
    } on GenerationFailure catch (e) {
      // The generation service could not be reached, or failed in some
      // other way.
      if (!mounted) return;
      setState(() {
        _generating = false;
        _errorMessage = e.isUnreachable
            ? kNetworkFailureMessage
            : kGenericFailureMessage;
      });
    } catch (_) {
      // Any other failure.
      if (!mounted) return;
      setState(() {
        _generating = false;
        _errorMessage = kGenericFailureMessage;
      });
    }
  }

  /// Shows the shared confirmation dialog for a count that didn't match
  /// what the student asked for — [isMore] picks the "more questions than
  /// asked" wording, otherwise it's "fewer questions than asked".
  Future<bool> _showLimitDialog({
    required int actual,
    required int requested,
    required bool isMore,
  }) {
    return showConfirmDialog(
      context,
      title: isMore ? 'More questions than asked' : 'Fewer questions than asked',
      message: isMore
          ? 'Your material supported $actual solid questions, more than the $requested you aimed for. '
                'Start with these $actual, or change the setup.'
          : 'Your material supported $actual solid questions out of the $requested you aimed for. '
                'Start with these $actual, or add another material.',
      confirmLabel: 'Start with these $actual',
      cancelLabel: 'Change the setup',
      icon: Icons.warning_amber_rounded,
      iconColor: AppColors.warningText,
      iconBackgroundColor: AppColors.warningBackground,
      confirmVariant: AppButtonVariant.primary,
      confirmShadowColor: AppColors.navy.withValues(alpha: 0.10),
    );
  }

  /// Builds the header, the scrollable form (materials, difficulty,
  /// count, mode, custom prompt), the pinned Generate footer, and the
  /// loading overlay while generating.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Scaffold(
        backgroundColor: Colors.white,
        // Keeps the Generate footer pinned at the bottom of the Column
        // instead of letting the keyboard drag it up above the content;
        // keyboardSafePadding below makes the scroll view's own padding
        // account for the keyboard instead.
        resizeToAvoidBottomInset: false,
        body: DismissKeyboardOnTap(
          child: SafeArea(
          top: false,
          child: Stack(
            children: [
              Column(
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
                    decoration: const BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(28),
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Row(
                        children: [
                          QuizIconButton(
                            icon: Icons.arrow_back,
                            semanticLabel: 'Back',
                            onTap: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(width: 13),
                          // Ellipsis keeps a long title on one line instead of pushing the Row wider than the screen.
                          Expanded(
                            child: Text(
                              'Quiz setup',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.quizHeaderTitle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: FutureBuilder<List<StudyMaterial>>(
                      future: _materialsFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final materials = snapshot.data ?? const [];
                        return SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: keyboardSafePadding(
                            context,
                            const EdgeInsets.fromLTRB(22, 4, 22, 16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_errorMessage != null) ...[
                                AppErrorBanner(
                                  heading: 'Could not generate quiz',
                                  body: _errorMessage!,
                                ),
                                const SizedBox(height: 16),
                              ],
                              _buildMaterialsSection(materials),
                              const SizedBox(height: 22),
                              _buildDifficultySection(),
                              const SizedBox(height: 22),
                              _buildCountSection(),
                              const SizedBox(height: 22),
                              _buildModeSection(),
                              const SizedBox(height: 22),
                              _buildExtraInstructionsSection(),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(26),
                      ),
                      // Matches `flashcard_setup_screen.dart`'s `_Footer`
                      // exactly: same faint upward shadow.
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.navy.withValues(alpha: 0.05),
                          offset: const Offset(0, -3),
                        ),
                      ],
                    ),
                    child: FutureBuilder<List<StudyMaterial>>(
                      future: _materialsFuture,
                      builder: (context, snapshot) {
                        final materials = snapshot.data ?? const [];
                        final canGenerate =
                            !_generating &&
                            _selectedMaterialIds.isNotEmpty &&
                            _selectedDifficulties.isNotEmpty &&
                            snapshot.connectionState == ConnectionState.done;
                        return AppButton(
                          label: 'Generate quiz',
                          variant: AppButtonVariant.accent,
                          height: 56,
                          borderRadius: 18,
                          shadowColor: canGenerate
                              ? AppColors.redShadow.withValues(alpha: 0.6)
                              : Colors.transparent,
                          disabledBackgroundColor: AppColors.disabledRedFill,
                          onPressed: canGenerate
                              ? () => _generate(materials)
                              : null,
                        );
                      },
                    ),
                  ),
                ],
              ),
              if (_generating)
                GenerationLoadingOverlay(
                  config: kQuizLoadingConfig,
                  fixedLine: buildGenerationFixedLine(
                    count: _count,
                    noun: 'questions',
                    difficulties: _selectedDifficulties,
                  ),
                ),
            ],
          ),
          ),
        ),
      ),
    );
  }

  /// Builds the collapsible materials section: a summary row that
  /// expands into the full checkable list.
  Widget _buildMaterialsSection(List<StudyMaterial> materials) {
    final summary = _selectedMaterialIds.isEmpty
        ? 'Select materials'
        : (_selectedMaterialIds.length == 1
              ? materials
                    .firstWhere(
                      (m) => m.materialId == _selectedMaterialIds.first,
                      // The selected material vanished from the list;
                      // falls back to an empty placeholder when there is
                      // nothing left to fall back to.
                      orElse: () => materials.isEmpty
                          ? StudyMaterial(
                              materialId: '',
                              title: '',
                              type: '',
                              document: '',
                              courseId: '',
                              extractedText: '',
                            )
                          : materials.first,
                    )
                    .title
              : '${_selectedMaterialIds.length} materials selected');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('MATERIALS', style: AppTypography.quizEyebrow),
        const SizedBox(height: 9),
        GestureDetector(
          onTap: () => setState(() => _materialsOpen = !_materialsOpen),
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _materialsOpen ? AppColors.navy : AppColors.borderLight,
                width: 2,
              ),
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
                  child: const Icon(
                    Icons.menu_book_outlined,
                    size: 17,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    summary,
                    style: AppTypography.quizOption(
                      FontWeight.w900,
                      color: _selectedMaterialIds.isEmpty
                          ? AppColors.placeholder
                          : AppColors.navy,
                    ),
                  ),
                ),
                Icon(
                  _materialsOpen
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (_materialsOpen)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.cardTint, width: 2),
            ),
            child: materials.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      'No materials available for this course yet.',
                      style: AppTypography.quizEmptyBody,
                    ),
                  )
                : Column(
                    children: materials.map((m) {
                      final on = _selectedMaterialIds.contains(m.materialId);
                      return _MaterialRow(
                        material: m,
                        selected: on,
                        onTap: () => setState(() {
                          if (on) {
                            _selectedMaterialIds.remove(m.materialId);
                          } else {
                            _selectedMaterialIds.add(m.materialId);
                          }
                        }),
                      );
                    }).toList(),
                  ),
          ),
      ],
    );
  }

  /// Builds the row of three difficulty toggle buttons.
  Widget _buildDifficultySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('DIFFICULTY', style: AppTypography.quizEyebrow),
        const SizedBox(height: 9),
        Row(
          children: DifficultyLevel.values.map((level) {
            final on = _selectedDifficulties.contains(level);
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: level == DifficultyLevel.values.last ? 0 : 8,
                ),
                child: GestureDetector(
                  onTap: () => setState(() {
                    if (on) {
                      if (_selectedDifficulties.length > 1) {
                        _selectedDifficulties.remove(level);
                      }
                    } else {
                      _selectedDifficulties.add(level);
                    }
                  }),
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: on ? AppColors.navy : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: on ? AppColors.navy : AppColors.borderDefault,
                        width: 2,
                      ),
                      // The selected button's shadow must stay the same
                      // as `flashcard_setup_screen.dart`'s
                      // `_DifficultyButton` shadow — update both together.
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
                      _difficultyLabel(level),
                      style: AppTypography.quizOption(
                        FontWeight.w900,
                        color: on ? Colors.white : AppColors.disabledMuted,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  /// Builds the target question count section.
  Widget _buildCountSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('QUESTIONS TO AIM FOR', style: AppTypography.quizEyebrow),
        const SizedBox(height: 9),
        _CountStepper(
          count: _count,
          onChanged: (value) => setState(() => _count = value),
        ),
      ],
    );
  }

  /// Builds the Exam Mode/Learning Mode picker.
  Widget _buildModeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('MODE', style: AppTypography.quizEyebrow),
        const SizedBox(height: 9),
        _ModeCard(
          icon: Icons.description_outlined,
          title: 'Exam Mode',
          subtitle: "Answer everything first. No exit until you submit.",
          selected: _mode == Mode.exam,
          onTap: () => setState(() => _mode = Mode.exam),
        ),
        const SizedBox(height: 8),
        _ModeCard(
          icon: Icons.school_outlined,
          title: 'Learning Mode',
          subtitle: 'Feedback, explanation and source after each one.',
          selected: _mode == Mode.learning,
          onTap: () => setState(() => _mode = Mode.learning),
        ),
      ],
    );
  }

  /// Builds the custom-prompt section: suggestion chips, the text
  /// field, and its character counter.
  Widget _buildExtraInstructionsSection() {
    final length = _promptController.text.length;
    final atLimit = length >= 300;
    final approaching = length >= 260;
    final counterColor = atLimit
        ? AppColors.errorText
        : (approaching ? AppColors.warningText : AppColors.placeholder);
    final edgeColor = atLimit
        ? AppColors.red
        // Same value as AppColors.pointsBadgeDot.
        : (approaching ? const Color(0xFFF5A524) : AppColors.borderLight);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A single Text.rich, not a Row of two Texts, so the combined
        // label wraps as one unit instead of each Text claiming its own
        // unconstrained width and overflowing a narrow screen.
        Text.rich(
          TextSpan(
            text: 'EXTRA INSTRUCTIONS ',
            style: AppTypography.quizEyebrow,
            children: [
              TextSpan(
                text: '· OPTIONAL',
                style: AppTypography.quizEyebrow.copyWith(
                  color: AppColors.textOnDisabled,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _promptChips.map((chip) {
            return GestureDetector(
              // Replaces the prompt field's text outright, capped at the
              // field's own character limit.
              onTap: () {
                final next = chip.length > 300 ? chip.substring(0, 300) : chip;
                _promptController.text = next;
                _promptController.selection = TextSelection.collapsed(
                  offset: next.length,
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.borderDefault, width: 2),
                ),
                child: Text(
                  chip,
                  style: AppTypography.quizOption(
                    FontWeight.w900,
                    color: AppColors.disabledMuted,
                  ).copyWith(fontSize: 12),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _promptController,
          maxLength: 300,
          maxLines: 3,
          // Submits and closes the keyboard on Enter instead of
          // inserting a line break, since a multiline field is
          // otherwise the one control on this screen with no way to
          // close the keyboard from the keyboard itself.
          textInputAction: TextInputAction.done,
          // Hides the field's own counter; the Row below shows the
          // count with this screen's own colors instead.
          buildCounter: (
            _, {
            required currentLength,
            required isFocused,
            maxLength,
          }) => null,
          decoration: InputDecoration(
            hintText: 'e.g. include an example with each question',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: edgeColor, width: 2),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: edgeColor, width: 2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: edgeColor, width: 2),
            ),
          ),
          style: AppTypography.quizOption(FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              atLimit
                  ? 'Character limit reached'
                  : (approaching ? 'Approaching the limit' : ''),
              style: AppTypography.quizEmptyBody.copyWith(
                color: counterColor,
                fontSize: 11,
              ),
            ),
            Text(
              '$length/300',
              style: AppTypography.quizBadge.copyWith(color: counterColor),
            ),
          ],
        ),
      ],
    );
  }

  /// Returns [level]'s display text.
  String _difficultyLabel(DifficultyLevel level) {
    switch (level) {
      case DifficultyLevel.easy:
        return 'Easy';
      case DifficultyLevel.medium:
        return 'Medium';
      case DifficultyLevel.hard:
        return 'Hard';
    }
  }
}

/// One material's row in the expanded materials list: a checkbox, its
/// title, and its file-type tag.
class _MaterialRow extends StatelessWidget {
  /// Builds the row for [material].
  const _MaterialRow({
    required this.material,
    required this.selected,
    required this.onTap,
  });

  /// The material this row represents.
  final StudyMaterial material;

  /// Whether this material is checked.
  final bool selected;

  /// Called when the row is tapped.
  final VoidCallback onTap;

  /// Builds the row, toggling [selected] on tap.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF4F6FF) : Colors.white,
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
                border: Border.all(
                  color: selected ? AppColors.navy : AppColors.borderLight,
                  width: 2,
                ),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                material.title,
                style: AppTypography.quizOption(FontWeight.w900),
              ),
            ),
            Text(
              material.type.toUpperCase(),
              style: AppTypography.quizBadge.copyWith(
                color: AppColors.placeholder,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the count stepper's +/- circular buttons.
class _StepperButton extends StatelessWidget {
  /// Builds the button showing [icon], disabled when [enabled] is false.
  const _StepperButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  /// The button's icon.
  final IconData icon;

  /// Whether the button responds to taps.
  final bool enabled;

  /// Called when the button is tapped.
  final VoidCallback onTap;

  /// Builds the circle, filled navy when enabled and tinted when not.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 46,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? AppColors.navy : AppColors.cardTint,
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          color: enabled ? Colors.white : AppColors.textOnDisabled,
        ),
      ),
    );
  }
}

/// The target question count control: a decrement circle, a typable
/// number field, and an increment circle. Matches
/// `flashcard_setup_screen.dart`'s `_CountStepper` exactly: same bounds,
/// same commit-on-blur/submit behavior, same digits-only input, same
/// invalid/empty-input fallback. Kept Quiz-local rather than shared
/// across features.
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

  /// Invalid or empty input reverts to the last valid count; a valid
  /// number is clamped to the same [_minQuestionCount, _maxQuestionCount]
  /// range as the +/- buttons.
  void _commit() {
    final parsed = int.tryParse(_controller.text);
    final next = parsed == null
        ? widget.count
        : parsed.clamp(_minQuestionCount, _maxQuestionCount);
    _controller.text = '$next';
    if (next != widget.count) widget.onChanged(next);
  }

  /// Builds the decrement circle, the typable field, and the increment
  /// circle, disabling either circle once its bound is reached.
  @override
  Widget build(BuildContext context) {
    final atMin = widget.count <= _minQuestionCount;
    final atMax = widget.count >= _maxQuestionCount;

    return Row(
      children: [
        _StepperButton(
          icon: Icons.remove,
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
            style: AppTypography.quizOption(FontWeight.w900)
                .copyWith(fontSize: 30),
            decoration: const InputDecoration(
              border: InputBorder.none,
              isDense: true,
            ),
          ),
        ),
        const SizedBox(width: 14),
        _StepperButton(
          icon: Icons.add,
          enabled: !atMax,
          onTap: () => widget.onChanged(widget.count + 1),
        ),
      ],
    );
  }
}

/// One mode option card (Exam Mode or Learning Mode). Quiz setup has no
/// Flashcards equivalent, since Flashcards has no mode choice.
class _ModeCard extends StatelessWidget {
  /// Builds the card, filled navy when [selected].
  const _ModeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  /// The card's icon.
  final IconData icon;

  /// The mode's name.
  final String title;

  /// The mode's description.
  final String subtitle;

  /// Whether this mode is currently chosen.
  final bool selected;

  /// Called when the card is tapped.
  final VoidCallback onTap;

  /// Builds the icon, title, and subtitle.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: selected ? AppColors.navy : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.navy : AppColors.borderDefault,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: 0.18)
                    : AppColors.cardTint,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                icon,
                size: 19,
                color: selected ? Colors.white : AppColors.navy,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.quizOption(
                      FontWeight.w900,
                      color: selected ? Colors.white : AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.quizEmptyBody.copyWith(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.7)
                          : AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
