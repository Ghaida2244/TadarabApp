import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../models/study_material.dart';
import '../../../services/courses_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/dashed_border.dart';

/// Which of the sheet's three layouts is showing.
enum _Stage { idle, uploading, success }

/// A picked file reduced to just what this sheet needs — decoupled from
/// `package:file_picker`'s own [PlatformFile] so tests can supply one
/// without touching a platform channel (see [showUploadMaterialSheet]'s
/// `pickFile` override).
typedef PickedFile = ({String name, Uint8List bytes});

/// The file extension of [filename] (without the dot), lowercase, or '' if
/// it has none — mirrors `PlatformFile.extension`'s convention.
String _extensionOf(String filename) {
  final dot = filename.lastIndexOf('.');
  if (dot < 0 || dot == filename.length - 1) return '';
  return filename.substring(dot + 1).toLowerCase();
}

/// Opens the system file picker restricted to PPTX/DOCX/TXT, and reads
/// the picked file's bytes.
Future<PickedFile?> _defaultPickFile() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['pptx', 'docx', 'txt'],
  );
  if (file == null) return null;
  return (name: file.name, bytes: await file.readAsBytes());
}

/// The "Upload material" bottom sheet, opened from Course Detail's
/// `+ Upload` button and its empty-state CTA (both call
/// `course_detail_screen.dart`'s `_openUpload`, which calls this).
/// Returns `true` if a material was actually added, so the caller knows
/// to reload.
Future<bool> showUploadMaterialSheet({
  required BuildContext context,
  required String uid,
  required String courseId,
  required String courseName,
  required CoursesService coursesService,
  required List<StudyMaterial> existingMaterials,
  Future<PickedFile?> Function()? pickFile,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (context) => _UploadMaterialSheet(
      uid: uid,
      courseId: courseId,
      courseName: courseName,
      coursesService: coursesService,
      existingMaterials: existingMaterials,
      pickFile: pickFile ?? _defaultPickFile,
    ),
  );
  return result ?? false;
}

/// The sheet's body: switches between the idle form, the uploading
/// progress bar, and the success message.
class _UploadMaterialSheet extends StatefulWidget {
  /// Builds the sheet for the course named [courseName].
  const _UploadMaterialSheet({
    required this.uid,
    required this.courseId,
    required this.courseName,
    required this.coursesService,
    required this.existingMaterials,
    required this.pickFile,
  });

  /// The signed-in student's ID.
  final String uid;

  /// The course the material is added to.
  final String courseId;

  /// Shown in the success message.
  final String courseName;

  /// Used to upload the file and save the material document.
  final CoursesService coursesService;

  /// The course's current materials, used to reject a duplicate title.
  final List<StudyMaterial> existingMaterials;

  /// Picks a file; a test double in tests, [_defaultPickFile] otherwise.
  final Future<PickedFile?> Function() pickFile;

  @override
  State<_UploadMaterialSheet> createState() => _UploadMaterialSheetState();
}

/// Holds [_UploadMaterialSheet]'s picked file, title text, upload
/// progress, and which of the idle, uploading, or success layouts shows.
class _UploadMaterialSheetState extends State<_UploadMaterialSheet> {
  /// Backs the editable material title field.
  final _nameController = TextEditingController();

  /// The file picked so far, or null before anything is picked.
  PickedFile? _picked;

  /// Which layout to show.
  _Stage _stage = _Stage.idle;

  /// The upload's fraction complete, read from
  /// `CoursesService.uploadMaterial`'s `onProgress`.
  double _progress = 0;

  /// The message shown in the idle layout's error banner.
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  /// [_picked]'s file extension, or '' before anything is picked.
  String get _extension => _extensionOf(_picked?.name ?? '');

  /// The trimmed material title typed so far.
  String get _name => _nameController.text.trim();

  /// Whether [_name] matches an existing material's title in this course.
  bool get _isDuplicateName =>
      _name.isNotEmpty && isMaterialNameTaken(_name, widget.existingMaterials);

  /// Whether [_picked] is over `kMaxMaterialFileSizeBytes` (10 MB).
  bool get _isTooLarge =>
      _picked != null && _picked!.bytes.length > kMaxMaterialFileSizeBytes;

  /// Whether the form is valid enough to upload.
  bool get _canUpload =>
      _picked != null && _name.isNotEmpty && !_isDuplicateName && !_isTooLarge;

  /// Picks a file through [_UploadMaterialSheet.pickFile] and prefills the
  /// title field with its name (minus the extension).
  Future<void> _pickFile() async {
    final picked = await widget.pickFile();
    if (picked == null) return;
    if (!mounted) return;
    setState(() {
      _picked = picked;
      _errorMessage = null;
      final dot = picked.name.lastIndexOf('.');
      _nameController.text = dot > 0
          ? picked.name.substring(0, dot)
          : picked.name;
    });
  }

