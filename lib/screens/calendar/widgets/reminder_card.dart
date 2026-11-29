import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/enums.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/event_time.dart';
import '../calendar_styles.dart';

/// The smallest lead-time amount the stepper allows.
const int kReminderAmountMin = 1;

/// The largest lead-time amount the stepper allows.
const int kReminderAmountMax = 60;

/// Shown when the amount box holds something that isn't a usable number.
const kReminderAmountRangeMessage =
    'Enter a reminder amount between $kReminderAmountMin and '
    '$kReminderAmountMax.';

/// Which state the note box under the reminder controls is in. Three visual
/// treatments: grey for [awaitingDateTime], green for [valid], and red
/// shared by [passed] and [amountOutOfRange].
enum ReminderNoteState {
  /// No date or time picked yet: nothing to validate against.
  awaitingDateTime,

  /// The reminder will fire in the future.
  valid,

  /// The reminder would fire in the past and can't be delivered.
  passed,

  /// The amount box is empty, or holds a number outside 1–60.
  amountOutOfRange,
}

/// The reminder block on Add Event: an enable toggle, and — once on —
/// the amount stepper, the unit chips, and a note box explaining the
/// current state.
///
/// The amount can be stepped or typed. The stepper and the unit chips
/// refuse an invalid choice outright. Typed input is the exception:
/// refusing keystrokes would fight the typist (typing "30" passes
/// through "3"); a typed value is accepted instead, shown in red on the
/// note box, and blocks Save. Out-of-range or empty text clamps back to
/// a usable value when the field loses focus.
class ReminderCard extends StatefulWidget {
  /// Builds the card at its current [amount]/[unit]/[enabled] state.
  const ReminderCard({
    super.key,
    required this.enabled,
    required this.amount,
    required this.unit,
    required this.unitsOpen,
    required this.date,
    required this.time,
    required this.now,
    required this.onToggled,
    required this.onAmountChanged,
    required this.onUnitChanged,
    required this.onToggleUnits,
    required this.onRejected,
  });

  /// Whether the reminder toggle is on.
  final bool enabled;

  /// Current lead-time amount, always within [kReminderAmountMin]..
  /// [kReminderAmountMax].
  final int amount;

  /// Current lead-time unit.
  final ReminderUnit unit;

  /// Whether the inline unit chip row is expanded.
  final bool unitsOpen;

  /// The event's chosen date, used to validate the lead time. May still
  /// be null while the form is being filled in.
  final DateTime? date;

  /// The event's chosen time, used to validate the lead time. May still
  /// be null while the form is being filled in.
  final TimeOfDay? time;

  /// "Now", injected to keep tests deterministic.
  final DateTime now;

  /// Called when the enable toggle is tapped, with the new state.
  final ValueChanged<bool> onToggled;

  /// Reports the amount on every change: the parsed value while it is a
  /// whole number inside 1–60, or null while the box is empty or out of
  /// range, telling the form the reminder is incomplete and Save must
  /// wait.
  final ValueChanged<int?> onAmountChanged;

  /// Called with the newly chosen unit, when a unit chip is tapped.
  final ValueChanged<ReminderUnit> onUnitChanged;

  /// Called when the unit button is tapped, to open or close the chip row.
  final VoidCallback onToggleUnits;

  /// Called with the message to show when a change is refused because its
  /// lead time has already passed.
  final ValueChanged<String> onRejected;

  @override
  State<ReminderCard> createState() => _ReminderCardState();
}

/// Owns the amount field's controller and focus, and the typed-value
/// validation logic.
class _ReminderCardState extends State<ReminderCard> {
  /// Backs the amount field. Seeded from the initial amount, then kept
  /// in sync by [didUpdateWidget] and the typing/blur handlers below.
  late final TextEditingController _amountController =
      TextEditingController(text: '${widget.amount}');

  /// Tracks the amount field's focus, to clamp it back to a usable
  /// value on blur (see [_onFocusChanged]).
  late final FocusNode _amountFocus = FocusNode()
    ..addListener(_onFocusChanged);

  @override
  void didUpdateWidget(ReminderCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Mirror a change made elsewhere (the stepper, or a reset) into the box
    // — but never while the box already reads as that number, which would
    // move the caret mid-typing.
    if (widget.amount != oldWidget.amount &&
        _parsed != widget.amount) {
      _amountController.text = '${widget.amount}';
    }
  }

