import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/enums.dart';
import '../../models/question.dart';
import '../../models/quiz_session.dart';
import '../../services/quiz_session_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/draggable_overflow_text.dart';
import '../../widgets/save_and_leave_sheet.dart';
import '../../widgets/status_bar_style.dart';
import 'performance_summary_screen.dart';
import 'widgets/quiz_icon_button.dart';

/// Shows one quiz question at a time, in Learning mode, Exam mode, or
/// Practice. Reached one of three ways: a real Learning-mode session
/// ([sessionId], saved to Firestore as the student goes), an Exam-mode
/// draft ([examDraftSession]/[examDraftQuestions], kept only in memory
/// until Submit), or a Practice Now round ([practiceQuestions], never
/// saved).
class QuizPlayScreen extends StatefulWidget {
  const QuizPlayScreen({
    super.key,
    this.sessionId,
    this.practiceQuestions,
    required this.service,
  }) : examDraftSession = null,
       examDraftQuestions = null,
       assert(
         (sessionId == null) != (practiceQuestions == null),
         'Exactly one of sessionId or practiceQuestions must be given',
       );

  /// Creates the screen for an Exam session that has not been written to
  /// Firestore yet. [session] and [questions] already carry real, reserved
  /// ids; [QuizSessionService.submitExamSession] writes them once, at the
  /// end.
  const QuizPlayScreen.examDraft({
    super.key,
    required QuizSession session,
    required List<Question> questions,
    required this.service,
  }) : sessionId = null,
       practiceQuestions = null,
       examDraftSession = session,
       examDraftQuestions = questions;

  /// ID of a real, saved Learning-mode session to resume.
  final String? sessionId;

  /// Questions for an ephemeral Practice Now round.
  final List<Question>? practiceQuestions;

  /// An Exam session held in memory, not yet written to Firestore.
  final QuizSession? examDraftSession;

  /// The draft session's questions, matching [examDraftSession].
  final List<Question>? examDraftQuestions;

  /// Fetches and saves session and question data in Firestore.
  final QuizSessionService service;

  /// True when this screen is showing a Practice Now round.
  bool get isPractice => practiceQuestions != null;

  /// True when this screen is showing an unwritten Exam draft.
  bool get isExamDraft => examDraftSession != null;

  @override
  State<QuizPlayScreen> createState() => _QuizPlayScreenState();
}

/// Holds the loading state and loaded session data, and drives moving
/// between questions, saving answers, and finishing the session.
class _QuizPlayScreenState extends State<QuizPlayScreen> {
  /// The session and questions being loaded, then shown, by [FutureBuilder].
  late Future<_PlayData> _dataFuture;

  /// Index of the question currently shown.
  int _index = 0;

  /// Whether the current question's answer and explanation are shown.
  bool _revealed = false;

  /// The student's picked answer per question index, kept in memory for
  /// instant UI feedback.
  final Map<int, String> _localAnswers = {};

  /// Learning or Exam mode for the current session.
  Mode _mode = Mode.learning;