  /// Uploads [_picked] through `CoursesService.uploadMaterial`, which also
  /// extracts the file's text and rejects it (as a [CoursesFailure]) if
  /// the extraction fails or finds no readable text. On success, shows
  /// the success layout for 2 seconds, then pops `true`. On failure,
  /// clears the picked file and name and shows [_errorMessage] on the
  /// idle layout.
  Future<void> _upload() async {
    final picked = _picked;
    if (!_canUpload || picked == null) return;
    setState(() {
      _stage = _Stage.uploading;
      _progress = 0;
      _errorMessage = null;
    });
    try {
      await widget.coursesService.uploadMaterial(
        uid: widget.uid,
        courseId: widget.courseId,
        title: _name,
        type: _extension,
        bytes: picked.bytes,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() => _stage = _Stage.success);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) Navigator.of(context).pop(true);
      });
    } on CoursesFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.idle;
        _picked = null;
        _nameController.clear();
        _errorMessage = e.message;
      });
    }
  }

  /// Builds the drag handle, title, and the layout for [_stage].
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.borderLight,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Upload material',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 14),
            switch (_stage) {
              _Stage.idle => _IdleContent(
                picked: _picked,
                nameController: _nameController,
                isDuplicateName: _isDuplicateName,
                isTooLarge: _isTooLarge,
                errorMessage: _errorMessage,
                canUpload: _canUpload,
                onPickFile: _pickFile,
                // Rebuilds on every keystroke so canUpload/isDuplicateName
                // stay current; nothing else needs setting.
                onNameChanged: (_) => setState(() {}),
                onUpload: _upload,
              ),
              _Stage.uploading => _UploadingContent(progress: _progress),
              _Stage.success => _SuccessContent(courseName: widget.courseName),
            },
          ],
        ),
      ),
    );
  }
}

/// The idle layout: an optional error banner, the "Choose a file" drop
/// zone, the picked-file card with its editable title, and the Upload
/// button.
class _IdleContent extends StatelessWidget {
  /// Builds the layout.
  const _IdleContent({
    required this.picked,
    required this.nameController,
    required this.isDuplicateName,
    required this.isTooLarge,
    required this.errorMessage,
    required this.canUpload,
    required this.onPickFile,
    required this.onNameChanged,
    required this.onUpload,
  });

  /// The file picked so far, or null before anything is picked.
  final PickedFile? picked;

  /// Backs the editable title field.
  final TextEditingController nameController;

  /// Whether to show the duplicate-title warning.
  final bool isDuplicateName;

  /// Whether to show the file-too-large warning.
  final bool isTooLarge;

  /// The error banner's message, or null to hide it.
  final String? errorMessage;

  /// Whether the Upload button is enabled.
  final bool canUpload;

  /// Called when the drop zone is tapped.
  final VoidCallback onPickFile;

  /// Called on every title keystroke.
  final ValueChanged<String> onNameChanged;

  /// Called when "Upload" is tapped.
  final VoidCallback onUpload;

  /// Builds the error banner, drop zone, picked-file card, and button.
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (errorMessage != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.errorBannerBackground,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              errorMessage!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.errorBannerBody,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        GestureDetector(
          onTap: onPickFile,
          child: Container(
            // The fill lives on this outer Container, not on
            // DashedRoundedBorder's own child: that child paints on top of
            // the dashes (CustomPaint draws its painter behind the child),
            // so an opaque fill there would hide the dashed border
            // entirely instead of just showing through its gaps.
            decoration: BoxDecoration(
              color: AppColors.surfaceFaint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: DashedRoundedBorder(
              color: AppColors.textOnDisabled,
              borderRadius: 20,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 26,
                  horizontal: 18,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.cardTint,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.add,
                        size: 22,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Choose a file',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'PPTX · DOCX · TXT · up to '
                      '${kMaxMaterialFileSizeBytes ~/ (1024 * 1024)} MB',
                      style: AppTypography.subtitle.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (picked != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.chipBackground,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _extensionOf(picked!.name).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDuplicateName
                                ? AppColors.error
                                : AppColors.borderDefault,
                            width: 2,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: TextField(
                          controller: nameController,
                          onChanged: onNameChanged,
                          style: AppTypography.fieldInput.copyWith(
                            fontSize: 14,
                          ),
                          decoration: const InputDecoration(
                            isCollapsed: true,
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap to rename · ${_extensionOf(picked!.name).toUpperCase()} · '
                        '${(picked!.bytes.length / (1024 * 1024)).toStringAsFixed(1)} MB',
                        style: AppTypography.subtitle.copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (isDuplicateName) ...[
            const SizedBox(height: 8),
            const Text(
              'You already have a material with this name in this course',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.errorText,
              ),
            ),
          ],
          if (isTooLarge) ...[
            const SizedBox(height: 8),
            Text(
              'This file is larger than '
              '${kMaxMaterialFileSizeBytes ~/ (1024 * 1024)} MB.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.errorText,
              ),
            ),
          ],
        ],
        const SizedBox(height: 16),
        // AppButton doesn't dim itself just for onPressed being null (only
        // for `loading`), so the pale-vs-solid disabled/enabled look this
        // button needs is applied here rather than inside the shared
        // widget — matching the same Opacity-based pattern already used
        // for the locked Study Tools tiles and locked color swatches.
        Opacity(
          opacity: canUpload ? 1 : 0.4,
          child: AppButton(
            label: 'Upload',
            onPressed: canUpload ? onUpload : null,
            variant: AppButtonVariant.accent,
            height: 56,
          ),
        ),
      ],
    );
  }
}

/// The uploading layout: a navy card with a message and a progress bar.
class _UploadingContent extends StatelessWidget {
  /// Builds the layout at [progress].
  const _UploadingContent({required this.progress});

  /// Fraction complete, 0 to 1. An indeterminate bar shows while this is 0.
  final double progress;

  /// Builds the message and the progress bar.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Uploading the file...',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress == 0 ? null : progress,
              minHeight: 10,
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              valueColor: const AlwaysStoppedAnimation(AppColors.red),
            ),
          ),
        ],
      ),
    );
  }
}

/// The success layout: a checkmark and a confirmation message, shown for
/// 2 seconds before the sheet closes itself.
class _SuccessContent extends StatelessWidget {
  /// Builds the layout, naming [courseName] in the message.
  const _SuccessContent({required this.courseName});

  /// The course the material was added to.
  final String courseName;

  /// Builds the checkmark icon and the confirmation message.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.successBackgroundStrong,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle, size: 20, color: AppColors.success),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Added successfully to $courseName',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.successDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
