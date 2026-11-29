import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/student.dart';
import '../../services/home_data_service.dart';
import '../../services/profile_service.dart';
import '../../services/reminder_scheduler.dart';
import '../../theme/app_theme.dart';
import '../../utils/event_time.dart';
import '../../utils/rank.dart';
import '../../widgets/app_error_banner.dart';
import '../../widgets/status_bar_style.dart';
import 'about_document_screen.dart';
import 'content/about_content.dart';
import 'edit_profile_screen.dart';
import 'learning_guide_screen.dart';
import 'profile_styles.dart';
import 'ranks_screen.dart';
import 'study_reminder_screen.dart';
import 'widgets/logout_dialog.dart';
import 'widgets/profile_header.dart';
import 'widgets/rank_icon.dart';
import 'widgets/rank_progress_card.dart';

/// The Profile tab: the student's name and avatar, their points and rank,
/// the Study Reminder setting, the About documents, and Log Out. Opened
/// only from `home_screen.dart`'s Profile tab.
///
/// Rank is always derived from `totalPoints` via `rankForPoints`, never
/// read from the stored `Student.currentRank` — see `lib/utils/rank.dart`
/// for why a screen can rely on that derivation alone.
class ProfileScreen extends StatefulWidget {
  /// Builds the screen for the signed-in student.
  const ProfileScreen({
    super.key,
    required this.uid,
    this.homeDataService,
    this.profileService,
    this.reminderScheduler,
    this.onSignOut,
  });

  /// The signed-in student's ID.
  final String uid;

  /// Source of the live student document. Defaults to the real
  /// Firestore-backed service; overridable for tests.
  final HomeDataService? homeDataService;

  /// Writes the student's own fields. Overridable for tests.
  final ProfileService? profileService;

  /// Schedules the daily study reminder. Overridable for tests.
  final ReminderScheduler? reminderScheduler;

  /// Signs the student out, after the confirmation dialog. Passed down
  /// through `home_screen.dart` from `main.dart`, which owns the auth
  /// service.
  final VoidCallback? onSignOut;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

/// Holds [ProfileScreen]'s retry state and opens every row's target screen.
class _ProfileScreenState extends State<ProfileScreen> {
  /// The service actually used to watch the student document, resolved
  /// once.
  late final HomeDataService _dataService =
      widget.homeDataService ?? HomeDataService();

  /// The service actually used to save profile fields, resolved once.
  late final ProfileService _profileService =
      widget.profileService ?? ProfileService();

  /// Bumped to resubscribe the student stream after a retry.
  int _retryToken = 0;

