import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/profile_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/keyboard_safe_padding.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_error_banner.dart';
import '../../widgets/dismiss_keyboard_on_tap.dart';
import '../../widgets/screen_header.dart';
import '../../widgets/status_bar_style.dart';
import 'profile_styles.dart';

/// The note under the locked email field.
const kEmailLockedNote = "Your email can't be changed here.";

/// The note under the name field while it is empty.
const kNameRequiredNote = 'Your name cannot be empty.';

/// The note under the name field otherwise.
const kNameHelpNote = 'This is the name shown on your profile and home screen.';

/// Edits the student's display name only. The email field is shown
/// read-only, with no reauthentication flow or email-change path, so a
/// duplicate-email check never applies here. Opened only from
/// `profile_screen.dart`'s edit chip.
class EditProfileScreen extends StatefulWidget {
  /// Builds the screen, seeding the name field from [name].
  const EditProfileScreen({
    super.key,
    required this.uid,
    required this.name,
    required this.email,
    required this.profileService,
  });

  /// The signed-in student's ID.
  final String uid;

  /// The name as currently stored; seeds the field and defines "changed".
  final String name;

  /// Shown read-only.
  final String email;

  /// The service used to save the name.
  final ProfileService profileService;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

/// Holds [EditProfileScreen]'s form state and drives the save.
class _EditProfileScreenState extends State<EditProfileScreen> {
  /// The name field's text, starting at the stored name.
  late final TextEditingController _controller = TextEditingController(
    text: widget.name,
  );

  /// Whether a save request is in flight.
  bool _saving = false;

  /// The error banner's text, or null to show no banner.
  String? _errorMessage;

  /// The name field's text with surrounding whitespace removed.
  String get _trimmed => _controller.text.trim();

  /// Whether Save is enabled: the name must be non-empty and different
  /// from the stored one.
  bool get _canSave => _trimmed.isNotEmpty && _trimmed != widget.name.trim();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Validates and saves the name, popping with `true` on success.
  /// Shows the error banner on failure.
  Future<void> _save() async {
    if (!_canSave || _saving) return;
    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      await widget.profileService.updateName(widget.uid, _trimmed);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ProfileFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = failure.message;
      });
    }
  }

  /// Builds the header, the name field with its note, the read-only
  /// email field, and the pinned Save Changes button.
  @override
  Widget build(BuildContext context) {
    final nameEmpty = _trimmed.isEmpty;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Scaffold(
        backgroundColor: Colors.white,
        // Keeps the Save Changes footer pinned at the bottom of the
        // Column instead of letting the keyboard drag it up above the
        // content; keyboardSafePadding below makes the scroll view's own
        // padding account for the keyboard instead.
        resizeToAvoidBottomInset: false,
        body: DismissKeyboardOnTap(
          child: Column(
            children: [
              // Disabled while saving, so the button ignores taps.
              ScreenHeader(
                title: 'Edit Profile',
                backgroundColor: AppColors.navy,
                icon: Icons.chevron_left,
                semanticLabel: 'Back',
                buttonOnStart: true,
                onClose: _saving ? null : () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: keyboardSafePadding(
                    context,
                    const EdgeInsets.fromLTRB(22, 22, 22, 12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_errorMessage != null) ...[
                        AppErrorBanner(
                          heading: "Couldn't save your changes",
                          body: _errorMessage!,
                        ),
                        const SizedBox(height: 20),
                      ],
                      Text('NAME', style: ProfileText.fieldLabel),
                      const SizedBox(height: 10),
                      Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: nameEmpty
                                ? AppColors.red
                                : AppColors.borderLight,
                            width: 2,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.person_outline,
                              size: 18,
                              color: AppColors.placeholder,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: TextField(
                                key: const ValueKey('profile-name'),
                                controller: _controller,
                                enabled: !_saving,
                                style: ProfileText.fieldInput(AppColors.navy),
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  isDense: true,
                                  hintText: 'Your name',
                                  hintStyle: ProfileText.fieldInput(
                                    AppColors.placeholder,
                                  ),
                                ),
                                // Rebuilds to refresh this field's border,
                                // note, and Save's enabled state live.
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        nameEmpty ? kNameRequiredNote : kNameHelpNote,
                        key: const ValueKey('name-note'),
                        style: ProfileText.fieldNote(
                          nameEmpty
                              ? AppColors.errorBannerBody
                              : AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text('EMAIL', style: ProfileText.fieldLabel),
                      const SizedBox(height: 10),
                      // A plain Container with a padlock, not a disabled
                      // TextField, which would still suggest the field
                      // could become editable.
                      Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppColors.cardTint,
                            width: 2,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.mail_outline,
                              size: 18,
                              color: AppColors.placeholder,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Text(
                                widget.email,
                                overflow: TextOverflow.ellipsis,
                                style: ProfileText.fieldInput(
                                  AppColors.textSecondary,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.lock_outline,
                              size: 16,
                              color: AppColors.textOnDisabled,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        kEmailLockedNote,
                        style: ProfileText.fieldNote(AppColors.placeholder),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
                child: AppButton(
                  label: 'Save Changes',
                  variant: AppButtonVariant.accent,
                  height: 56,
                  borderRadius: 18,
                  fontSize: 16,
                  loading: _saving,
                  loadingLabel: 'Saving…',
                  disabledBackgroundColor: AppColors.disabledRedFill,
                  disabledRemovesShadow: true,
                  onPressed: _canSave && !_saving ? _save : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
