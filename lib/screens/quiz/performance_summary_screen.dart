import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../logic/performance_tier.dart';
import '../../logic/practice_shuffle.dart';
import '../../models/enums.dart';
import '../../models/quiz_session.dart';
import '../../services/quiz_session_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/status_bar_style.dart';
import 'quiz_navigation.dart';
import 'quiz_play_screen.dart';
import 'review_mistakes_screen.dart';

/// Shows correct/wrong counts, a mood message, points earned, and
/// weak-topic actions, in that fixed order; never shows a percentage.
/// Reached two ways: a real completed session (the default constructor —
/// has points, and a Review Mistakes or Practice Now button when that
/// session's mode has mistakes to act on), or a one-off Practice Now
/// result ([PerformanceSummaryScreen.practiceResult] — no points, no
/// session, and only a Done button that leaves this screen).
class PerformanceSummaryScreen extends StatefulWidget {
  /// Builds the screen for a real, completed session.
  const PerformanceSummaryScreen({
    super.key,
    required String this.sessionId,
    required QuizSessionService this.service,
  }) : practiceCorrect = null,
       practiceTotal = null;

  /// Builds the screen for a one-off Practice Now result, scored locally
  /// and never saved.
  const PerformanceSummaryScreen.practiceResult({
    super.key,
    required int correct,
    required int total,
  }) : sessionId = null,
       service = null,
       practiceCorrect = correct,
       practiceTotal = total;

  /// The real session to load, or null for a Practice Now result.
  final String? sessionId;

  /// The service to fetch the session with, or null for a Practice Now
  /// result.
  final QuizSessionService? service;

  /// A Practice Now result's correct count, or null for a real session.
  final int? practiceCorrect;

  /// A Practice Now result's total count, or null for a real session.
  final int? practiceTotal;

  /// Whether this is showing a Practice Now result rather than a real
  /// session.
  bool get isPracticeResult => practiceCorrect != null;

  @override
  State<PerformanceSummaryScreen> createState() =>
      _PerformanceSummaryScreenState();
}

