import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../logic/session_stacking.dart';
import '../../../models/flashcard_session.dart';
import '../../../models/session.dart';
import '../../../services/flashcard_generation_service.dart'
    show
        SessionMaterialDeletedException,
        WorkerUnreachableException,
        sessionHasDeletedMaterial;
import '../../../services/flashcard_session_service.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/error_messages.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/dashed_border.dart';
import '../../../widgets/generation_loading_overlay.dart';
import '../../../widgets/retake_label_pill.dart';
import '../../../widgets/scrollable_title_pill.dart';
import '../../../widgets/session_stack_card.dart';
import '../../../widgets/session_stack_focus_view.dart';
import '../../../widgets/status_bar_style.dart';
import '../widgets/delete_session_dialog.dart';
import '../widgets/header_circle_button.dart';
import 'flashcard_flip_deck_screen.dart';
import 'flashcard_performance_summary_screen.dart';
import 'flashcard_setup_screen.dart';

/// The divider line beside each section label. Local to this screen.
const _kSectionDividerColor = Color(0xFFE6E9F7);

/// The empty state's dashed border color. Same value as
/// `AppColors.textOnDisabled`.
const _kEmptyStateDashColor = Color(0xFFC9CEE8);

/// Extra horizontal inset added around the card's button area (Resume, or
/// the Results/Retake row) on top of the card's own 15dp content padding —
/// placing the buttons at 15 + _kButtonSideInset dp from the card's left/
/// right edges, narrower than the card's full content width. Matches
/// `quiz_sessions_screen.dart`'s identical constant — keep both in sync.
const _kButtonSideInset = 9.0;

/// Height of the buttons in the card's button area (Resume, or
/// Results/Retake). Matches `quiz_sessions_screen.dart`'s identical
/// constant; keep both in sync.
const _kButtonHeight = 46.0;

/// Returns [session]'s material titles, comma-joined, or "Material
/// removed" if one of its materialIds is no longer in
/// [currentMaterialTitles]. Falls back to the stored titles when
/// [currentMaterialTitles] is null (the materials failed to load, so
/// there is nothing to check against). Uses the same
/// `sessionHasDeletedMaterial` check as the generation service's retake
/// path, so this label and Retake always agree. Shared by the session
/// card and the focus view's subtitle.
String flashcardMaterialsLabelFor(
  FlashcardSession session,
  Map<String, String>? currentMaterialTitles,
) {
  if (currentMaterialTitles != null &&
      sessionHasDeletedMaterial(
        session.materialIds,
        currentMaterialTitles.keys.toSet(),
      )) {
    return 'Material removed';
  }
  return session.materialTitles.join(', ');
}

/// Lists every flashcard session for one course, split into "IN
/// PROGRESS" and "COMPLETED" sections. Opened from
/// `course_detail_screen.dart` and `home_screen.dart`.
class FlashcardSessionsScreen extends StatefulWidget {
  /// Builds the screen for one course's sessions.
  const FlashcardSessionsScreen({
    super.key,
    required this.uid,
    required this.courseId,
    required this.email,
    this.service,
  });

  /// The signed-in student's ID.
  final String uid;

  /// The course whose sessions are listed.
  final String courseId;

  /// The signed-in student's email.
  final String email;

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final FlashcardSessionService? service;

  @override
  State<FlashcardSessionsScreen> createState() =>
      _FlashcardSessionsScreenState();
}

/// Holds [FlashcardSessionsScreen]'s session stream, in-flight retakes,
/// and which stack's focus view is open.
class _FlashcardSessionsScreenState extends State<FlashcardSessionsScreen> {
  /// The service actually used, resolved once.
  late final FlashcardSessionService _service =
      widget.service ??
      FlashcardSessionService(uid: widget.uid, courseId: widget.courseId);

  /// The sessions stream, created once and reused on every build. A new
  /// `Stream` has no `==`, so creating it inside `build` would make
  /// `StreamBuilder` resubscribe and flash its "no data yet" state on
  /// every `setState`. Only `_retry()` reassigns it.
  late Stream<List<FlashcardSession>> _sessionsStream = _service
      .watchSessions();

