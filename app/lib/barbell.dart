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
    required this.partner,
  });

  final int streak;
  final PersonWeek me;
  final PersonWeek partner;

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
                  Text(
                    '$streak',
                    style: const TextStyle(
                      fontSize: 60,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    streak == 1 ? 'week' : 'weeks',
                    style: const TextStyle(fontSize: 16),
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
  final PersonWeek partner;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final side = (size.width - _middle) / 2;
    final plate = min(16.0, (side - 14) / 7 - _gap);
    final bar = Paint()..color = const Color(0xFF5A5F6B);
    for (final left in [0.0, size.width - side]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, y - 4, side, 8),
          const Radius.circular(2),
        ),
        bar,
      );
    }
    _plates(canvas, me, blue, y, side, -1, plate);
    _plates(canvas, partner, Colors.white, y, size.width - side, 1, plate);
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
      final near = inner + direction * i * (width + _gap);
      // Loaded plates slide in from the end of the bar.
      final loaded = i < week.trained;
      final slide = loaded ? direction * (1 - progress) * 24 : 0.0;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(near + direction * width / 2 + slide, y),
          width: width,
          height: _tallest - i * 11,
        ),
        const Radius.circular(3),
      );
      if (loaded) {
        canvas.drawRRect(rect, Paint()..color = color);
      } else {
        canvas
          ..drawRRect(rect, Paint()..color = navy)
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
