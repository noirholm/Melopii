import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/soundwebs_theme.dart';

class EqCurveView extends StatelessWidget {
  final List<double> gains;
  final List<double> spectrum;
  final double peakL;
  final double peakR;
  final double phase;
  final bool enabled;

  const EqCurveView({
    super.key,
    required this.gains,
    this.spectrum = const [],
    required this.peakL,
    required this.peakR,
    this.phase = 0.0,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: SizedBox(
        height: 124,
        width: double.infinity,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: CustomPaint(
            painter: _EqCurvePainter(
              gains,
              spectrum,
              peakL,
              peakR,
              phase,
              enabled,
              cs.primary,
              cs.secondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _EqCurvePainter extends CustomPainter {
  final List<double> gains;
  final List<double> spectrum;
  final double peakL;
  final double peakR;
  final double phase;
  final bool enabled;
  final Color primary;
  final Color secondary;

  _EqCurvePainter(
    this.gains,
    this.spectrum,
    this.peakL,
    this.peakR,
    this.phase,
    this.enabled,
    this.primary,
    this.secondary,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.52;
    final energy = ((peakL + peakR) * 0.5).clamp(0.0, 1.0);
    final accent = enabled ? primary : SwTheme.textMuted;
    final sec = enabled ? secondary : SwTheme.textMuted;

    // Soft ambient background glow
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: 0.06 + energy * 0.06),
            Colors.transparent,
          ],
        ).createShader(Offset.zero & size),
    );

    // Subtle horizontal 0dB guide line
    canvas.drawLine(
      Offset(0, midY),
      Offset(size.width, midY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.07)
        ..strokeWidth = 1,
    );

    // Cute live bouncing spectrum capsules behind the EQ curve
    const barCount = 28;
    final barSlot = size.width / barCount;
    final barW = (barSlot * 0.52).clamp(3.0, 7.0);
    for (int i = 0; i < barCount; i++) {
      final specIdx = spectrum.isEmpty
          ? 0
          : ((i / barCount) * spectrum.length).floor().clamp(0, spectrum.length - 1);
      final raw = spectrum.isEmpty
          ? (0.08 + 0.04 * math.sin(phase * 1.4 + i * 0.45))
          : spectrum[specIdx].clamp(0.0, 1.0);
      final amp = enabled ? (raw * 0.85 + energy * 0.15).clamp(0.04, 1.0) : raw * 0.25;
      final h = (4.0 + amp * (size.height * 0.52)).clamp(4.0, size.height - 10);
      final x = i * barSlot + barSlot * 0.5;
      final t = i / (barCount - 1);
      final barCol = Color.lerp(sec, accent, t)!.withValues(alpha: enabled ? (0.16 + amp * 0.24) : 0.08);
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x - barW / 2, size.height - h, barW, h),
        Radius.circular(barW / 2),
      );
      canvas.drawRRect(r, Paint()..color = barCol);
    }

    if (gains.isEmpty) return;

    final pts = <Offset>[];
    final padX = 10.0;
    final usableW = (size.width - padX * 2).clamp(10.0, size.width);
    final stepX = usableW / (gains.length - 1);
    for (int i = 0; i < gains.length; i++) {
      final norm = (gains[i] / 15.0).clamp(-1.0, 1.0);
      final bounce = enabled ? math.sin(phase * 2.2 + i * 0.7) * energy * 3.0 : 0.0;
      final y = (midY - norm * (size.height * 0.36) - bounce).clamp(10.0, size.height - 10.0);
      pts.add(Offset(padX + i * stepX, y));
    }

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final cx = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: enabled ? 0.28 + energy * 0.14 : 0.10),
            Colors.transparent,
          ],
        ).createShader(Offset.zero & size),
    );

    // Outer soft glow on curve
    if (enabled) {
      canvas.drawPath(
        linePath,
        Paint()
          ..shader = LinearGradient(colors: [sec, accent]).createShader(Offset.zero & size)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.0
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }

    // Crisp main curve
    canvas.drawPath(
      linePath,
      Paint()
        ..shader = LinearGradient(colors: [sec, accent]).createShader(Offset.zero & size)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    // Cute glowing band nodes
    for (int i = 0; i < pts.length; i++) {
      final p = pts[i];
      final nodeR = 2.8 + (enabled ? energy * 1.4 : 0.0);
      if (enabled) {
        canvas.drawCircle(
          p,
          nodeR + 3.0,
          Paint()..color = accent.withValues(alpha: 0.24 + energy * 0.20),
        );
      }
      canvas.drawCircle(p, nodeR, Paint()..color = Colors.white.withValues(alpha: enabled ? 0.95 : 0.45));
    }
  }

  @override
  bool shouldRepaint(covariant _EqCurvePainter old) =>
      old.peakL != peakL ||
      old.peakR != peakR ||
      old.phase != phase ||
      old.enabled != enabled ||
      old.primary != primary ||
      old.gains != gains;
}