/// Loads and holds this screen's summary data, and drives its actions.
class _PerformanceSummaryScreenState extends State<PerformanceSummaryScreen> {
  /// The summary data being loaded or already loaded.
  late Future<_SummaryData> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = _load();
  }

  /// Loads the summary data: [PerformanceSummaryScreen.practiceCorrect]
  /// and [PerformanceSummaryScreen.practiceTotal] as given for a
  /// Practice Now result, or the real session and its mistakes otherwise.
  Future<_SummaryData> _load() async {
    if (widget.isPracticeResult) {
      return _SummaryData(
        session: null,
        correct: widget.practiceCorrect!,
        total: widget.practiceTotal!,
        mistakes: const [],
      );
    }
    final session = await widget.service!.fetchSession(widget.sessionId!);
    final questions = await widget.service!.fetchQuestions(widget.sessionId!);
    // Each mistake's number is its 1-based position in this *full*,
    // unfiltered list — the question's original position in the session
    // — computed before filtering, so it survives regardless of where the
    // mistake lands in the (much shorter) mistakes list itself.
    final mistakes = <NumberedQuestion>[
      for (var i = 0; i < questions.length; i++)
        if (questions[i].isCorrect != true)
          (question: questions[i], number: i + 1),
    ];
    return _SummaryData(
      session: session,
      correct: session.correctAnswers,
      total: session.numberOfQuestions,
      mistakes: mistakes,
    );
  }

  /// Opens a fresh, unsaved Practice Now round on [data]'s mistakes.
  Future<void> _practiceNow(_SummaryData data) async {
    // asUnanswered() clears each question's stored studentAnswer; without
    // it, QuizPlayScreen's resume/reveal logic would treat every question
    // as already submitted, pre-selecting the old pick and jumping
    // straight to the revealed state with no chance to answer again.
    //
    // shuffleQuestionsForPractice also reorders the questions and each
    // one's own options, so a practice round never looks identical to
    // the original attempt, question-for-question and option-for-option.
    final freshQuestions = shuffleQuestionsForPractice(
      data.mistakes.map((m) => m.question.asUnanswered()).toList(),
    );
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizPlayScreen(
          practiceQuestions: freshQuestions,
          service: widget.service!,
        ),
      ),
    );
  }

  /// Opens the Review Mistakes list for [data]'s mistakes.
  void _reviewMistakes(_SummaryData data) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReviewMistakesScreen(
          mistakes: data.mistakes,
          totalQuestions: data.total,
        ),
      ),
    );
  }

  /// Builds the header, the loading/error/loaded states, and the fixed
  /// bottom action bar.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          top: false,
          child: FutureBuilder<_SummaryData>(
            future: _dataFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (!snapshot.hasData) {
                return Center(
                  child: Text(
                    "Couldn't load your results.",
                    style: AppTypography.quizEmptyTitle,
                  ),
                );
              }
              final data = snapshot.data!;
              final tier = performanceTierFor(
                numerator: data.correct,
                denominator: data.total,
              );
              final wrong = data.total - data.correct;

              return Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: const BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(30),
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Column(
                        children: [
                          Text(
                            'Performance Summary',
                            style: AppTypography.quizSummaryTitle,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.isPracticeResult
                                ? 'PRACTICE ROUND'
                                : '${data.session!.mode == Mode.exam ? 'EXAM' : 'LEARNING'} MODE · ${data.total} QUESTIONS',
                            style: AppTypography.quizHeaderMeta,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 30, 22, 12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _CountCard(
                                  icon: Icons.check,
                                  iconBg: AppColors.successBackgroundStrong,
                                  iconColor: AppColors.success,
                                  count: data.correct,
                                  countColor: AppColors.success,
                                  label: 'CORRECT',
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _CountCard(
                                  icon: Icons.close,
                                  iconBg: AppColors.errorBannerBackground,
                                  iconColor: AppColors.red,
                                  count: wrong,
                                  countColor: AppColors.red,
                                  label: 'WRONG',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          _MoodBanner(tier: tier),
                          if (!widget.isPracticeResult) ...[
                            const SizedBox(height: 18),
                            _PointsStrip(points: data.session!.earnedPoints),
                          ],
                        ],
                      ),
                    ),
                  ),
                  // Kept outside the scrollable content above, so the
                  // actions stay anchored to the screen's actual bottom
                  // no matter how little content there is above them.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 26),
                    child: Column(children: _buildActions(data)),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Builds the action buttons: just Done for a Practice Now result, or
  /// a Review Mistakes/Practice Now button (when that mode has mistakes)
  /// followed by Back to sessions for a real session.
  List<Widget> _buildActions(_SummaryData data) {
    final actions = <Widget>[];
    if (widget.isPracticeResult) {
      actions.add(
        AppButton(
          label: 'Done',
          variant: AppButtonVariant.accent,
          height: 56,
          borderRadius: 16,
          shadowColor: AppColors.navy.withValues(alpha: 0.10),
          // A plain pop, not popToQuizSessions: this screen always sits
          // directly on top of the original session's own summary (see
          // `QuizPlayScreen._finish`'s practice branch), so popping lands
          // exactly there with its stored score and points unchanged.
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      );
      return actions;
    }

    final mode = data.session!.mode;
    if (mode == Mode.exam && data.mistakes.isNotEmpty) {
      actions.add(
        AppButton(
          label: 'Review mistakes',
          height: 56,
          borderRadius: 16,
          shadowColor: AppColors.navy.withValues(alpha: 0.10),
          onPressed: () => _reviewMistakes(data),
        ),
      );
      actions.add(const SizedBox(height: 11));
    }
    if (mode == Mode.learning && data.mistakes.isNotEmpty) {
      actions.add(
        AppButton(
          label: 'Practice Now',
          height: 56,
          borderRadius: 16,
          shadowColor: AppColors.navy.withValues(alpha: 0.10),
          onPressed: () => _practiceNow(data),
        ),
      );
      actions.add(const SizedBox(height: 11));
    }
    actions.add(
      AppButton(
        label: 'Back to sessions',
        variant: AppButtonVariant.accent,
        height: 56,
        borderRadius: 16,
        shadowColor: AppColors.navy.withValues(alpha: 0.10),
        onPressed: () => popToQuizSessions(context),
      ),
    );
    return actions;
  }
}

/// The loaded data this screen needs: the real session (null for a
/// Practice Now result), the correct/total counts, and the mistakes.
class _SummaryData {
  /// Builds the loaded data.
  _SummaryData({
    required this.session,
    required this.correct,
    required this.total,
    required this.mistakes,
  });

  /// The real session, or null for a Practice Now result.
  final QuizSession? session;

  /// How many questions were answered correctly.
  final int correct;

  /// How many questions there were in total.
  final int total;

  /// The wrong answers, each paired with its position in the full
  /// question list.
  final List<NumberedQuestion> mistakes;
}

/// One count tile (CORRECT or WRONG).
class _CountCard extends StatelessWidget {
  /// Builds the tile showing [count].
  const _CountCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.count,
    required this.countColor,
    required this.label,
  });

  /// The tile's icon.
  final IconData icon;

  /// The icon's circular background color.
  final Color iconBg;

  /// The icon's color.
  final Color iconColor;

  /// The number to show.
  final int count;

  /// The number's text color.
  final Color countColor;

  /// The tile's label text.
  final String label;

  /// Builds the icon, the count, and the label.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.cardTint, width: 2),
      ),
      child: Column(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: iconColor),
          ),
          const SizedBox(height: 9),
          Text('$count', style: AppTypography.quizResultCount(countColor)),
          const SizedBox(height: 2),
          Text(label, style: AppTypography.quizResultCountLabel),
        ],
      ),
    );
  }
}

/// The tier message banner, colored and iconed by [tier].
class _MoodBanner extends StatelessWidget {
  /// Builds the banner for [tier].
  const _MoodBanner({required this.tier});

  /// The performance tier to show.
  final PerformanceTier tier;

  /// Builds the icon and the tier message, colored per [tier].
  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color ink;
    final IconData icon;
    switch (tier) {
      case PerformanceTier.excellent:
        bg = AppColors.successBackgroundStrong;
        ink = AppColors.successDark;
        icon = Icons.emoji_events_outlined;
        break;
      case PerformanceTier.nice:
        bg = AppColors.cardTint;
        ink = AppColors.navy;
        icon = Icons.star_outline;
        break;
      case PerformanceTier.needsWork:
        bg = AppColors.errorBannerBackground;
        ink = AppColors.errorBannerBody;
        icon = Icons.trending_up;
        break;
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: ink),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              performanceTierMessage(tier),
              style: AppTypography.quizResultLine(ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// The points-earned strip, hidden for a Practice Now result.
class _PointsStrip extends StatelessWidget {
  /// Builds the strip showing [points].
  const _PointsStrip({required this.points});

  /// The points earned for this session.
  final int points;

  /// Builds the label and the points value.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: AppColors.warningBackground,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Points earned', style: AppTypography.quizPointsLabel),
          Text('+$points', style: AppTypography.quizPointsValue),
        ],
      ),
    );
  }
}
