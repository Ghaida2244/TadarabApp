import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../theme/app_theme.dart';
import 'app_button.dart';

/// The content width below which `flutter_colorpicker`'s hex input row
/// is dropped rather than shown clipped; the saturation area and hue
/// slider still give the full gamut.
const double kHexInputMinWidth = 240;

/// Shows [ColorPickerDialog] and resolves to the chosen color, or null
/// if the student cancels.
Future<Color?> showColorPicker({
  required BuildContext context,
  required Color initial,
}) {
  return showDialog<Color>(
    context: context,
    builder: (_) => ColorPickerDialog(initial: initial),
  );
}

/// A free-form color picker dialog: a saturation/value area, a hue
/// slider and a hex field. Public so it can be widget-tested directly.
class ColorPickerDialog extends StatefulWidget {
  /// Builds the dialog, opening on [initial].
  const ColorPickerDialog({super.key, required this.initial});

  /// The color the picker opens on.
  final Color initial;

  @override
  State<ColorPickerDialog> createState() => _ColorPickerDialogState();
}

/// Holds [ColorPickerDialog]'s currently selected color.
class _ColorPickerDialogState extends State<ColorPickerDialog> {
  /// The currently selected color.
  late Color _color = widget.initial;

  /// Builds the dialog's title, color picker, and its two buttons.
  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      // Tighter than a typical confirm dialog's 26px so a 320dp phone still
      // clears [kHexInputMinWidth] and keeps the hex field.
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 22),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Pick a color',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) => ColorPicker(
                  pickerColor: _color,
                  onColorChanged: (picked) => setState(() => _color = picked),
                  // Events and courses both store "#RRGGBB", with no room
                  // for an alpha channel.
                  enableAlpha: false,
                  hexInputBar: constraints.maxWidth >= kHexInputMinWidth,
                  displayThumbColor: true,
                  colorPickerWidth: constraints.maxWidth,
                  pickerAreaHeightPercent: 0.7,
                  // The package's landscape layout lays the picker beside a
                  // fixed-width slider that overflows a dialog. Pin the
                  // stacked layout instead of depending on orientation.
                  portraitOnly: true,
                  paletteType: PaletteType.hsvWithHue,
                  // The built-in label rows restate the hex field; the
                  // design shows neither.
                  labelTypes: const [],
                  pickerAreaBorderRadius: const BorderRadius.all(
                    Radius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AppButton(
                label: 'Use this color',
                variant: AppButtonVariant.accent,
                height: 52,
                borderRadius: 16,
                fontSize: 15,
                onPressed: () => Navigator.of(context).pop(_color),
              ),
              const SizedBox(height: 13),
              AppButton(
                label: 'Cancel',
                variant: AppButtonVariant.outlinedNeutral,
                height: 46,
                borderRadius: 16,
                fontSize: 14,
                // Exactly the enabled "Previous" button look.
                activeBorderColor: AppColors.navy.withValues(alpha: 0.32),
                activeTextColor: AppColors.navy,
                activeShadowColor: AppColors.navy.withValues(alpha: 0.10),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