  @override
  void dispose() {
    _amountFocus.dispose();
    _amountController.dispose();
    super.dispose();
  }

  /// The box's contents as an int, or null when empty or unparseable.
  int? get _parsed => int.tryParse(_amountController.text.trim());

  /// Whether the box currently holds a whole number inside 1–60.
  bool get _amountUsable {
    final value = _parsed;
    return value != null &&
        value >= kReminderAmountMin &&
        value <= kReminderAmountMax;
  }

  /// The amount this card should validate and describe: what the box holds
  /// while that is usable, otherwise the last value committed upward.
  ///
  /// Reading the box rather than `widget.amount` keeps the note box and the
  /// stepper correct in the same frame the student types, instead of waiting
  /// for the parent to echo the value back.
  int get _effectiveAmount => _amountUsable ? _parsed! : widget.amount;

  /// Whether a reminder [candidateAmount] [candidateUnit] ahead would
  /// already have fired.
  bool _passed(int candidateAmount, ReminderUnit candidateUnit) =>
      reminderLeadPassed(
        date: widget.date,
        time: widget.time,
        amount: candidateAmount,
        unit: candidateUnit,
        now: widget.now,
      );

  ReminderNoteState get _noteState {
    // An unusable amount outranks everything else: there is no lead time to
    // check until the box holds a number.
    if (!_amountUsable) return ReminderNoteState.amountOutOfRange;
    if (widget.date == null || widget.time == null) {
      return ReminderNoteState.awaitingDateTime;
    }
    return _passed(_effectiveAmount, widget.unit)
        ? ReminderNoteState.passed
        : ReminderNoteState.valid;
  }

  /// Applies a candidate amount/unit from the stepper or a unit chip, or
  /// rejects it when its lead time has already passed.
  void _apply(int candidateAmount, ReminderUnit candidateUnit) {
    if (_passed(candidateAmount, candidateUnit)) {
      widget.onRejected(
        formatReminderPassedMessage(candidateAmount, candidateUnit),
      );
      return;
    }
    if (candidateAmount != widget.amount) {
      // Keep the box in step with a stepped value even when the parent
      // rebuilds with the same `amount` it already had.
      _amountController.text = '$candidateAmount';
      widget.onAmountChanged(candidateAmount);
    }
    if (candidateUnit != widget.unit) widget.onUnitChanged(candidateUnit);
  }

  /// Every keystroke reports upward: the parsed value when it is usable, or
  /// null to tell the form the reminder is incomplete and Save must wait.
  void _onAmountTyped(String _) {
    setState(() {});
    widget.onAmountChanged(_amountUsable ? _parsed : null);
  }

  /// On losing focus, snap an unusable box back to something usable: empty
  /// reverts to the last committed amount, anything out of range clamps to
  /// the nearer bound.
  void _onFocusChanged() {
    if (_amountFocus.hasFocus || _amountUsable) return;
    final value = _parsed;
    final int settled;
    if (value == null) {
      settled = widget.amount;
    } else {
      settled = value < kReminderAmountMin
          ? kReminderAmountMin
          : kReminderAmountMax;
    }
    _amountController.text = '$settled';
    setState(() {});
    widget.onAmountChanged(settled);
  }

  /// Builds the toggle row, and — while enabled — the stepper, unit
  /// chips, and note box.
  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    final amount = _effectiveAmount;
    final unit = widget.unit;
    final unitsOpen = widget.unitsOpen;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          const BoxShadow(color: AppColors.cardTint, spreadRadius: 2),
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ToggleRow(enabled: enabled, onToggled: widget.onToggled),
          if (enabled) ...[
            const SizedBox(height: 14),
            Text(
              'Set when you want to be notified before this event.',
              style: CalendarText.reminderHelper,
            ),
            const SizedBox(height: 11),
            Row(
              children: [
                Expanded(
                  child: _AmountStepper(
                    controller: _amountController,
                    focusNode: _amountFocus,
                    hasError: _noteState == ReminderNoteState.passed ||
                        _noteState == ReminderNoteState.amountOutOfRange,
                    onTyped: _onAmountTyped,
                    // The box can hold an unusable value mid-typing: the
                    // stepper steps from the last committed amount instead.
                    onDecrement: amount > kReminderAmountMin
                        ? () => _apply(amount - 1, unit)
                        : null,
                    onIncrement: amount < kReminderAmountMax
                        ? () => _apply(amount + 1, unit)
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 118,
                  child: _UnitButton(
                    label: formatReminderUnitLabel(amount, unit),
                    open: unitsOpen,
                    onTap: widget.onToggleUnits,
                  ),
                ),
              ],
            ),
            if (unitsOpen) ...[
              const SizedBox(height: 11),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final candidate in ReminderUnit.values)
                    _UnitChip(
                      label: formatReminderUnitLabel(amount, candidate),
                      selected: candidate == unit,
                      // A unit that would put the reminder in the past is
                      // shown dimmed and refuses the tap.
                      blocked: _passed(amount, candidate),
                      onTap: () => _apply(amount, candidate),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 11),
            _NoteBox(state: _noteState, amount: amount, unit: unit),
          ],
        ],
      ),
    );
  }
}

