import 'package:flutter/material.dart';
import '../theme/soundwebs_theme.dart';

class EqCurveView extends StatelessWidget {
  final List<double> gains;
  final double peakL;
  final double peakR;
  final bool enabled;

  const EqCurveView({
    super.key,
    required this.gains,
    required this.peakL,
    required this.peakR,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 112,
      width: double.infinity,
      child: CustomPaint(
        painter: _EqCurvePainter(gains, peakL, peakR, enabled, cs.primary, cs.secondary),
      ),
    );
  }
}

class _EqCurvePainter extends CustomPainter {
  final List<double> gains;
  final double peakL;
  final double peakR;
  final bool enabled;
  final Color primary;
  final Color secondary;

  _EqCurvePainter(this.gains, this.peakL, this.peakR, this.enabled, this.primary, this.secondary);

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), gridPaint);

    if (gains.isEmpty) return;
    final pts = <Offset>[];
    final stepX = size.width / (gains.length - 1);
    for (int i = 0; i < gains.length; i++) {
      final norm = (gains[i] / 15.0).clamp(-1.0, 1.0);
      pts.add(Offset(i * stepX, midY - norm * (size.height * 0.42)));
    }

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final cx = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final accent = enabled ? primary : SwTheme.textMuted;
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [accent.withValues(alpha: 0.28), Colors.transparent],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    canvas.drawPath(
      linePath,
      Paint()
        ..shader = LinearGradient(colors: [secondary, accent])
            .createShader(Rect.fromLTWH(0, 0, size.width, size.height))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    final dotPaint = Paint()..color = SwTheme.textPrimary.withValues(alpha: 0.9);
    for (final p in pts) {
      canvas.drawCircle(p, 2.2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _EqCurvePainter old) => true;
}
