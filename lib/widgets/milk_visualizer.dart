import 'dart:math' as math;
import 'package:flutter/material.dart';

enum VisAutoMode {
  off,
  random,
  linear,
  followMusic;

  String get label => switch (this) {
        VisAutoMode.off => 'Manual',
        VisAutoMode.random => 'Random',
        VisAutoMode.linear => 'Linear',
        VisAutoMode.followMusic => 'Follow Track',
      };

  IconData get icon => switch (this) {
        VisAutoMode.off => Icons.lock_outline_rounded,
        VisAutoMode.random => Icons.shuffle_rounded,
        VisAutoMode.linear => Icons.trending_flat_rounded,
        VisAutoMode.followMusic => Icons.music_note_rounded,
      };
}

enum VisStyle {
  radialMandala,
  spectrumBars,
  oscilloscope,
  spiralVortex,
  starburst,
  kaleidoscope,
  plasmaRibbon,
  mirrorHorizon;

  String get label => switch (this) {
        VisStyle.radialMandala => 'Radial Mandala',
        VisStyle.spectrumBars => 'Spectrum Bars',
        VisStyle.oscilloscope => 'Oscilloscope',
        VisStyle.spiralVortex => 'Spiral Vortex',
        VisStyle.starburst => 'Starburst',
        VisStyle.kaleidoscope => 'Kaleidoscope',
        VisStyle.plasmaRibbon => 'Plasma Ribbon',
        VisStyle.mirrorHorizon => 'Mirror Horizon',
      };
}

class MilkPresetConfig {
  final String name;
  final VisStyle style;
  final int waveMode;
  final Color waveColor;
  final Color outerColor;
  final double rot;
  final double zoom;
  final double warp;
  final double waveScale;
  final double waveAlpha;
  final double waveParam;
  final double warpSpeed;
  final bool waveDots;
  final bool waveThick;
  final bool additiveWaves;

  const MilkPresetConfig({
    required this.name,
    this.style = VisStyle.radialMandala,
    this.waveMode = 0,
    this.waveColor = const Color(0xFFC5C0FF),
    this.outerColor = const Color(0xFF8CD1E6),
    this.rot = 0.015,
    this.zoom = 1.01,
    this.warp = 0.25,
    this.waveScale = 1.0,
    this.waveAlpha = 0.85,
    this.waveParam = 0.0,
    this.warpSpeed = 1.0,
    this.waveDots = false,
    this.waveThick = false,
    this.additiveWaves = false,
  });

  factory MilkPresetConfig.fromMap(Map<dynamic, dynamic> m) {
    Color rgb(String rKey, String gKey, String bKey, Color fallback) {
      final r = ((m[rKey] as num?)?.toDouble() ?? fallback.r).clamp(0.0, 1.0);
      final g = ((m[gKey] as num?)?.toDouble() ?? fallback.g).clamp(0.0, 1.0);
      final b = ((m[bKey] as num?)?.toDouble() ?? fallback.b).clamp(0.0, 1.0);
      return Color.fromARGB(255, (r * 255).round(), (g * 255).round(), (b * 255).round());
    }

    final wm = (m['waveMode'] as num?)?.toInt() ?? 0;
    return MilkPresetConfig(
      name: m['name'] as String? ?? 'Ambient Flow',
      style: VisStyle.values[wm.abs() % VisStyle.values.length],
      waveMode: wm,
      waveColor: rgb('waveR', 'waveG', 'waveB', const Color(0xFFC5C0FF)),
      outerColor: rgb('obR', 'obG', 'obB', const Color(0xFF8CD1E6)),
      rot: (m['rot'] as num?)?.toDouble() ?? 0.015,
      zoom: (m['zoom'] as num?)?.toDouble() ?? 1.01,
      warp: (m['warp'] as num?)?.toDouble() ?? 0.25,
      waveScale: (m['waveScale'] as num?)?.toDouble() ?? 1.0,
      waveAlpha: (m['waveAlpha'] as num?)?.toDouble() ?? 0.85,
      waveParam: (m['waveParam'] as num?)?.toDouble() ?? 0.0,
      warpSpeed: (m['warpSpeed'] as num?)?.toDouble() ?? 1.0,
      waveDots: (m['waveDots'] as bool?) ?? false,
      waveThick: (m['waveThick'] as bool?) ?? false,
      additiveWaves: (m['additiveWaves'] as bool?) ?? false,
    );
  }
}

