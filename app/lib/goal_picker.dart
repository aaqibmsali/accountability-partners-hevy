import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Picks a number of days, 1 to 7.
class GoalPicker extends StatefulWidget {
  const GoalPicker({
    super.key,
    required this.initial,
    required this.onSave,
    this.note,
  });

  final int initial;
  final Future<void> Function(int days) onSave;
  final String? note;

  @override
  State<GoalPicker> createState() => _GoalPickerState();
}

class _GoalPickerState extends State<GoalPicker> {
  late int _days = widget.initial;
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    await widget.onSave(_days);
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        spacing: 6,
        children: [
          for (var days = 1; days <= 7; days++)
            Expanded(
              child: _DayButton(
                days: days,
                selected: days == _days,
                onTap: () => setState(() => _days = days),
              ),
            ),
        ],
      ),
      if (widget.note case final note?) ...[
        const SizedBox(height: 16),
        Text(note, style: label.copyWith(fontSize: 14, height: 1.4)),
      ],
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Save goal'),
      ),
    ],
  );
}

class _DayButton extends StatelessWidget {
  const _DayButton({
    required this.days,
    required this.selected,
    required this.onTap,
  });

  final int days;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: '$days ${days == 1 ? 'day' : 'days'}',
    excludeSemantics: true,
    child: Material(
      color: selected ? blue : raised,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Center(
            child: Text(
              '$days',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    ),
  );
}
