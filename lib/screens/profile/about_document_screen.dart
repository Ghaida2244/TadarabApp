import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import '../../widgets/screen_header.dart';
import '../../widgets/status_bar_style.dart';
import 'content/about_content.dart';
import 'profile_styles.dart';
import 'widgets/profile_header.dart';

/// Renders one plain About document — About Us, Privacy Policy, or Terms
/// of Use — as a stack of headed cards, one per `AboutBlock`. The
/// Learning Guide is a different document kind and uses its own screen;
/// see `learning_guide_screen.dart`. Opened only from
/// `profile_screen.dart`'s `_openDocument`.
class AboutDocumentScreen extends StatelessWidget {
  /// Builds the screen for [document].
  const AboutDocumentScreen({super.key, required this.document});

  /// The document to render.
  final AboutDocument document;

  /// Builds the header and the list of headed cards.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children: [
            ScreenHeader(
              title: document.title,
              backgroundColor: AppColors.navy,
              icon: Icons.chevron_left,
              semanticLabel: 'Back',
              buttonOnStart: true,
              onClose: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
                itemCount: document.blocks.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final block = document.blocks[index];
                  return ProfileCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(block.heading, style: ProfileText.docHeading),
                        const SizedBox(height: 9),
                        Text(block.body, style: ProfileText.docBody),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