/// The bell, the label, and the custom pill switch.
class _ToggleRow extends StatelessWidget {
  /// Builds the row.
  const _ToggleRow({required this.enabled, required this.onToggled});

  /// Whether the reminder toggle is on.
  final bool enabled;

  /// Called with the new state when tapped.
  final ValueChanged<bool> onToggled;

  /// Builds the bell icon, label, and switch.
  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: enabled,
      label: 'Enable reminder',
      child: GestureDetector(
        key: const ValueKey('reminder-toggle'),
        onTap: () => onToggled(!enabled),
        behavior: HitTestBehavior.opaque,
        child: Row(
          children: [
            Icon(
              Icons.notifications_none,
              size: 19,
              color: enabled ? AppColors.navy : AppColors.placeholder,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Enable reminder',
                style: CalendarText.reminderTitle,
              ),
            ),
            // A hand-built switch: Material's Switch has its own metrics
            // and can't be made 52x30 with a 24px knob.
            Container(
              width: 52,
              height: 30,
              padding: const EdgeInsets.all(3),
              alignment:
                  enabled ? Alignment.centerRight : Alignment.centerLeft,
              decoration: BoxDecoration(
                color: enabled ? AppColors.navy : AppColors.borderLight,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.navy.withValues(alpha: 0.3),
                      offset: const Offset(0, 1),
                      blurRadius: 3,
                    ),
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

/// − value + , where the value is also a numeric text field.
///
/// Bounded by [kReminderAmountMin]/[kReminderAmountMax]: the buttons
/// stop at the bounds, and the field refuses anything but two digits.
/// The worst a student can type is a number the note box then explains.
class _AmountStepper extends StatelessWidget {
  /// Builds the stepper.
  const _AmountStepper({
    required this.controller,
    required this.focusNode,
    required this.hasError,
    required this.onTyped,
    required this.onDecrement,
    required this.onIncrement,
  });

  /// Backs the amount text field.
  final TextEditingController controller;

  /// The amount field's focus node.
  final FocusNode focusNode;

  /// Whether to draw the red error border.
  final bool hasError;

  /// Called on every keystroke.
  final ValueChanged<String> onTyped;

  /// Null at [kReminderAmountMin], which greys the button out.
  final VoidCallback? onDecrement;

  /// Null at [kReminderAmountMax], which greys the button out.
  final VoidCallback? onIncrement;

  /// Builds the decrement button, the text field, and the increment
  /// button.
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasError ? AppColors.red : AppColors.borderLight,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          _StepperButton(
            glyph: '−',
            semanticLabel: 'Fewer',
            onTap: onDecrement,
            buttonKey: const ValueKey('reminder-decrement'),
          ),
          Expanded(
            child: TextField(
              key: const ValueKey('reminder-amount'),
              controller: controller,
              focusNode: focusNode,
              onChanged: onTyped,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: false,
                signed: false,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                // kReminderAmountMax is 60: two digits is all that can
                // ever be valid.
                LengthLimitingTextInputFormatter(2),
              ],
              textAlign: TextAlign.center,
              style: CalendarText.reminderValue,
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                hintText: '$kReminderAmountMin',
                hintStyle: CalendarText.reminderValueHint,
              ),
            ),
          ),
          _StepperButton(
            glyph: '+',
            semanticLabel: 'More',
            onTap: onIncrement,
            buttonKey: const ValueKey('reminder-increment'),
          ),
        ],
      ),
    );
  }
}

/// One circular − or + button on the amount stepper. Dimmed and inert
/// when [onTap] is null.
class _StepperButton extends StatelessWidget {
  /// Builds the button.
  const _StepperButton({
    required this.glyph,
    required this.semanticLabel,
    required this.onTap,
    required this.buttonKey,
  });