  /// Opens Edit Profile for [student]. No reload on return: the student
  /// stream already pushes the new name on its own once saved.
  Future<void> _openEdit(Student student) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          uid: widget.uid,
          name: student.name,
          email: student.email,
          profileService: _profileService,
        ),
      ),
    );
  }

  /// Opens the Ranks screen for [student]'s current points.
  void _openRanks(Student student) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RanksScreen(points: student.totalPoints),
      ),
    );
  }

  /// Opens Study Reminder, seeded from [student]'s stored reminder state.
  void _openStudyReminder(Student student) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StudyReminderScreen(
          uid: widget.uid,
          enabled: student.reminderEnabled,
          time: student.reminderTime == null
              ? null
              : parseEventTime(student.reminderTime!),
          profileService: _profileService,
          reminderScheduler: widget.reminderScheduler,
        ),
      ),
    );
  }

  /// Opens the About document [kind] opens: `AboutDocumentScreen` for
  /// `aboutUs`/`privacyPolicy`/`termsOfUse`, or `LearningGuideScreen` for
  /// `learningGuide`. [student] is already in hand from this screen's own
  /// `StreamBuilder`, never fetched again just to open a document; it is
  /// null only while the student has not loaded yet, in which case the
  /// Learning Guide falls back to its own points-optional default.
  void _openDocument(AboutDocumentKind kind, Student? student) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => switch (kind) {
          AboutDocumentKind.aboutUs => const AboutDocumentScreen(
            document: kAboutUsDocument,
          ),
          AboutDocumentKind.privacyPolicy => const AboutDocumentScreen(
            document: kPrivacyPolicyDocument,
          ),
          AboutDocumentKind.termsOfUse => const AboutDocumentScreen(
            document: kTermsOfUseDocument,
          ),
          AboutDocumentKind.learningGuide => LearningGuideScreen(
            points: student?.totalPoints,
          ),
        },
      ),
    );
  }

  /// Confirms logging out, then calls [ProfileScreen.onSignOut].
  Future<void> _confirmLogOut() async {
    final confirmed = await showLogOutDialog(context);
    if (!confirmed) return;
    widget.onSignOut?.call();
  }

  /// Builds the avatar header, the Student Summary section (points/rank
  /// cards and the rank progress card), the Settings section (Study
  /// Reminder row), the About section (four rows), and Log Out; or the
  /// loading/error state while the student document is not yet in hand.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Container(
        color: Colors.white,
        child: StreamBuilder<Student?>(
          key: ValueKey('profile-$_retryToken'),
          stream: _dataService.watchStudent(widget.uid),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _ProfileError(
                onRetry: () => setState(() => _retryToken++),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final student = snapshot.data;
            if (student == null) {
              return _ProfileError(
                onRetry: () => setState(() => _retryToken++),
              );
            }

            return Column(
              children: [
                ProfileAvatarHeader(
                  name: student.name,
                  onEdit: () => _openEdit(student),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Student Summary',
                          style: ProfileText.sectionTitle,
                        ),
                        const SizedBox(height: 11),
                        _SummaryRow(points: student.totalPoints),
                        const SizedBox(height: 11),
                        RankProgressCard(
                          points: student.totalPoints,
                          onViewRanks: () => _openRanks(student),
                        ),
                        const SizedBox(height: 22),
                        Text('Settings', style: ProfileText.sectionTitle),
                        const SizedBox(height: 11),
                        _SettingsRow(
                          student: student,
                          onTap: () => _openStudyReminder(student),
                        ),
                        const SizedBox(height: 22),
                        Text('About', style: ProfileText.sectionTitle),
                        const SizedBox(height: 11),
                        _AboutRows(
                          onOpen: (kind) => _openDocument(kind, student),
                        ),
                        const SizedBox(height: 22),
                        _LogOutButton(onTap: _confirmLogOut),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The Total Points and Rank cards side by side.
class _SummaryRow extends StatelessWidget {
  /// Builds the pair for the student's current [points].
  const _SummaryRow({required this.points});

  /// The student's total points.
  final int points;

  /// Builds the Total Points card and the Rank card.
  @override
  Widget build(BuildContext context) {
    final rank = rankForPoints(points);

    // IntrinsicHeight so the two cards match height: `stretch` alone
    // would demand an infinite height here, since the row sits inside a
    // vertically scrolling parent.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ProfileCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.errorBannerBackground,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.emoji_events_outlined,
                      size: 20,
                      color: AppColors.red,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Total Points', style: ProfileText.summaryLabel),
                  const SizedBox(height: 8),
                  Text(
                    formatPoints(points),
                    key: const ValueKey('profile-points'),
                    style: ProfileText.summaryPoints,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: ProfileCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      // Tints the chip with the rank's own color at 12%.
                      color: rank.color.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: RankIcon(
                      tier: rank.tier,
                      color: rank.color,
                      size: 20,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Rank', style: ProfileText.summaryLabel),
                  const SizedBox(height: 8),
                  Text(
                    rank.shortName,
                    key: const ValueKey('profile-rank'),
                    textAlign: TextAlign.center,
                    style: ProfileText.summaryRank,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Study Reminder row, with its live on/off summary.
class _SettingsRow extends StatelessWidget {
  /// Builds the row for [student]'s stored reminder state.
  const _SettingsRow({required this.student, required this.onTap});

  /// The student whose reminder state this row summarizes.
  final Student student;

  /// Called when the row is tapped.
  final VoidCallback onTap;

  /// Builds the icon, title, and live on/off summary.
  @override
  Widget build(BuildContext context) {
    final time = student.reminderTime;
    final on = student.reminderEnabled && time != null;
    final summary = on ? 'Daily at ${formatStoredTimeForDisplay(time)}' : 'Off';

    return GestureDetector(
      key: const ValueKey('study-reminder-row'),
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ProfileCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        borderRadius: 18,
        child: Row(
          children: [
            const _RowIcon(icon: Icons.notifications_none),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Study Reminder', style: ProfileText.rowTitle),
                  const SizedBox(height: 2),
                  Text(
                    summary,
                    key: const ValueKey('reminder-summary'),
                    style: ProfileText.rowSummary(
                      on ? AppColors.success : AppColors.placeholder,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 17,
              color: AppColors.textOnDisabled,
            ),
          ],
        ),
      ),
    );
  }
}

/// The four About rows: About Us, Learning Guide, Privacy Policy, and
/// Terms of Use, in display order. Tapping a row calls [onOpen] with
/// that row's `AboutDocumentKind`.
class _AboutRows extends StatelessWidget {
  /// Builds the four rows.
  const _AboutRows({required this.onOpen});

  /// Called with the tapped row's kind.
  final ValueChanged<AboutDocumentKind> onOpen;

  /// Each row's kind, label, and icon, in display order.
  static const _rows = [
    (AboutDocumentKind.aboutUs, 'About Us', Icons.info_outline),
    (
      AboutDocumentKind.learningGuide,
      'Learning Guide',
      Icons.menu_book_outlined,
    ),
    (AboutDocumentKind.privacyPolicy, 'Privacy Policy', Icons.shield_outlined),
    (AboutDocumentKind.termsOfUse, 'Terms of Use', Icons.description_outlined),
  ];

  /// Builds one row per entry in [_rows].
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (kind, label, icon) in _rows) ...[
          GestureDetector(
            key: ValueKey('about-row-$label'),
            onTap: () => onOpen(kind),
            behavior: HitTestBehavior.opaque,
            child: ProfileCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              borderRadius: 18,
              child: Row(
                children: [
                  _RowIcon(icon: icon),
                  const SizedBox(width: 12),
                  Expanded(child: Text(label, style: ProfileText.rowTitle)),
                  const Icon(
                    Icons.chevron_right,
                    size: 17,
                    color: AppColors.textOnDisabled,
                  ),
                ],
              ),
            ),
          ),
          if (label != _rows.last.$2) const SizedBox(height: 9),
        ],
      ],
    );
  }
}

/// The 34px tinted square an About or Settings row leads with.
class _RowIcon extends StatelessWidget {
  /// Builds the square showing [icon].
  const _RowIcon({required this.icon});

  /// The icon to show.
  final IconData icon;

  /// Builds the tinted square.
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.cardTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 17, color: AppColors.navy),
    );
  }
}

/// The tinted red Log Out button at the foot of the screen.
class _LogOutButton extends StatelessWidget {
  /// Builds the button.
  const _LogOutButton({required this.onTap});

  /// Called when the button is tapped.
  final VoidCallback onTap;

  /// Builds the icon and label.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ProfileColors.logOutFill,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: ProfileColors.logOutBorder, width: 2),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.logout, size: 17, color: AppColors.red),
            const SizedBox(width: 9),
            Text('Log Out', style: ProfileText.logOut),
          ],
        ),
      ),
    );
  }
}

/// Shown when the student document can't be read.
class _ProfileError extends StatelessWidget {
  /// Builds the error state, calling [onRetry] on Retry.
  const _ProfileError({required this.onRetry});

  /// Called when Retry is tapped.
  final VoidCallback onRetry;

  /// Builds the error banner and the Retry link.
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppErrorBanner(
              heading: "Couldn't load your profile",
              body: 'Check your connection and try again.',
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: onRetry,
              behavior: HitTestBehavior.opaque,
              child: Text('Retry', style: AppTypography.link),
            ),
          ],
        ),
      ),
    );
  }
}
