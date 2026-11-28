import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../logic/session_stacking.dart';
import '../../models/enums.dart';
import '../../models/quiz_session.dart';
import '../../models/session.dart';
import '../../services/courses_service.dart' show CoursesFailure;
import '../../services/quiz_generation_service.dart' show GenerationFailure;
import '../../services/quiz_session_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_button.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/dashed_border.dart';
import '../../widgets/generation_loading_overlay.dart';
import '../../widgets/retake_label_pill.dart';
import '../../widgets/scrollable_title_pill.dart';
import '../../widgets/session_stack_card.dart';
import '../../widgets/session_stack_focus_view.dart';
import '../../widgets/status_bar_style.dart';
import 'quiz_navigation.dart';
import 'quiz_play_screen.dart';
import 'quiz_setup_screen.dart';
import 'performance_summary_screen.dart';
import 'widgets/quiz_icon_button.dart';

/// Extra horizontal inset added around the card's button area (Resume, or
/// the Results/Retake row) on top of the card's own 15dp content padding —
/// placing the buttons at 15 + _kButtonSideInset dp from the card's left/
/// right edges, narrower than the card's full content width. Matches
/// `flashcard_sessions_screen.dart`'s identical constant — keep both in
/// sync.
const _kButtonSideInset = 9.0;

/// Height of the button area's AppButton(s) — Resume, or Results/Retake.
/// Matches `flashcard_sessions_screen.dart`'s identical constant — keep
/// both in sync.
const _kButtonHeight = 46.0;

/// Returns [session]'s material titles, comma-joined, or "Material
/// removed" if at least one no longer exists, or null if
/// [materialTitles] itself is null (the course's materials failed to
/// load, so the caller shows no label at all rather than guessing).
/// Shared by [_SessionCard] and the focus view's header subtitle. Uses
/// the same `sessionHasDeletedMaterial` check `QuizSessionService
/// .retakeSession` uses, so this label and Retake always agree.
String? materialsLabelFor(
  QuizSession session,
  Map<String, String>? materialTitles,
) {
  if (materialTitles == null) return null;
  if (sessionHasDeletedMaterial(
    session.materialIds,
    materialTitles.keys.toSet(),
  )) {
    return 'Material removed';
  }
  final titles = session.materialIds
      .map((id) => materialTitles[id])
      .whereType<String>()
      .toList();
  return titles.join(', ');
}

/// Lists every quiz session for one course, split into "IN PROGRESS" and
/// "COMPLETED" sections. Opened from `course_detail_screen.dart` and
/// `home_screen.dart`. [service] is required, with no default, so each
/// caller must decide which one to pass rather than silently getting a
/// real Firebase-backed one.
class QuizSessionsScreen extends StatefulWidget {
  /// Builds the screen for one course's sessions.
  const QuizSessionsScreen({
    super.key,
    required this.courseId,
    required this.courseName,
    required this.service,
    this.onBackToCourse,
  });

  /// The course whose sessions are listed.
  final String courseId;

  /// The course's display name, passed through to the Setup screen.
  final String courseName;

  /// Called when the back button is tapped, or null to just pop.
  final VoidCallback? onBackToCourse;

  /// The service used for every Firestore and generation call.
  final QuizSessionService service;

  @override
  State<QuizSessionsScreen> createState() => _QuizSessionsScreenState();
}