  /// A materialId-to-title lookup of the course's current materials, for
  /// the deleted-material check in [flashcardMaterialsLabelFor]. Fetched
  /// once, best-effort; null means the fetch itself failed.
  late Future<Map<String, String>?> _materialTitlesFuture =
      _loadMaterialTitles();

  /// Fetches the course's current materials as a materialId-to-title map,
  /// or null if the fetch fails.
  Future<Map<String, String>?> _loadMaterialTitles() async {
    try {
      final materials = await _service.fetchMaterials();
      return {for (final m in materials) m.materialId: m.title};
    } catch (_) {
      return null;
    }
  }

  /// Re-fetches the sessions stream and the material titles, for the
  /// error state's Retry button.
  void _retry() => setState(() {
    _sessionsStream = _service.watchSessions();
    _materialTitlesFuture = _loadMaterialTitles();
  });

  /// Sessions whose retake is currently in flight. Tracked per session
  /// rather than as one screen-wide flag, so retaking one session does
  /// not disable every other row's button while the generation service
  /// call (up to 120s) is in flight.
  final Set<String> _retakingSessionIds = {};

  /// The session currently being retaken, kept only to build the
  /// full-screen loading overlay's fixed line from its settings. Set the
  /// moment a retake starts, cleared once it finishes or fails.
  FlashcardSession? _retakingSource;

  /// The open stack's key (see [_keyFor]), or null if no stack's focus
  /// view is open. Identifies a stack by section and root session ID
  /// rather than by holding the `SessionStack` object itself, since a
  /// fresh one is rebuilt from the live stream's latest snapshot on every
  /// build. A delete that shrinks a group to one attempt is picked up
  /// automatically on the next stream snapshot; build() only needs to
  /// notice the key no longer resolves to a real stack and clear it.
  String? _openStackKey;

  /// Returns the key identifying [group]'s stack, for [_openStackKey].
  String _keyFor(SessionStack<FlashcardSession> group) =>
      '${group.isCompleted}:${group.top.rootSessionId}';

  /// Opens [group]'s focus view.
  void _openStack(SessionStack<FlashcardSession> group) {
    setState(() => _openStackKey = _keyFor(group));
  }

  /// Closes whichever stack's focus view is open, if any.
  void _closeStack() {
    if (_openStackKey == null) return;
    setState(() => _openStackKey = null);
  }