  /// True while finishing the session, to disable the button and show a
  /// spinner.
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _dataFuture = _load();
  }

  /// Loads the question data for whichever of the three ways this screen
  /// was opened, and sets the starting mode, question index, and reveal
  /// state to match.
  Future<_PlayData> _load() async {
    if (widget.isPractice) {
      // Practice always starts with no answers given; Question.asUnanswered()
      // on the caller's side is what clears studentAnswer beforehand.
      final questions = widget.practiceQuestions!;
      _mode = Mode.learning;
      _index = 0;
      _revealed = false;
      return _PlayData(session: null, questions: questions);
    }

    if (widget.isExamDraft) {
      // The draft handed to this screen is the only copy of this session
      // until _finish writes it once, so there is nothing to fetch here.
      _mode = Mode.exam;
      _index = 0;
      _revealed = false;
      return _PlayData(
        session: widget.examDraftSession,
        questions: widget.examDraftQuestions!,
      );
    }

    // Fetch the real session and its questions from Firestore.
    final session = await widget.service.fetchSession(widget.sessionId!);
    final questions = await widget.service.fetchQuestions(widget.sessionId!);
    _mode = session.mode;
    _index = session.currentQuestionIndex.clamp(
      0,
      questions.isEmpty ? 0 : questions.length - 1,
    );
    // Restore any answers already given in a previous visit.
    for (var i = 0; i < questions.length; i++) {
      if (questions[i].studentAnswer != null) {
        _localAnswers[i] = questions[i].studentAnswer!;
      }
    }
    _revealed = isRevealedState(
      mode: _mode,
      current: questions.isEmpty ? null : questions[_index],
    );
    return _PlayData(session: session, questions: questions);
  }

  /// Records the student's chosen answer for the current question.
  Future<void> _pick(_PlayData data, String answer) async {
    // Stop if the answer is already revealed.
    if (_revealed) return;
    // Store the answer and refresh the UI.
    setState(() => _localAnswers[_index] = answer);
    // Save the answer to Firestore for a real session only.
    if (!widget.isPractice && !widget.isExamDraft) {
      await widget.service.submitAnswer(
        sessionId: widget.sessionId!,
        questionId: data.questions[_index].questionId,
        answer: answer,
      );
    }
  }

  /// Moves to the next question, or reveals the current one first in
  /// Learning mode.
  Future<void> _advance(_PlayData data) async {
    final isLast = _index >= data.questions.length - 1;

    // In Learning mode, reveal the current question before advancing.
    if (_mode == Mode.learning && !_revealed) {
      setState(() => _revealed = true);
      return;
    }

    // Finish instead of advancing once the last question is reached.
    if (isLast) {
      await _finish(data);
      return;
    }

    // Move to the next question and work out if it should start revealed.
    final nextIndex = _index + 1;
    setState(() {
      _index = nextIndex;
      _revealed = isRevealedState(
        mode: _mode,
        current: data.questions[nextIndex],
      );
    });
    // Save the new current-question index for a real session only.
    if (!widget.isPractice && !widget.isExamDraft) {
      await widget.service.setCurrentQuestionIndex(
        sessionId: widget.sessionId!,
        index: nextIndex,
      );
    }
  }

  /// Moves back one question (Exam mode's Previous button).
  Future<void> _previous(_PlayData data) async {
    // Stop if already on the first question.
    if (_index == 0) return;
    final prevIndex = _index - 1;
    setState(() => _index = prevIndex);
    // Save the new current-question index for a real session only.
    if (!widget.isPractice && !widget.isExamDraft) {
      await widget.service.setCurrentQuestionIndex(
        sessionId: widget.sessionId!,
        index: prevIndex,
      );
    }
  }

  /// Ends the quiz: scores Practice locally, submits an Exam draft, or
  /// completes a real session, then opens the results screen.
  Future<void> _finish(_PlayData data) async {
    // Show the loading state on the Finish button.
    setState(() => _finishing = true);
    if (widget.isPractice) {
      // Score Practice locally and go straight to a results screen —
      // nothing is saved.
      var correct = 0;
      for (var i = 0; i < data.questions.length; i++) {
        if (_localAnswers[i] == data.questions[i].correctAnswer) correct++;
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => PerformanceSummaryScreen.practiceResult(
            correct: correct,
            total: data.questions.length,
          ),
        ),
      );
      return;
    }

    if (widget.isExamDraft) {
      // Merge the local answers into the draft questions, then submit the
      // whole session in its one and only Firestore write.
      final answered = [
        for (var i = 0; i < data.questions.length; i++)
          data.questions[i].copyWith(studentAnswer: _localAnswers[i]),
      ];
      final completed = await widget.service.submitExamSession(
        draftSession: data.session!,
        answeredQuestions: answered,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => PerformanceSummaryScreen(
            sessionId: completed.sessionId,
            service: widget.service,
          ),
        ),
      );
      return;
    }

    // Go straight to the results screen without saving again if the
    // session was already completed, since completing it twice would
    // double-count its points.
    if (data.session != null && data.session!.isSessionCompleted) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => PerformanceSummaryScreen(
            sessionId: widget.sessionId!,
            service: widget.service,
          ),
        ),
      );
      return;
    }

    // Mark the real session complete, then open the results screen.
    await widget.service.completeSession(widget.sessionId!);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => PerformanceSummaryScreen(
          sessionId: widget.sessionId!,
          service: widget.service,
        ),
      ),
    );
  }

  /// Handles the close button: leaves immediately for Practice, or asks
  /// via a bottom sheet for a real session.
  Future<void> _askExit(_PlayData data) async {
    // Leave immediately for Practice, with no prompt.
    if (widget.isPractice) {
      Navigator.of(context).maybePop();
      return;
    }
    final answered = _localAnswers.length;
    final leave = await showSaveAndLeaveSheetModal<bool>(
      context,
      body:
          'You have answered $answered of ${data.questions.length} so far. '
          'We will keep this session so you can pick it up where you left off.',
      onSaveAndLeave: () => Navigator.of(context).pop(true),
      onKeepGoing: () => Navigator.of(context).pop(false),
    );
    if (leave == true && mounted) {
      Navigator.of(context).maybePop();
    }
  }

  /// Draws the header, the current question and its options, the
  /// explanation panel when revealed, and the Next/Previous buttons.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: FutureBuilder<_PlayData>(
          future: _dataFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SafeArea(
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError ||
                !snapshot.hasData ||
                snapshot.data!.questions.isEmpty) {
              return SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Text(
                      "Couldn't load this quiz.",
                      style: AppTypography.quizEmptyTitle,
                    ),
                  ),
                ),
              );
            }
            final data = snapshot.data!;
            final questions = data.questions;
            final total = questions.length;
            final isLast = _index >= total - 1;
            final current = questions[_index];
            final picked = _localAnswers[_index];
            final hasPick = picked != null;
            // True for Learning mode and for Practice; only a real
            // Exam-mode session has no close button.
            final canExit = widget.isPractice || _mode == Mode.learning;
            final locked = !widget.isPractice && _mode == Mode.exam;

            return SafeArea(
              top: false,
              child: Column(
                children: [
                  // Header: close button, lock badge, mode label, progress dots.
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
                    decoration: const BoxDecoration(color: AppColors.navy),
                    child: SafeArea(
                      bottom: false,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              if (canExit)
                                QuizIconButton(
                                  icon: Icons.close,
                                  size: 34,
                                  semanticLabel: 'Leave quiz',
                                  onTap: () => _askExit(data),
                                ),
                              if (locked)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.lock_outline,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'LOCKED',
                                        style: AppTypography.quizBadge.copyWith(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Question ${_index + 1} of $total',
                                  style: AppTypography.quizOption(
                                    FontWeight.w900,
                                    color: Colors.white,
                                  ).copyWith(fontSize: 15),
                                ),
                              ),
                              Text(
                                widget.isPractice
                                    ? 'Practice'
                                    : (_mode == Mode.learning
                                          ? 'Learning'
                                          : 'Exam'),
                                style: AppTypography.quizHeaderMeta,
                              ),
                            ],
                          ),
                          const SizedBox(height: 13),
                          Row(
                            children: List.generate(total, (i) {
                              final Color color;
                              if (i == _index) {
                                color = AppColors.red;
                              } else if (_localAnswers.containsKey(i)) {
                                color = Colors.white.withValues(alpha: 0.75);
                              } else {
                                color = Colors.white.withValues(alpha: 0.22);
                              }
                              return Expanded(
                                child: Container(
                                  margin: EdgeInsets.only(
                                    right: i == total - 1 ? 0 : 4,
                                  ),
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: color,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Question text, answer options, and the explanation panel.
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Overrides only size and weight; the rest comes
                          // from `AppTypography.quizQuestion`.
                          Text(
                            current.questionText,
                            style: AppTypography.quizQuestion.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 18),
                          ...current.options.map((option) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _OptionTile(
                                option: option,
                                index: current.options.indexOf(option),
                                selected: picked == option,
                                revealed: _revealed,
                                isCorrectOption:
                                    option == current.correctAnswer,
                                onTap: () => _pick(data, option),
                              ),
                            );
                          }),
                          if (_revealed) ...[
                            const SizedBox(height: 16),
                            _ExplanationPanel(question: current),
                          ],
                        ],
                      ),
                    ),
                  ),
                  // Next/Submit button, plus Previous when locked in Exam mode.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
                    child: Column(
                      children: [
                        AppButton(
                          label: nextButtonLabel(
                            mode: _mode,
                            revealed: _revealed,
                            isLastQuestion: isLast,
                          ),
                          height: 54,
                          borderRadius: 16,
                          variant: AppButtonVariant.accent,
                          // Leave unset while loading, so AppButton's own
                          // grey disabled shadow shows instead.
                          shadowColor: _finishing
                              ? null
                              : AppColors.navy.withValues(alpha: 0.10),
                          disabledBackgroundColor: AppColors.disabledRedFill,
                          disabledRemovesShadow: true,
                          loading: _finishing,
                          onPressed: hasPick && !_finishing
                              ? () => _advance(data)
                              : null,
                        ),
                        if (locked) ...[
                          const SizedBox(height: 10),
                          AppButton(
                            label: 'Previous',
                            variant: AppButtonVariant.outlinedNeutral,
                            height: 50,
                            borderRadius: 16,
                            activeBorderColor: AppColors.navy.withValues(alpha: 0.32),
                            activeTextColor: AppColors.navy,
                            activeShadowColor: AppColors.navy.withValues(alpha: 0.10),
                            onPressed: _index == 0
                                ? null
                                : () => _previous(data),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Bundles the session (if any) and its questions, loaded once and then
/// shown by the screen.
class _PlayData {
  _PlayData({required this.session, required this.questions});

  /// The session this data belongs to; null for a Practice round.
  final QuizSession? session;

  /// The questions to play through.
  final List<Question> questions;
}

/// One answer-choice button; picks its own colors depending on whether it
/// is selected, correct, and revealed.
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.index,
    required this.selected,
    required this.revealed,
    required this.isCorrectOption,
    required this.onTap,
  });

  /// This tile's answer text.
  final String option;

  /// This tile's position, used to show its letter (A, B, C…).
  final int index;

  /// Whether the student picked this option.
  final bool selected;

  /// Whether answers are currently shown.
  final bool revealed;

  /// Whether this option is the correct answer.
  final bool isCorrectOption;

  /// Called when the student taps this option.
  final VoidCallback onTap;

  /// Draws this option with colors chosen for its current state.
  @override
  Widget build(BuildContext context) {
    // Background color, overwritten below once the tile's state is known.
    Color bg = Colors.white;
    // Border color, overwritten below once the tile's state is known.
    Color border = AppColors.borderDefault;
    // Answer text color, overwritten below once the tile's state is known.
    Color textColor = AppColors.navy;
    // Letter-badge background color, overwritten below once the tile's
    // state is known.
    Color keyBg = AppColors.cardTint;
    // Letter-badge text color, overwritten below once the tile's state is
    // known.
    Color keyInk = AppColors.disabledMuted;
    // Answer text weight, overwritten below once the tile's state is known.
    FontWeight weight = FontWeight.w800;
    // "CORRECT"/"YOURS" label, set only when revealed.
    String? mark;
    // Color of the mark label above.
    Color markColor = AppColors.navy;

    if (revealed) {
      if (isCorrectOption) {
        bg = AppColors.successBackground;
        border = AppColors.success;
        textColor = AppColors.successDark;
        keyBg = AppColors.success;
        keyInk = Colors.white;
        weight = FontWeight.w900;
        mark = 'CORRECT';
        markColor = AppColors.successDark;
      } else if (selected) {
        bg = AppColors.errorBackground;
        border = AppColors.red;
        textColor = AppColors.errorBannerHeading;
        keyBg = AppColors.red;
        keyInk = Colors.white;
        weight = FontWeight.w900;
        mark = 'YOURS';
        markColor = AppColors.errorBannerBody;
      } else {
        textColor = AppColors.placeholder;
      }
    } else if (selected) {
      bg = AppColors.navy;
      border = AppColors.navy;
      textColor = Colors.white;
      keyBg = Colors.white;
      keyInk = AppColors.navy;
      weight = FontWeight.w900;
    }

    return GestureDetector(
      onTap: revealed ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 2),
        ),
        child: Row(
          children: [
            Container(
              width: 29,
              height: 29,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: keyBg, shape: BoxShape.circle),
              child: Text(
                String.fromCharCode(65 + index),
                style: AppTypography.quizOptionKey.copyWith(color: keyInk),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                option,
                style: AppTypography.quizOption(weight, color: textColor),
              ),
            ),
            if (mark != null)
              Text(
                mark,
                style: AppTypography.quizBadge.copyWith(color: markColor),
              ),
          ],
        ),
      ),
    );
  }
}

/// The box shown after a Learning-mode answer: the explanation text and
/// where in the material it came from.
class _ExplanationPanel extends StatelessWidget {
  const _ExplanationPanel({required this.question});

  /// The question whose explanation and source location are shown.
  final Question question;

  /// Draws the explanation text and the source-location strip.
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardTint, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            color: AppColors.surfaceMuted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('EXPLANATION', style: AppTypography.quizPanelLabel()),
                const SizedBox(height: 6),
                Text(question.explanation, style: AppTypography.quizPanelBody),
              ],
            ),
          ),
          Container(
            color: AppColors.navy,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.menu_book_outlined,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FIND IT IN YOUR MATERIAL',
                        style: AppTypography.quizPanelLabel(
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                      const SizedBox(height: 2),
                      DraggableOverflowText(
                        text: question.sourceLocation,
                        style: AppTypography.quizSourceValue,
                        fadeColor: AppColors.navy,
                      ),
                    ],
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

// The leave-confirmation sheet lives in lib/widgets/save_and_leave_sheet.dart,
// shared with Flashcards' equivalent.
