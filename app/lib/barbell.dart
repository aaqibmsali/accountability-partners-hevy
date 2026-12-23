import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'theme.dart';

/// The week as a barbell. Each side has as many plates as that person's goal,
/// and one is loaded for every day they train. The streak sits in the middle.
class Barbell extends StatelessWidget {
  const Barbell({
    super.key,
    required this.streak,
    required this.me,
    this.partner,
  });

  final int streak;
  final PersonWeek me;
  final PersonWeek? partner;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: '$streak week streak',
      excludeSemantics: true,
      child: SizedBox(
        height: 132,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: still ? Duration.zero : const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
          builder: (context, progress, child) => CustomPaint(
            painter: _BarbellPainter(me, partner, progress),
            child: child,
          ),
          // Already as large as the drawing allows.
          child: MediaQuery.withNoTextScaling(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('$streak', style: display.copyWith(fontSize: 76)),
                  Text(
                    streak == 1 ? 'week' : 'weeks',
                    style: const TextStyle(fontSize: 15, height: 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarbellPainter extends CustomPainter {
  _BarbellPainter(this.me, this.partner, this.progress);

  static const _middle = 112.0;
  static const _gap = 4.0;
  static const _tallest = 124.0;

  final PersonWeek me;
  final PersonWeek? partner;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final side = (size.width - _middle) / 2;
    final plate = min(16.0, (side - 14) / 7 - _gap);
    final bar = Paint()..color = steel;
    for (final left in [0.0, size.width - side]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, y - 4, side, 8),
          const Radius.circular(2),
        ),
        bar,
      );
    }
    _plates(canvas, me, myColor, y, side, -1, plate);
    if (partner case final partner?) {
      _plates(canvas, partner, partnerColor, y, size.width - side, 1, plate);
    }
  }

  void _plates(
    Canvas canvas,
    PersonWeek week,
    Color color,
    double y,
    double inner,
    int direction,
    double width,
  ) {
    for (var i = 0; i < (week.goal ?? 0); i++) {
      final height = _tallest - i * 11;
      final near = inner + direction * i * (width + _gap);
      // Loaded plates slide in from the end of the bar.
      final loaded = i < week.trained;
      final slide = loaded ? direction * (1 - progress) * 24 : 0.0;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(near + direction * width / 2 + slide, y),
          width: width,
          height: height,
        ),
        const Radius.circular(3),
      );
      if (loaded) {
        canvas.drawRRect(rect, Paint()..color = color);
      } else {
        canvas
          ..drawRRect(rect, Paint()..color = Colors.white)
          ..drawRRect(
            rect.deflate(0.75),
            Paint()
              ..color = color.withValues(alpha: 0.55)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5,
          );
      }
    }
  }

  @override
  bool shouldRepaint(_BarbellPainter old) =>
      old.progress != progress || old.me != me || old.partner != partner;
}

/// One person's name, progress and trained days.
class PersonDays extends StatelessWidget {
  const PersonDays({
    super.key,
    required this.name,
    required this.week,
    required this.color,
    this.alignEnd = false,
  });

  final String name;
  final PersonWeek week;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final goal = week.goal;
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
        Text(
          goal == null
              ? 'No goal yet'
              : '${week.trained} of $goal ${goal == 1 ? 'day' : 'days'}',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        Semantics(
          label: _spoken,
          excludeSemantics: true,
          child: MediaQuery.withNoTextScaling(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, letter) in 'MTWTFSS'.characters.indexed)
                    Container(
                      width: 18,
                      height: 24,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: week.days[i] ? color : chalk,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        letter,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1,
                          fontWeight: FontWeight.w600,
                          color: week.days[i] ? Colors.white : muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String get _spoken {
    const names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final trained = [
      for (final (i, day) in names.indexed)
        if (week.days[i]) day,
    ];
    return trained.isEmpty
        ? 'No training days yet'
        : 'Trained ${trained.join(', ')}';
  }
}
