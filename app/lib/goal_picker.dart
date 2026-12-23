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
      Text(
        'How many days a week will you train?',
        style: display.copyWith(fontSize: 34),
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          for (var days = 1; days <= 7; days++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _DayButton(
                  days: days,
                  selected: days == _days,
                  onTap: () => setState(() => _days = days),
                ),
              ),
            ),
        ],
      ),
      if (widget.note case final note?) ...[
        const SizedBox(height: 16),
        Text(note, style: Theme.of(context).textTheme.bodySmall),
      ],
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save goal'),
        ),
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
      color: selected ? myColor : chalk,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: SizedBox(
          height: 72,
          child: Center(
            child: Text(
              '$days',
              style: display.copyWith(
                fontSize: 30,
                color: selected ? Colors.white : ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