/// Holds [QuizSessionsScreen]'s loaded sessions, in-flight retakes, and
/// which stack's focus view is open.
class _QuizSessionsScreenState extends State<QuizSessionsScreen>
    with RouteAware {
  /// The course's sessions, fetched once and reassigned by [_reload].
  late Future<List<QuizSession>> _sessionsFuture;

  /// A materialId-to-title lookup of the course's current materials, for
  /// the materials badge on each card. Fetched once, best-effort; null
  /// means the fetch itself failed, not "no materials" — see
  /// [_loadMaterialTitles] and [materialsLabelFor].
  late Future<Map<String, String>?> _materialTitlesFuture;

  /// Sessions whose retake is currently in flight. Tracked per session
  /// rather than as one screen-wide flag, so retaking one session does
  /// not disable every other row's button while the generation service
  /// call (up to 120s) is in flight.
  final Set<String> _retakingSessionIds = {};

  /// The session currently being retaken, kept only to build the
  /// full-screen loading overlay's fixed line from its settings. Set the
  /// moment a retake starts, cleared once it finishes or fails.
  QuizSession? _retakingSource;

  /// The open stack's key (see [_keyFor]), or null if no stack's focus
  /// view is open. Identifies a stack by section and root session ID
  /// rather than by holding the `SessionStack` object itself, since a
  /// fresh one is rebuilt from the latest data on every build. This lets
  /// the focus view keep tracking the same group across reloads, and
  /// lets build() detect when the group has shrunk to a single attempt
  /// (see [_confirmDelete]) and close it automatically.
  String? _openStackKey;

  /// Returns the key identifying [group]'s stack, for [_openStackKey].
  String _keyFor(SessionStack<QuizSession> group) =>
      '${group.isCompleted}:${group.top.rootSessionId}';

  /// Opens [group]'s focus view.
  void _openStack(SessionStack<QuizSession> group) {
    setState(() => _openStackKey = _keyFor(group));
  }

  /// Closes whichever stack's focus view is open, if any.
  void _closeStack() {
    if (_openStackKey == null) return;
    setState(() => _openStackKey = null);
  }

  @override
  void initState() {
    super.initState();
    _sessionsFuture = widget.service.fetchSessions(widget.courseId);
    _materialTitlesFuture = _loadMaterialTitles();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      quizSessionsRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    quizSessionsRouteObserver.unsubscribe(this);
    super.dispose();
  }

  /// RouteAware: fires when a route pushed above this one is popped and
  /// this screen becomes visible again. See `quiz_navigation.dart` for
  /// why this, not a `.then()` on the original push, is what reliably
  /// reloads at the right time.
  @override
  void didPopNext() => _reload();

  /// Fetches the course's current materials as a materialId-to-title
  /// map. Best-effort: a failure here would otherwise go unhandled,
  /// since this Future's only consumer (build, below) is nested inside
  /// `_sessionsFuture`'s own FutureBuilder and never builds at all on
  /// its error or empty branches. Returns null on failure, not an empty
  /// map, since [materialsLabelFor] treats those two cases differently.
  Future<Map<String, String>?> _loadMaterialTitles() async {
    try {
      final materials = await widget.service.fetchMaterials(widget.courseId);
      return {for (final m in materials) m.materialId: m.title};
    } catch (_) {
      return null;
    }
  }

  /// Re-fetches the sessions and the material titles, for the error
  /// state's Retry button and for a route-aware reload.
  void _reload() {
    if (!mounted) return;
    setState(() {
      _sessionsFuture = widget.service.fetchSessions(widget.courseId);
      _materialTitlesFuture = _loadMaterialTitles();
    });
  }

  /// Opens the delete confirmation for [session], deleting it on
  /// confirm. When [closeFocusIfGroupShrinks] is true (deleting from
  /// inside an open focus view), re-checks that group after the delete
  /// and closes the focus view if it is down to a single attempt.
  Future<void> _confirmDelete(
    QuizSession session, {
    bool closeFocusIfGroupShrinks = false,
  }) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this session?',
      message: "You will lose your progress. This can't be undone.",
      confirmLabel: 'Delete session',
    );
    if (!confirmed) return;
    await widget.service.deleteSession(session.sessionId);

    if (!closeFocusIfGroupShrinks || _openStackKey == null) {
      _reload();
      return;
    }
    final fresh = await widget.service.fetchSessions(widget.courseId);
    if (!mounted) return;
    final stillStack = groupQuizSessions(fresh)
        .any((e) => _keyFor(e.group) == _openStackKey && e.group.isStack);
    setState(() {
      _sessionsFuture = Future.value(fresh);
      _materialTitlesFuture = _loadMaterialTitles();
      if (!stillStack) _openStackKey = null;
    });
  }

  /// Opens the Setup screen to start a fresh generation.
  void _openSetup() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizSetupScreen(
          courseId: widget.courseId,
          courseName: widget.courseName,
          service: widget.service,
        ),
      ),
    );
  }

  /// Opens [session] in the Play screen at its saved position.
  void _resume(QuizSession session) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizPlayScreen(
          sessionId: session.sessionId,
          service: widget.service,
        ),
      ),
    );
  }

  /// Opens the Performance Summary for a completed [session]. No
  /// explicit reload-on-return here: `didPopNext` above already covers
  /// every way back to this screen, so this is a plain fire-and-forget
  /// push.
  void _viewSummary(QuizSession session) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PerformanceSummaryScreen(
          sessionId: session.sessionId,
          service: widget.service,
        ),
      ),
    );
  }

  /// Generates a new session from [session]'s own settings. Opens an
  /// Exam retake as an in-memory draft to play, or reloads and resumes a
  /// Learning retake that is already saved. Shows a snackbar for a note
  /// or shortfall from generation, or an error snackbar on failure.
  Future<void> _retake(QuizSession session) async {
    // Already retaking this session: ignore a second tap instead of
    // starting a duplicate retake.
    if (_retakingSessionIds.contains(session.sessionId)) return;
    setState(() {
      _retakingSessionIds.add(session.sessionId);
      _retakingSource = session;
    });

    try {
      final result = await widget.service.retakeSession(session.sessionId);
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });

      // Shows the generation service's own note, or a generated shortfall
      // message when fewer questions came back than requested and no
      // note was sent.
      final message =
          result.note ??
          (result.gotFewerThanRequested
              ? 'Generated ${result.session.numberOfQuestions} of '
                    '${result.requestedCount} requested.'
              : null);
      if (message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }

      if (result.session.mode == Mode.exam) {
        // `QuizSessionService.retakeSession` writes nothing to Firestore
        // for an Exam retake, so there is nothing to reload here; the
        // stored session is still the previous completed attempt until
        // this retake's own final Submit. Plays from the in-memory
        // draft, same as a brand-new Exam session.
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => QuizPlayScreen.examDraft(
              session: result.session,
              questions: result.questions,
              service: widget.service,
            ),
          ),
        );
        return;
      }
      _reload();
      _resume(result.session);
    } on NoQuestionsGeneratedException catch (e) {
      // The material could not support any questions.
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.note ?? kQuizNoItemsMessage)),
      );
    } on SessionMaterialDeletedException {
      // One of this session's materials no longer exists.
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(kQuizMaterialDeletedMessage)),
      );
    } on CoursesFailure catch (e) {
      // A specific, already student-facing message from the service.
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } on GenerationFailure catch (e) {
      // The generation service could not be reached, or failed in some
      // other way.
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.isUnreachable ? kNetworkFailureMessage : kGenericFailureMessage,
          ),
        ),
      );
    } catch (_) {
      // Any other failure.
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(kGenericFailureMessage)),
      );
    }
  }

  /// Builds the header/list/Start-new-quiz body, the open stack's focus
  /// view if any, and the retake loading overlay if a retake is in
  /// flight.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: PopScope(
        // Closes the open focus view on back instead of leaving the
        // screen, while one is open.
        canPop: _openStackKey == null,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          _closeStack();
        },
        child: Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            top: false,
            child: Stack(
              children: [
                _buildBody(),
                _buildFocusViewIfOpen(context),
                if (_retakingSource != null)
                  GenerationLoadingOverlay(
                    config: kQuizRetakeLoadingConfig,
                    fixedLine: buildGenerationFixedLine(
                      count: _retakingSource!.numberOfQuestions,
                      noun: 'questions',
                      difficulties: _retakingSource!.difficultyLevels.toSet(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Resolves the currently-open stack, if any, from the latest loaded
  /// sessions and renders its `SessionStackFocusView`. Renders nothing
  /// when no stack is open, or when [_openStackKey] no longer matches a
  /// real stack.
  Widget _buildFocusViewIfOpen(BuildContext context) {
    if (_openStackKey == null) return const SizedBox.shrink();
    return FutureBuilder<List<QuizSession>>(
      future: _sessionsFuture,
      builder: (context, snapshot) {
        final sessions = snapshot.data ?? const <QuizSession>[];
        if (sessions.isEmpty) return const SizedBox.shrink();
        final entries = groupQuizSessions(sessions);
        SessionStack<QuizSession>? openGroup;
        for (final entry in entries) {
          if (_keyFor(entry.group) == _openStackKey && entry.group.isStack) {
            openGroup = entry.group;
            break;
          }
        }
        if (openGroup == null) return const SizedBox.shrink();
        final group = openGroup;
        return FutureBuilder<Map<String, String>?>(
          future: _materialTitlesFuture,
          builder: (context, materialsSnapshot) {
            final materialTitles = materialsSnapshot.data;
            return SessionStackFocusView(
              title:
                  '${group.sessions.length} attempts · '
                  '${group.isCompleted ? 'Completed' : 'In progress'}',
              // No label at all while materials haven't loaded or failed
              // to load — never a wrong "Material removed".
              subtitle: materialsLabelFor(group.top, materialTitles) ?? '',
              itemCount: group.sessions.length,
              itemBuilder: (context, index) {
                final session = group.sessions[index];
                return _SessionCard(
                  session: session,
                  sessionsInList: sessions,
                  service: widget.service,
                  materialTitles: materialTitles,
                  onAct: session.isSessionCompleted
                      ? () => _viewSummary(session)
                      : () => _resume(session),
                  onRetake: session.isSessionCompleted
                      ? () => _retake(session)
                      : null,
                  onDelete: () =>
                      _confirmDelete(session, closeFocusIfGroupShrinks: true),
                  isRetaking: _retakingSessionIds.contains(session.sessionId),
                );
              },
              onClose: _closeStack,
              reducedMotion: MediaQuery.of(context).disableAnimations,
            );
          },
        );
      },
    );
  }

  /// Builds the header with the back button and live session count, the
  /// sessions list (or its loading/empty/error state), and the Start
  /// new quiz button.
  Widget _buildBody() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
          decoration: const BoxDecoration(
            color: AppColors.navy,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
          ),
          child: SafeArea(
            bottom: false,
            child: Row(
              children: [
                QuizIconButton(
                  icon: Icons.arrow_back,
                  semanticLabel: 'Back to course',
                  onTap:
                      widget.onBackToCourse ??
                      () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    'Quiz sessions',
                    style: AppTypography.quizHeaderTitle,
                  ),
                ),
                FutureBuilder<List<QuizSession>>(
                  future: _sessionsFuture,
                  builder: (context, snapshot) {
                    final count = snapshot.data?.length;
                    return Text(
                      count == null
                          ? ''
                          : (count == 1 ? '1 session' : '$count sessions'),
                      style: AppTypography.quizHeaderMeta,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<QuizSession>>(
            future: _sessionsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _ErrorState(onRetry: _reload);
              }
              final sessions = snapshot.data ?? const [];
              if (sessions.isEmpty) {
                return const _EmptyState();
              }
              final entries = groupQuizSessions(sessions);
              return FutureBuilder<Map<String, String>?>(
                future: _materialTitlesFuture,
                builder: (context, materialsSnapshot) {
                  final materialTitles = materialsSnapshot.data;
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final group = entry.group;
                      final top = group.top;
                      final topCard = _SessionCard(
                        session: top,
                        sessionsInList: sessions,
                        service: widget.service,
                        materialTitles: materialTitles,
                        onAct: top.isSessionCompleted
                            ? () => _viewSummary(top)
                            : () => _resume(top),
                        onRetake: top.isSessionCompleted
                            ? () => _retake(top)
                            : null,
                        onDelete: () => _confirmDelete(top),
                        isRetaking: _retakingSessionIds.contains(top.sessionId),
                        isStackTop: group.isStack,
                      );
                      final card = group.isStack
                          ? SessionStackCard(
                              stackSize: group.sessions.length,
                              cardBuilder: (_) => topCard,
                              onOpenStack: () => _openStack(group),
                            )
                          : topCard;
                      if (!entry.showHeader) return card;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 14, bottom: 2),
                            child: Row(
                              children: [
                                Text(
                                  entry.headerLabel,
                                  style: AppTypography.quizEyebrow,
                                ),
                                const SizedBox(width: 9),
                                const Expanded(
                                  child: Divider(
                                    color: AppColors.cardTint,
                                    height: 2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          card,
                        ],
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 26),
          color: Colors.white,
          child: AppButton(
            label: 'Start new quiz',
            variant: AppButtonVariant.accent,
            height: 56,
            borderRadius: 18,
            shadowColor: AppColors.navy.withValues(alpha: 0.10),
            onPressed: _openSetup,
          ),
        ),
      ],
    );
  }
}

/// Shown when the course has no quiz sessions yet.
class _EmptyState extends StatelessWidget {
  /// Builds the empty state.
  const _EmptyState();

  /// Builds the icon, heading, and explanatory text.
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: DashedRoundedBorder(
          borderRadius: 26,
          color: AppColors.borderLight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 34),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.cardTint,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(
                    Icons.auto_awesome,
                    color: AppColors.navy,
                    size: 34,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'No sessions yet',
                  style: AppTypography.quizEmptyTitle,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 230),
                  child: Text(
                    'Generate a quiz from a lecture and it lands here — half-finished or done, you can always come back to it.',
                    style: AppTypography.quizEmptyBody,
                    textAlign: TextAlign.center,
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

/// Shown when the sessions fetch errors, instead of silently falling
/// back to the empty state.
class _ErrorState extends StatelessWidget {
  /// Builds the error state, calling [onRetry] on Retry.
  const _ErrorState({required this.onRetry});

  /// Called when Retry is tapped.
  final VoidCallback onRetry;

  /// Builds the message and the Retry button.
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Couldn't load your quiz sessions.",
              style: AppTypography.quizEmptyTitle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Retry',
              onPressed: onRetry,
              height: 48,
              shadowColor: AppColors.navy.withValues(alpha: 0.10),
            ),
          ],
        ),
      ),
    );
  }
}

/// One session's card: material pill, mode/status, result detail, and
/// (unless [isStackTop]) its action buttons and delete button.
class _SessionCard extends StatelessWidget {
  /// Builds the card for [session].
  const _SessionCard({
    required this.session,
    required this.sessionsInList,
    required this.service,
    required this.materialTitles,
    required this.onAct,
    required this.onRetake,
    required this.onDelete,
    this.isRetaking = false,
    this.isStackTop = false,
  });

  /// The session this card represents.
  final QuizSession session;

  /// Every session currently loaded for this course, used to decide
  /// whether [session] actually has a retake, via `sessionCardRetakeLabel`.
  final List<QuizSession> sessionsInList;

  /// The service used to count answered questions for an in-progress
  /// session's detail line.
  final QuizSessionService service;

  /// A materialId-to-title lookup for the materials badge, or null when
  /// the course's materials failed to load; see [materialsLabelFor].
  final Map<String, String>? materialTitles;

  /// Called when Resume or Results is tapped.
  final VoidCallback onAct;

  /// Called when Retake is tapped, or null to hide that button.
  final VoidCallback? onRetake;

  /// Called when the delete chip is tapped.
  final VoidCallback onDelete;

  /// True while a generation service call for this session's Retake is
  /// in flight: disables the button, shows a spinner, and prevents a
  /// second tap from starting another retake.
  final bool isRetaking;

  /// True when this card is rendered as a collapsed stack's top card
  /// (inside a `SessionStackCard`) rather than standalone or inside the
  /// focus view. It then shows neither its action buttons nor its delete
  /// button, since tapping it opens the stack instead; every attempt
  /// gets its own full card once the stack is open.
  final bool isStackTop;

  /// Builds the card's side strip, material pill, mode/status, result
  /// detail, and (unless [isStackTop]) its action buttons and delete
  /// button.
  @override
  Widget build(BuildContext context) {
    final complete = session.isSessionCompleted;
    final hue = complete ? AppColors.success : AppColors.red;
    // A completed session shows only its total question count; an
    // in-progress one shows how many of that total have been answered,
    // via the FutureBuilder below.
    final detail = complete ? '${session.numberOfQuestions} questions' : null;
    final label = sessionCardRetakeLabel(session, sessionsInList);
    final materialsLabel = materialsLabelFor(session, materialTitles);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.cardTint, width: 2),
        boxShadow: const [
          BoxShadow(color: Color(0x140B0F5B), offset: Offset(0, 3)),
        ],
      ),
      // IntrinsicHeight: the left colored strip needs to stretch to match
      // the content's height, but CrossAxisAlignment.stretch alone needs a
      // bounded height to stretch against — this Row sits in a scrolling
      // list with no such bound, which throws "BoxConstraints forces an
      // infinite height" without it.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 7,
              decoration: BoxDecoration(
                color: hue,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(22),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(15, 15, 15, 19),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (materialsLabel != null) ...[
                      ScrollableTitlePill(
                        text: materialsLabel,
                        style: AppTypography.helper.copyWith(
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Wrap, not a plain Row, so a long retake
                              // label plus the mode and status still
                              // fits on narrow widths.
                              Wrap(
                                spacing: 7,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  // "Original"/"Retake N", shown only
                                  // when this session actually has a
                                  // retake relationship; see
                                  // `sessionCardRetakeLabel`.
                                  if (label != null) RetakeLabelPill(label),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.cardTint,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      session.mode == Mode.learning
                                          ? 'LEARNING'
                                          : 'EXAM',
                                      style: AppTypography.quizBadge,
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color: hue,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        complete ? 'Completed' : 'In progress',
                                        style: AppTypography.quizStatus
                                            .copyWith(color: hue),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              if (detail != null)
                                Text(detail, style: AppTypography.quizCardTitle)
                              else
                                FutureBuilder<int>(
                                  future: service.countAnsweredQuestions(
                                    session.sessionId,
                                  ),
                                  builder: (context, snapshot) {
                                    final answered = snapshot.data;
                                    return Text(
                                      answered == null
                                          ? '… of ${session.numberOfQuestions} answered'
                                          : '$answered of ${session.numberOfQuestions} answered',
                                      style: AppTypography.quizCardTitle,
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                        if (!isStackTop)
                          GestureDetector(
                            onTap: onDelete,
                            child: Container(
                              width: 32,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.errorBannerBackground,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.delete_outline,
                                size: 16,
                                color: AppColors.red,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (!isStackTop) ...[
                      const SizedBox(height: 12),
                      // Narrower than the content above: extra
                      // _kButtonSideInset on each side on top of the
                      // card's own 15dp content padding.
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: _kButtonSideInset,
                        ),
                        child: complete
                            // A completed session shows Results and
                            // Retake side by side.
                            ? Row(
                                children: [
                                  Expanded(
                                    child: AppButton(
                                      label: 'Results',
                                      onPressed: onAct,
                                      height: _kButtonHeight,
                                      borderRadius: 12,
                                      fontSize: 13,
                                      shadowColor: AppColors.navy.withValues(
                                        alpha: 0.10,
                                      ),
                                    ),
                                  ),
                                  if (onRetake != null) ...[
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: AppButton(
                                        label: 'Retake',
                                        variant: AppButtonVariant.outlinedBrand,
                                        onPressed: isRetaking ? null : onRetake,
                                        height: _kButtonHeight,
                                        borderRadius: 12,
                                        fontSize: 13,
                                        shadowColor: AppColors.navy.withValues(
                                          alpha: 0.10,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              )
                            // An in-progress session shows just Resume,
                            // same size as the completed row's buttons.
                            : AppButton(
                                label:
                                    'Resume at question ${session.currentQuestionIndex + 1}',
                                onPressed: onAct,
                                height: _kButtonHeight,
                                borderRadius: 12,
                                fontSize: 13,
                                shadowColor: AppColors.navy.withValues(
                                  alpha: 0.10,
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