  /// The "−" or "+" character shown.
  final String glyph;

  /// The label read by screen readers.
  final String semanticLabel;

  /// Called when tapped, or null to show the button disabled.
  final VoidCallback? onTap;

  /// Key used to target this button in tests.
  final Key buttonKey;

  /// Builds the circle and its glyph.
  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        key: buttonKey,
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: disabled ? AppColors.cardTint : AppColors.navy,
            shape: BoxShape.circle,
          ),
          child: Text(
            glyph,
            style: CalendarText.reminderStepper(
              disabled ? AppColors.textOnDisabled : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

/// The 118px button that expands the unit chip row.
class _UnitButton extends StatelessWidget {
  /// Builds the button.
  const _UnitButton({
    required this.label,
    required this.open,
    required this.onTap,
  });

  /// The current unit's label, e.g. "Days".
  final String label;

  /// Whether the chip row is currently expanded.
  final bool open;

  /// Called when tapped.
  final VoidCallback onTap;

  /// Builds the label and its up/down arrow.
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Reminder unit',
      child: GestureDetector(
        key: const ValueKey('reminder-unit'),
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: open ? AppColors.navy : AppColors.borderLight,
              width: 2,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: CalendarText.reminderUnit),
              ),
              Icon(
                open ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One unit in the inline row. A [blocked] chip is dimmed and inert.
class _UnitChip extends StatelessWidget {
  /// Builds the chip.
  const _UnitChip({
    required this.label,
    required this.selected,
    required this.blocked,
    required this.onTap,
  });

  /// The unit's label, e.g. "Days".
  final String label;

  /// Whether this is the current unit.
  final bool selected;

  /// Whether choosing this unit would put the reminder in the past.
  final bool blocked;

  /// Called when tapped. Ignored while [blocked].
  final VoidCallback onTap;

  /// Builds the chip, colored by its selected/blocked/plain state.
  @override
  Widget build(BuildContext context) {
    final Color background = selected
        ? AppColors.navy
        : (blocked ? AppColors.surfaceMuted : Colors.white);
    final Color ink = selected
        ? Colors.white
        : (blocked ? AppColors.textOnDisabled : AppColors.disabledMuted);
    final Color edge = selected
        ? AppColors.navy
        : (blocked ? AppColors.cardTint : AppColors.borderDefault);

    return Semantics(
      button: true,
      enabled: !blocked,
      selected: selected,
      child: GestureDetector(
        key: ValueKey('reminder-unit-chip-$label'),
        onTap: blocked ? null : onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: edge, width: 2),
          ),
          child: Text(label, style: CalendarText.reminderUnitChip(ink)),
        ),
      ),
    );
  }
}

/// The grey / green / red note under the reminder controls.
class _NoteBox extends StatelessWidget {
  /// Builds the note for [state].
  const _NoteBox({
    required this.state,
    required this.amount,
    required this.unit,
  });

  /// Which message and colors to show.
  final ReminderNoteState state;

  /// The current lead-time amount, used in the message text.
  final int amount;

  /// The current lead-time unit, used in the message text.
  final ReminderUnit unit;

  /// Picks the background, ink, icon, and message for [state], then
  /// builds the icon and text row.
  @override
  Widget build(BuildContext context) {
    final (background, ink, icon, message) = switch (state) {
      ReminderNoteState.amountOutOfRange => (
        AppColors.errorBannerBackground,
        AppColors.errorBannerBody,
        Icons.error_outline,
        kReminderAmountRangeMessage,
      ),
      ReminderNoteState.awaitingDateTime => (
        AppColors.surfaceMuted,
        AppColors.textSecondary,
        Icons.check,
        'Pick a date and time and we will check this reminder against them.',
      ),
      ReminderNoteState.valid => (
        AppColors.successBackgroundStrong,
        AppColors.successDark,
        Icons.check,
        formatReminderConfirmMessage(amount, unit),
      ),
      ReminderNoteState.passed => (
        AppColors.errorBannerBackground,
        AppColors.errorBannerBody,
        Icons.error_outline,
        formatReminderPassedMessage(amount, unit),
      ),
    };

    return Container(
      key: const ValueKey('reminder-note'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 15, color: ink),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: CalendarText.reminderNote(ink)),
          ),
        ],
      ),
    );
  }
}