  /// Opens the Setup screen to start a fresh generation.
  void _openSetup() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FlashcardSetupScreen(
          uid: widget.uid,
          courseId: widget.courseId,
          email: widget.email,
          service: _service,
        ),
      ),
    );
  }

  /// Fetches [session]'s cards and opens the Flip Deck at its saved
  /// position.
  Future<void> _resume(FlashcardSession session) async {
    final flashcards = await _service.fetchFlashcards(session.sessionId);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FlashcardFlipDeckScreen(
          uid: widget.uid,
          courseId: widget.courseId,
          sessionId: session.sessionId,
          initialFlashcards: flashcards,
          initialIndex: session.currentFlashcardIndex,
          initialKnownCount: session.knownCount,
          initialNeedsReviewCount: session.needsReviewCount,
          service: _service,
        ),
      ),
    );
  }

  /// Opens the Performance Summary for a completed [session].
  void _viewSummary(FlashcardSession session) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FlashcardPerformanceSummaryScreen(
          uid: widget.uid,
          courseId: widget.courseId,
          sessionId: session.sessionId,
          knownCount: session.knownCount,
          needsReviewCount: session.needsReviewCount,
          earnedPoints: session.earnedPoints,
          service: _service,
        ),
      ),
    );
  }

  /// Generates a new session from [session]'s own settings and opens it
  /// in the Flip Deck. Shows a snackbar for a note or shortfall from
  /// generation, or an error snackbar on failure.
  Future<void> _retake(FlashcardSession session) async {
    // Already retaking this session: ignore a second tap instead of
    // starting a duplicate retake.
    if (_retakingSessionIds.contains(session.sessionId)) return;
    setState(() {
      _retakingSessionIds.add(session.sessionId);
      _retakingSource = session;
    });

    try {
      // Retake creates a brand-new session rather than overwriting this
      // one; outcome.newSessionId is the one to actually open.
      final outcome = await _service.retake(
        sessionId: session.sessionId,
        materialIds: session.materialIds,
        difficulties: session.difficultyLevels,
        count: session.numberOfFlashcards,
        customPrompt: session.customPrompt,
      );
      final flashcards = await _service.fetchFlashcards(outcome.newSessionId);
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });

      // Shows the generation service's own note, or a generated shortfall
      // message when fewer cards came back than requested and no note
      // was sent.
      final shortfall = outcome.actualCount < outcome.requestedCount;
      final message =
          outcome.note ??
          (shortfall
              ? 'Generated ${outcome.actualCount} of '
                    '${outcome.requestedCount} requested.'
              : null);
      if (message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => FlashcardFlipDeckScreen(
            uid: widget.uid,
            courseId: widget.courseId,
            sessionId: outcome.newSessionId,
            initialFlashcards: flashcards,
            initialIndex: 0,
            initialKnownCount: 0,
            initialNeedsReviewCount: 0,
            service: _service,
          ),
        ),
      );
    } on FlashcardFailure catch (e) {
      // A specific, already student-facing message from the service.
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } on WorkerUnreachableException {
      // The generation service could not be reached at all.
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(kNetworkFailureMessage)),
      );
    } on SessionMaterialDeletedException {
      // One of this session's materials no longer exists.
      if (!mounted) return;
      setState(() {
        _retakingSessionIds.remove(session.sessionId);
        _retakingSource = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(kFlashcardMaterialDeletedMessage)),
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

  /// Opens the delete confirmation for [session], deleting it on confirm.
  void _delete(FlashcardSession session) {
    showDeleteSessionDialog(
      context,
      isCompleted: session.isSessionCompleted,
      knownCount: session.knownCount,
      needsReviewCount: session.needsReviewCount,
      onDelete: () => _service.deleteSession(sessionId: session.sessionId),
    );
  }

  /// Builds the header, the sessions list (or its loading/empty/error
  /// state), the Start new flashcards button, the open stack's focus
  /// view if any, and the retake loading overlay if a retake is in
  /// flight.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.red),
      child: PopScope(
        // Closes the open focus view on back instead of leaving the
        // screen, while one is open.
        canPop: _openStackKey == null,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          _closeStack();
        },
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: StreamBuilder<List<FlashcardSession>>(
            stream: _sessionsStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                debugPrint(
                  'FlashcardSessionsScreen: watchSessions() error: ${snapshot.error}',
                );
              }
              final sessions = snapshot.data ?? const <FlashcardSession>[];
              final allGroups = groupSessionsIntoStacks<FlashcardSession>(
                sessions: sessions,
                isCompleted: (s) => s.isSessionCompleted,
                rootSessionId: (s) => s.rootSessionId,
                retakeNumber: (s) => s.retakeNumber,
                createdAt: (s) => s.createdAt,
                completedAt: (s) => s.completedAt,
              );
              final inProgress = allGroups
                  .where((g) => !g.isCompleted)
                  .toList();
              final completed = allGroups.where((g) => g.isCompleted).toList();

              SessionStack<FlashcardSession>? openGroup;
              if (_openStackKey != null) {
                for (final g in allGroups) {
                  if (_keyFor(g) == _openStackKey && g.isStack) {
                    openGroup = g;
                    break;
                  }
                }
                if (openGroup == null) {
                  // The live stream already reflects a delete that shrank
                  // this group to one attempt or removed it; closes the
                  // focus view reactively. Deferred to a post-frame
                  // callback since build() cannot call setState directly.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _openStackKey != null) {
                      setState(() => _openStackKey = null);
                    }
                  });
                }
              }

              return FutureBuilder<Map<String, String>?>(
                future: _materialTitlesFuture,
                builder: (context, materialsSnapshot) {
                  final materialTitles = materialsSnapshot.data;
                  final listItems = _listItems(
                    inProgress,
                    completed,
                    materialTitles,
                  );
                  return Stack(
                    children: [
                      Column(
                        children: [
                          _Header(
                            count: sessions.length,
                            onBack: () => Navigator.of(context).maybePop(),
                          ),
                          Expanded(
                            child: snapshot.hasError
                                ? _ErrorState(onRetry: _retry)
                                : snapshot.connectionState ==
                                      ConnectionState.waiting
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : sessions.isEmpty
                                ? const _EmptyState()
                                : ListView.separated(
                                    padding: const EdgeInsets.fromLTRB(
                                      22,
                                      0,
                                      22,
                                      12,
                                    ),
                                    itemCount: listItems.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 12),
                                    itemBuilder: (context, index) =>
                                        listItems[index],
                                  ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 10, 22, 26),
                            child: AppButton(
                              label: 'Start new flashcards',
                              variant: AppButtonVariant.accent,
                              height: 56,
                              borderRadius: 18,
                              shadowColor: AppColors.redShadow.withValues(
                                alpha: 0.6,
                              ),
                              onPressed: _openSetup,
                            ),
                          ),
                        ],
                      ),
                      if (openGroup != null)
                        SessionStackFocusView(
                          title:
                              '${openGroup.sessions.length} attempts · '
                              '${openGroup.isCompleted ? 'Completed' : 'In progress'}',
                          subtitle: flashcardMaterialsLabelFor(
                            openGroup.top,
                            materialTitles,
                          ),
                          itemCount: openGroup.sessions.length,
                          itemBuilder: (context, index) => _buildRow(
                            openGroup!,
                            isInFocusView: true,
                            itemIndex: index,
                            materialTitles: materialTitles,
                          ),
                          onClose: _closeStack,
                          reducedMotion: MediaQuery.of(
                            context,
                          ).disableAnimations,
                        ),
                      if (_retakingSource != null)
                        GenerationLoadingOverlay(
                          config: kFlashcardRetakeLoadingConfig,
                          fixedLine: buildGenerationFixedLine(
                            count: _retakingSource!.numberOfFlashcards,
                            noun: 'flashcards',
                            difficulties: _retakingSource!.difficultyLevels
                                .toSet(),
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  /// Flattens the IN PROGRESS/COMPLETED groups into one list of top-level
  /// `ListView.separated` items, each section's first item carrying its
  /// own [_SectionLabel] above the card. Every item gets the exact same
  /// 12dp separator gap from `ListView.separated` rather than its own
  /// bottom margin, since a per-row margin on a stack's top card would
  /// become part of what `SessionStackCard` measures to place its peek
  /// layers, pushing them out past the 8dp it reserves per layer instead
  /// of leaving a real gap before the next card.
  List<Widget> _listItems(
    List<SessionStack<FlashcardSession>> inProgress,
    List<SessionStack<FlashcardSession>> completed,
    Map<String, String>? materialTitles,
  ) {
    Widget withHeader(String label, Widget card) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_SectionLabel(label), card],
    );

    return [
      for (var i = 0; i < inProgress.length; i++)
        if (i == 0)
          withHeader(
            'IN PROGRESS',
            _buildRow(
              inProgress[i],
              isInFocusView: false,
              materialTitles: materialTitles,
            ),
          )
        else
          _buildRow(
            inProgress[i],
            isInFocusView: false,
            materialTitles: materialTitles,
          ),
      for (var i = 0; i < completed.length; i++)
        if (i == 0)
          withHeader(
            'COMPLETED',
            _buildRow(
              completed[i],
              isInFocusView: false,
              materialTitles: materialTitles,
            ),
          )
        else
          _buildRow(
            completed[i],
            isInFocusView: false,
            materialTitles: materialTitles,
          ),
    ];
  }

  /// Builds one row: a plain card for a lone session, a collapsed
  /// `SessionStackCard` for 2+ sessions sharing a root in this section,
  /// or — when [isInFocusView] is true — [itemIndex]'s full card inside
  /// the open focus view, always with full actions and delete.
  Widget _buildRow(
    SessionStack<FlashcardSession> group, {
    required bool isInFocusView,
    int itemIndex = 0,
    Map<String, String>? materialTitles,
  }) {
    final session = isInFocusView ? group.sessions[itemIndex] : group.top;
    final row = _SessionRow(
      session: session,
      sessionsInList: group.sessions,
      materialTitles: materialTitles,
      onResume: session.isSessionCompleted ? null : () => _resume(session),
      onViewSummary: session.isSessionCompleted
          ? () => _viewSummary(session)
          : null,
      onRetake: session.isSessionCompleted ? () => _retake(session) : null,
      onDelete: () => _delete(session),
      isRetaking: _retakingSessionIds.contains(session.sessionId),
      isStackTop: !isInFocusView && group.isStack,
    );
    if (isInFocusView || !group.isStack) return row;
    return SessionStackCard(
      stackSize: group.sessions.length,
      cardBuilder: (_) => row,
      onOpenStack: () => _openStack(group),
    );
  }
}

/// The red header: back button, "Flashcards" title, and a live session
/// count, baseline-aligned in two separate `Text` widgets rather than one
/// merged string.
class _Header extends StatelessWidget {
  /// Builds the header showing [count] sessions.
  const _Header({required this.count, required this.onBack});

  /// How many sessions to show in the count.
  final int count;

  /// Called when the back button is tapped.
  final VoidCallback onBack;

  /// Builds the back button, title, and count.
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
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            HeaderCircleButton(icon: Icons.arrow_back_ios_new, onTap: onBack),
            const SizedBox(width: 13),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Flashcards',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    count == 1 ? '1 session' : '$count sessions',
                    style: const TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: Color(0xA6FFFFFF), // white @ 65% alpha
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

/// A section's all-caps label with a divider line beside it ("IN
/// PROGRESS" or "COMPLETED").
class _SectionLabel extends StatelessWidget {
  /// Builds the label showing [label].
  const _SectionLabel(this.label);

  /// The section's text.
  final String label;

  /// Builds the label and its divider line.
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 2),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Nunito',
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.07 * 11,
              color: AppColors.placeholder,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(child: Container(height: 2, color: _kSectionDividerColor)),
        ],
      ),
    );
  }
}

