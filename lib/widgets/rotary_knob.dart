import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/soundwebs_theme.dart';

class RotaryKnob extends StatefulWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final String Function(double) valueLabel;
  final ValueChanged<double> onChanged;
  final double size;
  final bool colorfulArcs;

  const RotaryKnob({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.valueLabel,
    required this.onChanged,
    this.size = 92,
    this.colorfulArcs = true,
  });

  @override
  State<RotaryKnob> createState() => _RotaryKnobState();
}

class _RotaryKnobState extends State<RotaryKnob> {
  double? _lastAngle;
  bool _atDetent = false;

  double _angleAt(Offset pos) {
    final c = widget.size / 2;
    return math.atan2(pos.dy - c, pos.dx - c);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final norm = ((widget.value - widget.min) / (widget.max - widget.min)).clamp(0.0, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) => _lastAngle = _angleAt(d.localPosition),
          onPanUpdate: (d) {
            final c = Offset(widget.size / 2, widget.size / 2);
            final dist = (d.localPosition - c).distance;
            double deltaRatio;
            if (dist < 8.0 || _lastAngle == null) {
              deltaRatio = -d.delta.dy / 180.0;
              _lastAngle = _angleAt(d.localPosition);
            } else {
              final cur = _angleAt(d.localPosition);
              var da = cur - _lastAngle!;
              while (da > math.pi) da -= 2 * math.pi;
              while (da < -math.pi) da += 2 * math.pi;
              _lastAngle = cur;
              // Full 270-degree sweep (1.5 * pi) + smooth sensitivity
              deltaRatio = da / (math.pi * 1.5);
            }
            var next = (widget.value + deltaRatio * (widget.max - widget.min)).clamp(widget.min, widget.max);
            final tol = (widget.max - widget.min) * 0.015;
            if ((next - widget.defaultValue).abs() <= tol) {
              next = widget.defaultValue;
              if (!_atDetent) {
                HapticFeedback.selectionClick();
                _atDetent = true;
              }
            } else {
              _atDetent = false;
            }
            widget.onChanged(next);
          },
          onPanEnd: (_) {
            _lastAngle = null;
            _atDetent = false;
          },
          onDoubleTap: () {
            HapticFeedback.selectionClick();
            widget.onChanged(widget.defaultValue);
          },
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: CustomPaint(
              painter: _KnobPainter(norm, cs.primary, cs.secondary, widget.colorfulArcs),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: SwTheme.textSecondary),
        ),
        Text(
          widget.valueLabel(widget.value),
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
        ),
      ],
    );
  }
}

class _KnobPainter extends CustomPainter {
  final double norm;
  final Color primary;
  final Color secondary;
  final bool colorfulArcs;
  _KnobPainter(this.norm, this.primary, this.secondary, this.colorfulArcs);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.43;
    const startAngle = math.pi * 0.75;
    const sweepTotal = math.pi * 1.5;

    // Outer scale tick marks (Dais Dark knob dial notches)
    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    const tickCount = 21;
    for (int i = 0; i <= tickCount; i++) {
      final t = i / tickCount;
      final a = startAngle + sweepTotal * t;
      final r1 = radius + 4.0;
      final r2 = radius + (i % 5 == 0 ? 7.5 : 5.5);
      canvas.drawLine(
        Offset(center.dx + math.cos(a) * r1, center.dy + math.sin(a) * r1),
        Offset(center.dx + math.cos(a) * r2, center.dy + math.sin(a) * r2),
        tickPaint,
      );
    }

    // Track arc
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, sweepTotal, false, trackPaint);

    // Active colorful or dynamic arc
    final arcColors = colorfulArcs
        ? const [
            Color(0xFFBD93F9),
            Color(0xFF8BE9FD),
            Color(0xFF50FA7B),
            Color(0xFFFFB86C),
            Color(0xFFFF6B8B),
          ]
        : [secondary, primary];

    final activePaint = Paint()
      ..shader = SweepGradient(
        startAngle: startAngle,
        endAngle: startAngle + sweepTotal,
        colors: arcColors,
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;
    if (norm > 0.005) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, sweepTotal * norm, false, activePaint);
    }

    // Dais Dark recessed knob_hole_selector + raised inner cap
    canvas.drawCircle(center, radius * 0.74, Paint()..color = const Color(0xFF121218));
    canvas.drawCircle(
      center,
      radius * 0.74,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawCircle(
      center,
      radius * 0.58,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.3),
          colors: [const Color(0xFF282834), const Color(0xFF17171F)],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 0.58)),
    );

    // Indicator needle + glowing thumb dot
    final angle = startAngle + sweepTotal * norm;
    final dotColor = colorfulArcs ? Color.lerp(const Color(0xFF8BE9FD), const Color(0xFFFF6B8B), norm)! : primary;
    final lineStart = Offset(
      center.dx + math.cos(angle) * radius * 0.25,
      center.dy + math.sin(angle) * radius * 0.25,
    );
    final lineEnd = Offset(
      center.dx + math.cos(angle) * radius * 0.50,
      center.dy + math.sin(angle) * radius * 0.50,
    );
    canvas.drawLine(
      lineStart,
      lineEnd,
      Paint()
        ..color = dotColor
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _KnobPainter old) =>
      old.norm != norm || old.primary != primary || old.secondary != secondary || old.colorfulArcs != colorfulArcs;
}
