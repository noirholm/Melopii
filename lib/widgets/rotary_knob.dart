import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/melopii_theme.dart';

class _EagerKnobPanRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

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
  final Color? animeColor;

  const RotaryKnob({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.valueLabel,
    required this.onChanged,
    this.size = 152,
    this.colorfulArcs = true,
    this.animeColor,
  });

  @override
  State<RotaryKnob> createState() => _RotaryKnobState();
}

class _RotaryKnobState extends State<RotaryKnob> {
  double? _lastAngle;
  double? _dragValue;
  bool _atDetent = false;
  int _lastNotifyMs = 0;

  double _angleAt(Offset pos) {
    final c = widget.size / 2;
    return math.atan2(pos.dy - c, pos.dx - c);
  }

  void _onStart(Offset pos) {
    _dragValue = widget.value;
    _lastAngle = _angleAt(pos);
    _lastNotifyMs = 0;
  }

  void _onUpdate(Offset pos, Offset delta) {
    final curVal = _dragValue ?? widget.value;
    final c = Offset(widget.size / 2, widget.size / 2);
    final dist = (pos - c).distance;
    double deltaRatio;
    if (dist < 10.0 || _lastAngle == null) {
      deltaRatio = -delta.dy / 170.0;
      _lastAngle = _angleAt(pos);
    } else {
      final cur = _angleAt(pos);
      var da = cur - _lastAngle!;
      while (da > math.pi) {
        da -= 2 * math.pi;
      }
      while (da < -math.pi) {
        da += 2 * math.pi;
      }
      _lastAngle = cur;
      deltaRatio = da / (math.pi * 1.65);
    }
    var next = (curVal + deltaRatio * (widget.max - widget.min)).clamp(widget.min, widget.max);
    final tol = (widget.max - widget.min) * 0.012;
    if ((next - widget.defaultValue).abs() <= tol) {
      next = widget.defaultValue;
      if (!_atDetent) {
        HapticFeedback.selectionClick();
        _atDetent = true;
      }
    } else {
      _atDetent = false;
    }
    setState(() => _dragValue = next);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastNotifyMs >= 36) {
      _lastNotifyMs = now;
      widget.onChanged(next);
    }
  }

  void _finishDrag() {
    final v = _dragValue;
    setState(() {
      _dragValue = null;
      _lastAngle = null;
      _atDetent = false;
    });
    if (v != null) widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final displayVal = _dragValue ?? widget.value;
    final norm = ((displayVal - widget.min) / (widget.max - widget.min)).clamp(0.0, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(4),
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              _EagerKnobPanRecognizer: GestureRecognizerFactoryWithHandlers<_EagerKnobPanRecognizer>(
                () => _EagerKnobPanRecognizer(),
                (_EagerKnobPanRecognizer instance) {
                  instance
                    ..onStart = ((d) => _onStart(d.localPosition))
                    ..onUpdate = ((d) => _onUpdate(d.localPosition, d.delta))
                    ..onEnd = ((_) => _finishDrag())
                    ..onCancel = (() => _finishDrag());
                },
              ),
              DoubleTapGestureRecognizer: GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
                () => DoubleTapGestureRecognizer(),
                (DoubleTapGestureRecognizer instance) {
                  instance.onDoubleTap = () {
                    HapticFeedback.selectionClick();
                    setState(() => _dragValue = null);
                    widget.onChanged(widget.defaultValue);
                  };
                },
              ),
            },
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: RepaintBoundary(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: norm),
                  duration: Duration(milliseconds: _dragValue == null ? 110 : 0),
                  curve: Curves.easeOutCubic,
                  builder: (_, animNorm, _) => CustomPaint(
                    painter: _KnobPainter(
                      animNorm,
                      widget.animeColor ?? cs.primary,
                      cs.secondary,
                      widget.colorfulArcs,
                      widget.animeColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: SwTheme.textSecondary),
        ),
        Text(
          widget.valueLabel(displayVal),
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.primary),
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
  final Color? animeColor;
  _KnobPainter(this.norm, this.primary, this.secondary, this.colorfulArcs, this.animeColor);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.41;
    const startAngle = math.pi * 0.5;
    const sweepTotal = math.pi * 2.0;

    final tone = animeColor ?? (colorfulArcs ? const Color(0xFFFF8FAB) : primary);
    final toneSoft = Color.lerp(tone, Colors.white, 0.35)!;

    // Cute soft outer scale dots around 360°
    const tickCount = 20;
    for (int i = 0; i < tickCount; i++) {
      final t = i / tickCount;
      final a = startAngle + sweepTotal * t;
      final r = radius + 6.0;
      final activeDot = t <= norm + 0.01;
      canvas.drawCircle(
        Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r),
        i % 5 == 0 ? 1.8 : 1.1,
        Paint()..color = activeDot ? tone.withValues(alpha: 0.72) : Colors.white.withValues(alpha: 0.14),
      );
    }

    // Track arc (bold)
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.11)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, sweepTotal, false, trackPaint);

    // Bold Anime Pastel Glow + Arc
    if (norm > 0.005) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepTotal * norm,
        false,
        Paint()
          ..color = tone.withValues(alpha: 0.24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14.0
          ..strokeCap = StrokeCap.round,
      );
      final activePaint = Paint()
        ..shader = SweepGradient(
          startAngle: startAngle,
          endAngle: startAngle + sweepTotal,
          colors: [tone.withValues(alpha: 0.60), tone, toneSoft],
        ).createShader(Rect.fromCircle(center: center, radius: radius))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.5
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, sweepTotal * norm, false, activePaint);
    }

    // Bold recessed ring + chunky glossy dome cap
    canvas.drawCircle(center, radius * 0.72, Paint()..color = const Color(0xFF12121C));
    canvas.drawCircle(
      center,
      radius * 0.72,
      Paint()
        ..color = tone.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    canvas.drawCircle(
      center,
      radius * 0.58,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.35),
          colors: [
            Color.lerp(const Color(0xFF34344A), tone, 0.22)!,
            const Color(0xFF181826),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 0.58)),
    );

    // Bold indicator bar + glowing tip
    final angle = startAngle + sweepTotal * norm;
    final lineStart = Offset(
      center.dx + math.cos(angle) * radius * 0.16,
      center.dy + math.sin(angle) * radius * 0.16,
    );
    final lineEnd = Offset(
      center.dx + math.cos(angle) * radius * 0.45,
      center.dy + math.sin(angle) * radius * 0.45,
    );
    canvas.drawLine(
      lineStart,
      lineEnd,
      Paint()
        ..color = toneSoft
        ..strokeWidth = 4.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(lineEnd, 3.8, Paint()..color = tone);
  }

  @override
  bool shouldRepaint(covariant _KnobPainter old) =>
      old.norm != norm ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.colorfulArcs != colorfulArcs ||
      old.animeColor != animeColor;
}