class MilkVisualizerView extends StatelessWidget {
  final List<double> spectrum;
  final double phase;
  final MilkPresetConfig preset;
  final Color primary;
  final Color secondary;
  final bool enabled;
  final bool outerRingMode;

  const MilkVisualizerView({
    super.key,
    required this.spectrum,
    required this.phase,
    required this.preset,
    required this.primary,
    required this.secondary,
    required this.enabled,
    this.outerRingMode = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _MilkPainter(
            spectrum: spectrum,
            phase: phase,
            preset: preset,
            primary: primary,
            secondary: secondary,
            outerRingMode: outerRingMode,
          ),
        ),
      ),
    );
  }
}

class _MilkPainter extends CustomPainter {
  final List<double> spectrum;
  final double phase;
  final MilkPresetConfig preset;
  final Color primary;
  final Color secondary;
  final bool outerRingMode;

  _MilkPainter({
    required this.spectrum,
    required this.phase,
    required this.preset,
    required this.primary,
    required this.secondary,
    this.outerRingMode = false,
  });

  Color get _c1 => Color.lerp(primary, preset.waveColor, 0.58)!;
  Color get _c2 => Color.lerp(secondary, preset.outerColor, 0.58)!;
  double get _strokeW => preset.waveThick ? 3.2 : 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (spectrum.isEmpty || size.isEmpty) return;
    final bass = (spectrum.take(6).fold<double>(0, (a, b) => a + b) / 6.0).clamp(0.0, 1.0);
    final mid = (spectrum.skip(6).take(14).fold<double>(0, (a, b) => a + b) / 14.0).clamp(0.0, 1.0);
    final high = (spectrum.skip(20).fold<double>(0, (a, b) => a + b) / math.max(1, spectrum.length - 20)).clamp(0.0, 1.0);

    if (outerRingMode) {
      _paintDiscWrap(canvas, size, bass, mid, high);
      return;
    }