/// Shown when the sessions stream errors, instead of silently falling
/// back to the empty state. A short message plus a Retry button, the
/// same pattern as `courses_list_screen.dart`'s own `_ErrorState`.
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
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Couldn't load your sessions.",
              style: AppTypography.subtitle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Retry',
              onPressed: onRetry,
              variant: AppButtonVariant.outlinedBrand,
              height: 46,
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when the course has no flashcard sessions yet.
class _EmptyState extends StatelessWidget {
  /// Builds the empty state.
  const _EmptyState();

  /// Builds the icon, heading, and explanatory text.
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: DashedRoundedBorder(
          color: _kEmptyStateDashColor,
          borderRadius: 26,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 34),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.cardTint,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(
                    Icons.style_outlined,
                    size: 34,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                const Text(
                  'No sessions yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: 235,
                  child: Text(
                    'Turn a lecture into a deck and it lands here — half-reviewed '
                    'or finished, you can always come back to it.',
                    textAlign: TextAlign.center,
                    style: AppTypography.subtitle.copyWith(height: 1.55),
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

/// One session's card: material pill, status, result detail, and
/// (unless [isStackTop]) its action buttons and delete button.
class _SessionRow extends StatelessWidget {
  /// Builds the card for [session].
  const _SessionRow({
    required this.session,
    required this.sessionsInList,
    this.materialTitles,
    this.onResume,
    this.onViewSummary,
    this.onRetake,
    required this.onDelete,
    this.isRetaking = false,
    this.isStackTop = false,
  });

  /// The session this card represents.
  final FlashcardSession session;

  /// Every session currently loaded for this course, used to decide
  /// whether [session] actually has a retake, via `sessionCardRetakeLabel`.
  final List<FlashcardSession> sessionsInList;

  /// A materialId-to-title lookup of the course's current materials, or
  /// null when that fetch failed. Used only to detect a deleted material;
  /// see [flashcardMaterialsLabelFor].
  final Map<String, String>? materialTitles;

  /// Called when Resume is tapped, or null to hide that button.
  final VoidCallback? onResume;

  /// Called when Results is tapped, or null to hide that button.
  final VoidCallback? onViewSummary;

  /// Called when Retake is tapped, or null to hide that button.
  final VoidCallback? onRetake;

  /// Called when the delete chip is tapped.
  final VoidCallback onDelete;

  /// True while a generation service call for this session's Retake is
  /// in flight (up to 120s): disables the button, shows a spinner, and
  /// prevents a second tap from starting another retake.
  final bool isRetaking;

  /// True when this card is rendered as a collapsed stack's top card
  /// (inside a `SessionStackCard`) rather than standalone or inside the
  /// focus view. It then shows neither its action buttons nor its delete
  /// button, since tapping it opens the stack instead; every attempt
  /// gets its own full card once the stack is open. Matches Quiz's
  /// `_SessionCard.isStackTop` (quiz_sessions_screen.dart).
  final bool isStackTop;

  /// Builds the card's side strip, material pill, status, result detail,
  /// and (unless [isStackTop]) its action buttons and delete button.
  @override
  Widget build(BuildContext context) {
    final hue = session.isSessionCompleted ? AppColors.success : AppColors.red;
    final statusLabel = session.isSessionCompleted
        ? 'Completed'
        : 'In progress';
    // A completed session shows only its total card count; an
    // in-progress one shows how many of that total have been reviewed.
    final detail = session.isSessionCompleted
        ? '${session.numberOfFlashcards} cards'
        : '${session.knownCount + session.needsReviewCount} of ${session.numberOfFlashcards} reviewed';
    final label = sessionCardRetakeLabel(session, sessionsInList);
    final materialsLabel = flashcardMaterialsLabelFor(session, materialTitles);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.cardTint, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            offset: const Offset(0, 3),
          ),
        ],
      ),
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
                    if (materialsLabel.isNotEmpty) ...[
                      // On its own full-width line so it can hug short
                      // content or grow up to the whole card width, without
                      // the delete chip eating into that budget.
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
                              // label plus the status still fits on
                              // narrow widths.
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
                                        statusLabel,
                                        style: TextStyle(
                                          fontFamily: 'Nunito',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                          color: hue,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(
                                detail,
                                style: const TextStyle(
                                  fontFamily: 'Nunito',
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  height: 1.25,
                                  color: AppColors.navy,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!isStackTop) _DeleteChip(onTap: onDelete),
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
                        child: session.isSessionCompleted
                            // A completed session shows Results and
                            // Retake side by side, same as Quiz's
                            // completed row.
                            ? Row(
                                children: [
                                  Expanded(
                                    child: AppButton(
                                      label: 'Results',
                                      height: _kButtonHeight,
                                      borderRadius: 12,
                                      fontSize: 13,
                                      shadowColor: AppColors.navyShadow
                                          .withValues(alpha: 0.6),
                                      onPressed: onViewSummary,
                                    ),
                                  ),
                                  if (onRetake != null) ...[
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: AppButton(
                                        label: 'Retake',
                                        variant: AppButtonVariant.outlinedBrand,
                                        height: _kButtonHeight,
                                        borderRadius: 12,
                                        fontSize: 13,
                                        shadowColor: AppColors.navy.withValues(
                                          alpha: 0.18,
                                        ),
                                        onPressed: isRetaking ? null : onRetake,
                                      ),
                                    ),
                                  ],
                                ],
                              )
                            // An in-progress session shows just Resume,
                            // same size as the completed row's buttons.
                            : AppButton(
                                label:
                                    'Resume at card ${session.currentFlashcardIndex + 1}',
                                height: _kButtonHeight,
                                borderRadius: 12,
                                fontSize: 13,
                                shadowColor: AppColors.navyShadow.withValues(
                                  alpha: 0.6,
                                ),
                                onPressed: onResume,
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

/// The small tinted delete icon shown on a session card.
class _DeleteChip extends StatelessWidget {
  /// Builds the chip, calling [onTap] when tapped.
  const _DeleteChip({required this.onTap});

  /// Called when the chip is tapped.
  final VoidCallback onTap;

  /// Builds the icon in its tinted square.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.errorBannerBackground,
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(Icons.delete_outline, size: 16, color: AppColors.red),
      ),
    );
  }
}