    switch (preset.style) {
      case VisStyle.radialMandala:
        _paintRadialMandala(canvas, size, bass, mid);
      case VisStyle.spectrumBars:
        _paintSpectrumBars(canvas, size, bass);
      case VisStyle.oscilloscope:
        _paintOscilloscope(canvas, size, bass, mid);
      case VisStyle.spiralVortex:
        _paintSpiralVortex(canvas, size, bass, mid);
      case VisStyle.starburst:
        _paintStarburst(canvas, size, bass, high);
      case VisStyle.kaleidoscope:
        _paintKaleidoscope(canvas, size, bass, mid);
      case VisStyle.plasmaRibbon:
        _paintPlasmaRibbon(canvas, size, bass, mid);
      case VisStyle.mirrorHorizon:
        _paintMirrorHorizon(canvas, size, bass, mid);
    }
  }

  void _paintDiscWrap(Canvas canvas, Size size, double bass, double mid, double high) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final discR = (math.min(size.width, size.height) - 56.0) * 0.5 + 2.0;
    final n = spectrum.length;
    final rotOff = phase * (0.7 + preset.rot * 16.0);

    switch (preset.style) {
      case VisStyle.spectrumBars:
        final paint = Paint()..strokeCap = StrokeCap.round..strokeWidth = 3.2;
        for (int i = 0; i < n; i++) {
          final a = (i / n) * math.pi * 2 + rotOff * 0.5;
          final len = discR + 3.0 + spectrum[i] * 24.0 * preset.waveScale + bass * 5.0;
          paint.color = Color.lerp(_c1, _c2, i / n)!.withValues(alpha: 0.90);
          canvas.drawLine(
            Offset(center.dx + math.cos(a) * (discR + 2.0), center.dy + math.sin(a) * (discR + 2.0)),
            Offset(center.dx + math.cos(a) * len, center.dy + math.sin(a) * len),
            paint,
          );
        }
      case VisStyle.mirrorHorizon:
        final outP = Paint()..strokeCap = StrokeCap.round..strokeWidth = 2.6;
        final inP = Paint()..strokeCap = StrokeCap.round..strokeWidth = 2.2;
        for (int i = 0; i < n; i++) {
          final a = (i / n) * math.pi * 2 + rotOff * 0.3;
          final h = spectrum[i] * 20.0 * preset.waveScale + bass * 4.0;
          outP.color = _c1.withValues(alpha: 0.88);
          inP.color = _c2.withValues(alpha: 0.55);
          canvas.drawLine(
            Offset(center.dx + math.cos(a) * (discR + 2.0), center.dy + math.sin(a) * (discR + 2.0)),
            Offset(center.dx + math.cos(a) * (discR + 3.0 + h), center.dy + math.sin(a) * (discR + 3.0 + h)),
            outP,
          );
          canvas.drawLine(
            Offset(center.dx + math.cos(a) * (discR - 1.0), center.dy + math.sin(a) * (discR - 1.0)),
            Offset(center.dx + math.cos(a) * (discR - 2.0 - h * 0.55), center.dy + math.sin(a) * (discR - 2.0 - h * 0.55)),
            inP,
          );
        }
      case VisStyle.starburst:
        final rayPaint = Paint()..strokeCap = StrokeCap.round..strokeWidth = 2.2;
        final tipPaint = Paint()..style = PaintingStyle.fill;
        for (int i = 0; i < n; i++) {
          final a = (i / n) * math.pi * 2 + rotOff;
          final r = discR + 4.0 + spectrum[i] * 26.0 * preset.waveScale + high * 6.0;
          final c = Color.lerp(_c1, _c2, (i % 8) / 7.0)!;
          rayPaint.color = c.withValues(alpha: 0.85);
          tipPaint.color = c;
          final tip = Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r);
          canvas.drawLine(
            Offset(center.dx + math.cos(a) * (discR + 2.0), center.dy + math.sin(a) * (discR + 2.0)),
            tip,
            rayPaint,
          );
          canvas.drawCircle(tip, 2.0, tipPaint);
        }
      case VisStyle.spiralVortex:
        for (int arm = 0; arm < 2; arm++) {
          final path = Path();
          for (int i = 0; i <= n; i++) {
            final idx = i % n;
            final t = i / n;
            final a = t * math.pi * 2 + rotOff + arm * math.pi;
            final r = discR + 3.0 + t * 14.0 + spectrum[idx] * 16.0 * preset.waveScale;
            final x = center.dx + math.cos(a) * r;
            final y = center.dy + math.sin(a) * r;
            if (i == 0) {
              path.moveTo(x, y);
            } else {
              path.lineTo(x, y);
            }
          }
          canvas.drawPath(
            path,
            Paint()
              ..color = (arm == 0 ? _c1 : _c2).withValues(alpha: 0.85)
              ..style = PaintingStyle.stroke
              ..strokeWidth = _strokeW + mid * 1.4
              ..strokeCap = StrokeCap.round,
          );
        }
      case VisStyle.kaleidoscope:
        final sides = 6 + (preset.waveMode.abs() % 4);
        for (int layer = 0; layer < 2; layer++) {
          final path = Path();
          final rot = phase * (layer == 0 ? 0.7 : -0.5);
          for (int i = 0; i <= sides; i++) {
            final a = rot + (i / sides) * math.pi * 2;
            final r = discR + 6.0 + layer * 8.0 + spectrum[(i * 5) % n] * 16.0 * preset.waveScale;
            final p = Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r);
            if (i == 0) {
              path.moveTo(p.dx, p.dy);
            } else {
              path.lineTo(p.dx, p.dy);
            }
          }
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = (layer == 0 ? _c1 : _c2).withValues(alpha: 0.82)
              ..style = PaintingStyle.stroke
              ..strokeWidth = _strokeW + bass * 1.4,
          );
        }
      case VisStyle.plasmaRibbon:
        for (int band = 0; band < 3; band++) {
          final path = Path();
          for (int i = 0; i <= n; i++) {
            final idx = i % n;
            final a = (idx / n) * math.pi * 2 + phase * (0.4 + band * 0.25);
            final wave = math.sin(a * (4 + band * 2) + phase * 2.4 * preset.warpSpeed) * (5.0 + bass * 7.0);
            final r = discR + 4.0 + band * 4.5 + spectrum[idx] * 13.0 * preset.waveScale + wave;
            final p = Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r);
            if (i == 0) {
              path.moveTo(p.dx, p.dy);
            } else {
              path.lineTo(p.dx, p.dy);
            }
          }
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = Color.lerp(_c1, _c2, band / 2.0)!.withValues(alpha: 0.78)
              ..style = PaintingStyle.stroke
              ..strokeWidth = _strokeW,
          );
        }
      case VisStyle.oscilloscope:
      case VisStyle.radialMandala:
        final path = Path();
        for (int i = 0; i <= n; i++) {
          final idx = i % n;
          final a = (idx / n) * math.pi * 2 + rotOff;
          final ripple = math.sin(a * (4 + (preset.waveMode % 5)) + phase * 2.8 * preset.warpSpeed) * (5.0 * preset.warp + 2.0);
          final r = discR + 4.0 + spectrum[idx] * 22.0 * preset.waveScale + bass * 6.0 + ripple;
          final p = Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r);
          if (i == 0) {
            path.moveTo(p.dx, p.dy);
          } else {
            path.lineTo(p.dx, p.dy);
          }
        }
        path.close();
        canvas.drawPath(
          path,
          Paint()
            ..color = _c1.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.0
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
        canvas.drawPath(
          path,
          Paint()
            ..shader = SweepGradient(colors: [_c1, _c2, _c1]).createShader(Rect.fromCircle(center: center, radius: discR + 26))
            ..style = PaintingStyle.stroke
            ..strokeWidth = _strokeW + high * 1.4,
        );
    }
  }

  void _paintRadialMandala(Canvas canvas, Size size, double bass, double mid) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final baseR = math.min(size.width, size.height) * (0.28 + bass * 0.12 * preset.waveScale);
    final auraPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          _c1.withValues(alpha: 0.28 * preset.waveAlpha),
          _c2.withValues(alpha: 0.10),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: baseR * 1.55));
    canvas.drawCircle(center, baseR * 1.55, auraPaint);

    final path = Path();
    final n = spectrum.length;
    for (int i = 0; i <= n; i++) {
      final idx = i % n;
      final angle = (idx / n) * math.pi * 2 + phase * (0.8 + preset.rot * 18.0);
      final energy = spectrum[idx];
      final warpOff = math.sin(angle * (3 + (preset.waveMode % 4)) + phase * 2.0 * preset.warpSpeed) * (9.0 * preset.warp);
      final r = baseR + energy * 42.0 * preset.waveScale + warpOff + mid * 10.0;
      final x = center.dx + math.cos(angle) * r;
      final y = center.dy + math.sin(angle) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = _c1.withValues(alpha: 0.72 * preset.waveAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _strokeW + bass * 2.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  void _paintSpectrumBars(Canvas canvas, Size size, double bass) {
    final n = math.min(32, spectrum.length);
    final padX = size.width * 0.08;
    final usableW = size.width - padX * 2;
    final slotW = usableW / n;
    final barW = math.max(3.0, slotW * 0.62);
    final baseY = size.height * 0.86;
    final maxH = size.height * 0.56;
    final paint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < n; i++) {
      final e = spectrum[(i * spectrum.length) ~/ n];
      final h = (e * maxH * preset.waveScale + bass * 10.0).clamp(6.0, maxH);
      final x = padX + i * slotW + (slotW - barW) * 0.5;
      final color = Color.lerp(_c1, _c2, i / math.max(1, n - 1))!;
      paint.color = color.withValues(alpha: 0.82 * preset.waveAlpha);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, baseY - h, barW, h), Radius.circular(barW * 0.5)),
        paint,
      );
    }
  }

  void _paintOscilloscope(Canvas canvas, Size size, double bass, double mid) {
    final n = spectrum.length;
    final cy = size.height * 0.5;
    final amp = size.height * 0.24 * preset.waveScale;
    final path = Path();
    for (int i = 0; i < n; i++) {
      final t = i / (n - 1);
      final x = t * size.width;
      final wave = math.sin(t * math.pi * (4 + (preset.waveMode % 5)) + phase * 3.0 * preset.warpSpeed);
      final y = cy + wave * (spectrum[i] * amp + mid * 18.0);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = _c1.withValues(alpha: 0.35 * preset.waveAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _strokeW + 4.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = _c2.withValues(alpha: 0.90 * preset.waveAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _strokeW + bass * 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintSpiralVortex(Canvas canvas, Size size, double bass, double mid) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final maxR = math.min(size.width, size.height) * 0.45;
    final path = Path();
    const steps = 96;
    for (int i = 0; i < steps; i++) {
      final t = i / (steps - 1);
      final spec = spectrum[(t * (spectrum.length - 1)).round()];
      final angle = t * math.pi * 6.0 + phase * (1.4 + preset.rot * 20.0);
      final r = t * maxR * (0.85 + bass * 0.25) + spec * 18.0 * preset.waveScale;
      final x = center.dx + math.cos(angle) * r;
      final y = center.dy + math.sin(angle) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = SweepGradient(colors: [_c1, _c2, _c1]).createShader(Rect.fromCircle(center: center, radius: maxR))
        ..style = PaintingStyle.stroke
        ..strokeWidth = _strokeW + mid * 2.0
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintStarburst(Canvas canvas, Size size, double bass, double high) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final n = spectrum.length;
    final innerR = math.min(size.width, size.height) * (0.12 + bass * 0.08);
    final maxLen = math.min(size.width, size.height) * 0.34 * preset.waveScale;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = preset.waveThick ? 3.4 : 2.2;

    for (int i = 0; i < n; i++) {
      final angle = (i / n) * math.pi * 2 + phase * (0.6 + preset.rot * 16.0);
      final len = innerR + spectrum[i] * maxLen + high * 12.0;
      paint.color = Color.lerp(_c1, _c2, (i % 8) / 7.0)!.withValues(alpha: 0.78 * preset.waveAlpha);
      canvas.drawLine(
        Offset(center.dx + math.cos(angle) * innerR, center.dy + math.sin(angle) * innerR),
        Offset(center.dx + math.cos(angle) * len, center.dy + math.sin(angle) * len),
        paint,
      );
    }
  }

  void _paintKaleidoscope(Canvas canvas, Size size, double bass, double mid) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final sides = 5 + (preset.waveMode.abs() % 4);
    for (int layer = 0; layer < 3; layer++) {
      final r = math.min(size.width, size.height) * (0.16 + layer * 0.11 + bass * 0.07 * preset.waveScale);
      final rot = phase * (layer.isEven ? 0.7 : -0.5) * (1.0 + preset.rot * 12.0);
      final path = Path();
      for (int i = 0; i <= sides; i++) {
        final a = rot + (i / sides) * math.pi * 2;
        final wobble = spectrum[(i * 4 + layer * 5) % spectrum.length] * 22.0;
        final px = center.dx + math.cos(a) * (r + wobble);
        final py = center.dy + math.sin(a) * (r + wobble);
        if (i == 0) {
          path.moveTo(px, py);
        } else {
          path.lineTo(px, py);
        }
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..color = Color.lerp(_c1, _c2, layer / 2.0)!.withValues(alpha: (0.78 - layer * 0.16) * preset.waveAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = _strokeW + mid * 1.5,
      );
    }
  }

  void _paintPlasmaRibbon(Canvas canvas, Size size, double bass, double mid) {
    for (int band = 0; band < 3; band++) {
      final path = Path();
      final yBase = size.height * (0.36 + band * 0.14);
      final n = spectrum.length;
      for (int i = 0; i < n; i++) {
        final t = i / (n - 1);
        final x = t * size.width;
        final shift = phase * (1.6 + band * 0.45) * preset.warpSpeed;
        final y = yBase +
            math.sin(t * math.pi * (2.5 + band) + shift) * (18.0 + bass * 28.0 * preset.waveScale) +
            (spectrum[i] - 0.3) * 32.0 * mid.clamp(0.3, 1.0);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = Color.lerp(_c1, _c2, band / 2.0)!.withValues(alpha: 0.72 * preset.waveAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = _strokeW + (2 - band) * 1.2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
    }
  }

  void _paintMirrorHorizon(Canvas canvas, Size size, double bass, double mid) {
    final cy = size.height * 0.52;
    final n = spectrum.length;
    final slotW = size.width / n;
    final topPaint = Paint()..color = _c1.withValues(alpha: 0.78 * preset.waveAlpha);
    final botPaint = Paint()..color = _c2.withValues(alpha: 0.42 * preset.waveAlpha);

    for (int i = 0; i < n; i++) {
      final h = (spectrum[i] * size.height * 0.32 * preset.waveScale + bass * 10.0 + mid * 6.0).clamp(3.0, size.height * 0.38);
      final x = i * slotW + 1.0;
      final w = math.max(2.0, slotW - 2.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, cy - h, w, h - 1), const Radius.circular(3)),
        topPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, cy + 1, w, h * 0.65), const Radius.circular(3)),
        botPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MilkPainter old) => true;
}
