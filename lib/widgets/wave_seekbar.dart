import 'dart:math' as math;
import 'package:flutter/material.dart';

enum SeekbarStyle {
  ecg,    // Dynamic Soundwave: beat-reactive multi-harmonic waveform + seek dot follows curve
  prism,  // Vertical center glowing bar transforming horizontal line into flowing soundwave
  snake,  // Google Snake squiggle modulated by audio energy
  wave,   // 72-bar vertical waveform
  pill,   // Glowing frosted pill
  normal, // Classic thin line
}

class WaveSeekbar extends StatefulWidget {
  final List<double> bars;
  final List<double> spectrum;
  final int positionMs;
  final int durationMs;
  final double animPhase;
  final bool isPlaying;
  final bool isLoading;
  final SeekbarStyle style;
  final ValueChanged<int> onSeek;

  const WaveSeekbar({
    super.key,
    required this.bars,
    this.spectrum = const [],
    required this.positionMs,
    required this.durationMs,
    this.animPhase = 0.0,
    this.isPlaying = false,
    this.isLoading = false,
    this.style = SeekbarStyle.ecg,
    required this.onSeek,
  });

  @override
  State<WaveSeekbar> createState() => _WaveSeekbarState();
}

class _WaveSeekbarState extends State<WaveSeekbar> with SingleTickerProviderStateMixin {
  double? _dragProgress;
  AnimationController? _loadCtrl;

  @override
  void initState() {
    super.initState();
    _syncLoader();
  }

  @override
  void didUpdateWidget(covariant WaveSeekbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isLoading != widget.isLoading) _syncLoader();
  }

  void _syncLoader() {
    if (widget.isLoading) {
      _loadCtrl ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
      if (!_loadCtrl!.isAnimating) _loadCtrl!.repeat();
    } else {
      _loadCtrl?.stop();
    }
  }

  @override
  void dispose() {
    _loadCtrl?.dispose();
    super.dispose();
  }

  void _handleTouch(Offset localPos, double width) {
    if (widget.isLoading || width <= 0 || widget.durationMs <= 0) return;
    final p = (localPos.dx / width).clamp(0.0, 1.0);
    setState(() => _dragProgress = p);
  }

  void _commitTouch() {
    if (widget.isLoading) return;
    if (_dragProgress != null && widget.durationMs > 0) {
      widget.onSeek((_dragProgress! * widget.durationMs).round());
    }
    setState(() => _dragProgress = null);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final progress = _dragProgress ??
        (widget.durationMs > 0
            ? (widget.positionMs / widget.durationMs).clamp(0.0, 1.0)
            : 0.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) => _handleTouch(d.localPosition, w),
          onHorizontalDragUpdate: (d) => _handleTouch(d.localPosition, w),
          onHorizontalDragEnd: (_) => _commitTouch(),
          onTapDown: (d) => _handleTouch(d.localPosition, w),
          onTapUp: (_) => _commitTouch(),
          child: SizedBox(
            height: 52,
            width: w,
            child: AnimatedBuilder(
              animation: _loadCtrl ?? kAlwaysDismissedAnimation,
              builder: (_, _) => CustomPaint(
                painter: _SeekPainter(
                  bars: widget.bars,
                  spectrum: widget.spectrum,
                  progress: progress,
                  animPhase: widget.animPhase,
                  isPlaying: widget.isPlaying,
                  isLoading: widget.isLoading,
                  loadPhase: _loadCtrl?.value ?? 0.0,
                  style: widget.style,
                  activeColor: cs.primary,
                  secondaryColor: cs.secondary,
                  inactiveColor: Colors.white.withValues(alpha: 0.16),
                  scrubbing: _dragProgress != null,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SeekPainter extends CustomPainter {
  final List<double> bars;
  final List<double> spectrum;
  final double progress;
  final double animPhase;
  final bool isPlaying;
  final bool isLoading;
  final double loadPhase;
  final SeekbarStyle style;
  final Color activeColor;
  final Color secondaryColor;
  final Color inactiveColor;
  final bool scrubbing;

  _SeekPainter({
    required this.bars,
    required this.spectrum,
    required this.progress,
    required this.animPhase,
    required this.isPlaying,
    required this.isLoading,
    required this.loadPhase,
    required this.style,
    required this.activeColor,
    required this.secondaryColor,
    required this.inactiveColor,
    required this.scrubbing,
  });

  double _sampleBar(double t) {
    if (bars.isEmpty) return 0.25;
    final f = (t * (bars.length - 1)).clamp(0.0, (bars.length - 1).toDouble());
    final i0 = f.floor();
    final i1 = (i0 + 1).clamp(0, bars.length - 1);
    final frac = f - i0;
    return bars[i0] * (1.0 - frac) + bars[i1] * frac;
  }

  double _sampleSpectrum(double t) {
    if (spectrum.isEmpty) return 0.0;
    final f = (t * (spectrum.length - 1)).clamp(0.0, (spectrum.length - 1).toDouble());
    final i0 = f.floor();
    final i1 = (i0 + 1).clamp(0, spectrum.length - 1);
    final frac = f - i0;
    return (spectrum[i0] * (1.0 - frac) + spectrum[i1] * frac).clamp(0.0, 1.0);
  }

  double _beatEnergy() {
    if (!isPlaying || spectrum.isEmpty) return 0.0;
    final bass = (spectrum.take(5).fold<double>(0, (a, b) => a + b) / 5.0).clamp(0.0, 1.0);
    final mid = (spectrum.skip(5).take(10).fold<double>(0, (a, b) => a + b) / 10.0).clamp(0.0, 1.0);
    return (bass * 0.72 + mid * 0.28).clamp(0.0, 1.0);
  }

  /// Computes the exact Y coordinate of the soundwave at normalized position t (0..1)
  /// so both the drawn path and the seek dot sit on the exact same curve.
  double _ecgYAt(double t, double midY, double maxAmp) {
    final amp = _sampleBar(t).clamp(0.06, 1.0);
    final env = math.pow(amp, 1.18).toDouble();
    final beat = _beatEnergy();
    final liveSpec = isPlaying ? _sampleSpectrum((t * 1.35 + animPhase * 0.08) % 1.0) : 0.0;
    final travel = isPlaying ? animPhase * 4.2 : 0.0;
    final beatPulse = 1.0 + beat * 0.55;
    // Smooth organic soundwave: low-frequency carrier + varied mid/high harmonics (clamped safely)
    final wave = math.sin(t * math.pi * 8.0 - travel) * 0.54 +
        math.sin(t * math.pi * 17.0 + travel * 0.7) * 0.30 +
        math.cos(t * math.pi * 29.0 - travel * 1.2) * 0.16;
    final energy = ((env * 0.82 + liveSpec * (t <= progress ? 0.52 : 0.22)) * beatPulse).clamp(0.05, 1.0);
    return (midY + wave * energy * maxAmp).clamp(midY - maxAmp, midY + maxAmp);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (isLoading) {
      _paintLoading(canvas, size);
      canvas.restore();
      return;
    }
    switch (style) {
      case SeekbarStyle.ecg:
        _paintEcg(canvas, size);
      case SeekbarStyle.prism:
        _paintPrism(canvas, size);
      case SeekbarStyle.snake:
        _paintSnake(canvas, size);
      case SeekbarStyle.wave:
        _paintWave(canvas, size);
      case SeekbarStyle.pill:
        _paintPill(canvas, size);
      case SeekbarStyle.normal:
        _paintNormal(canvas, size);
    }
    canvas.restore();
  }

  void _paintLoading(Canvas canvas, Size size) {
    final midY = size.height / 2;
    const barCount = 44;
    final step = size.width / barCount;
    for (int i = 0; i < barCount; i++) {
      final t = i / (barCount - 1);
      final dist = ((t - loadPhase + 1.0) % 1.0);
      final shimmer = (1.0 - (dist * 3.2).clamp(0.0, 1.0));
      final wave = 0.25 + 0.55 * (0.5 + 0.5 * math.sin(t * math.pi * 4.0 + loadPhase * math.pi * 2.0));
      final h = (6.0 + wave * 14.0 + shimmer * 6.0).clamp(4.0, size.height - 14.0);
      final x = i * step + step * 0.22;
      final w = (step * 0.54).clamp(2.0, 4.5);
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: 0.14 + shimmer * 0.24)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, midY - h / 2, w, h), const Radius.circular(3)),
        paint,
      );
    }
  }

  void _paintEcg(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final splitX = size.width * progress;
    final maxAmp = (size.height / 2 - 7.0).clamp(4.0, 17.0);
    final beat = _beatEnergy();
    const steps = 160;

    final fullPath = Path();
    final echoPath = Path();
    for (int i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = t * size.width;
      final y = _ecgYAt(t, midY, maxAmp);
      final echoY = midY - (y - midY) * (0.52 + beat * 0.35);
      if (i == 0) {
        fullPath.moveTo(x, y);
        echoPath.moveTo(x, echoY);
      } else {
        fullPath.lineTo(x, y);
        echoPath.lineTo(x, echoY);
      }
    }

    // Subtle unplayed soundwave track
    canvas.drawPath(
      fullPath,
      Paint()
        ..color = inactiveColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    if (splitX > 1) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, splitX, size.height));
      // Beat-reactive mirrored harmonic ribbon
      canvas.drawPath(
        echoPath,
        Paint()
          ..color = secondaryColor.withValues(alpha: (0.20 + beat * 0.28).clamp(0.0, 0.52))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4 + beat * 1.2
          ..strokeCap = StrokeCap.round,
      );
      // Beat-reactive outer glow
      canvas.drawPath(
        fullPath,
        Paint()
          ..color = activeColor.withValues(alpha: (0.32 + beat * 0.36).clamp(0.0, 0.72))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5 + beat * 4.5
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4.0 + beat * 3.5),
      );
      // Crisp primary soundwave
      canvas.drawPath(
        fullPath,
        Paint()
          ..shader = LinearGradient(colors: [secondaryColor, activeColor])
              .createShader(Rect.fromLTWH(0, 0, size.width, size.height))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 + beat * 0.9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }

    // Seek dot follows the exact (splitX, dotY) point on the soundwave line
    final dotY = _ecgYAt(progress, midY, maxAmp);
    final pulse = beat * 4.2;
    canvas.drawCircle(
      Offset(splitX, dotY),
      (scrubbing ? 13.5 : 9.5) + pulse * 1.4,
      Paint()..color = activeColor.withValues(alpha: (0.24 + beat * 0.22).clamp(0.0, 0.50)),
    );
    canvas.drawCircle(
      Offset(splitX, dotY),
      (scrubbing ? 7.2 : 5.0) + pulse * 0.65,
      Paint()..color = activeColor,
    );
  }

  /// Prism Center-Transform Seekbar:
  /// - A vertical glowing rounded slim bar stays in the center.
  /// - Straight horizontal line enters from the left; passing through the center bar,
  ///   it transforms into the flowing soundwave inheriting the vertical bar's glowing color.
  void _paintPrism(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final centerX = size.width * 0.5;
    final splitX = size.width * progress;

    // Left of center: straight horizontal line
    canvas.drawLine(
      Offset(0, midY),
      Offset(centerX, midY),
      Paint()
        ..color = inactiveColor
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    if (splitX > 0) {
      final leftActiveEnd = math.min(splitX, centerX);
      canvas.drawLine(
        Offset(0, midY),
        Offset(leftActiveEnd, midY),
        Paint()
          ..color = activeColor.withValues(alpha: 0.85)
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }

    // Right of center: transforms into flowing soundwave inheriting vertical bar's glow & flow
    final rightWave = Path();
    const segs = 90;
    for (int i = 0; i <= segs; i++) {
      final localT = i / segs;
      final x = centerX + localT * (size.width - centerX);
      final globalT = x / size.width;
      final bar = _sampleBar(globalT);
      final spec = isPlaying ? _sampleSpectrum((localT * 1.4) % 1.0) * 0.38 : 0.0;
      final ramp = (localT * 4.0).clamp(0.0, 1.0); // smooth emerge right out of center bar
      final flow = math.sin(x * 0.12 - animPhase * 3.5);
      final safeAmp = (size.height / 2 - 7.0).clamp(4.0, 17.0);
      final y = midY + flow * (bar + spec).clamp(0.0, 1.0) * safeAmp * ramp;
      if (i == 0) {
        rightWave.moveTo(x, midY);
      } else {
        rightWave.lineTo(x, y);
      }
    }

    canvas.drawPath(
      rightWave,
      Paint()
        ..color = activeColor.withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      rightWave,
      Paint()
        ..shader = LinearGradient(colors: [activeColor, secondaryColor])
            .createShader(Rect.fromLTWH(centerX, 0, size.width - centerX, size.height))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // Center glowing vertical rounded slim bar
    final barRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(centerX, midY), width: 3.5, height: size.height * 0.64),
      const Radius.circular(2),
    );
    canvas.drawRRect(
      barRect,
      Paint()
        ..color = activeColor.withValues(alpha: 0.50)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(barRect, Paint()..color = activeColor);

    // Playhead dot
    double dotY = midY;
    if (splitX > centerX) {
      final localT = (splitX - centerX) / (size.width - centerX);
      final bar = _sampleBar(progress);
      final spec = isPlaying ? _sampleSpectrum((localT * 1.4) % 1.0) * 0.38 : 0.0;
      final ramp = (localT * 4.0).clamp(0.0, 1.0);
      final safeAmp = (size.height / 2 - 7.0).clamp(4.0, 17.0);
      dotY = midY + math.sin(splitX * 0.12 - animPhase * 3.5) * (bar + spec).clamp(0.0, 1.0) * safeAmp * ramp;
    }
    canvas.drawCircle(Offset(splitX, dotY), scrubbing ? 7.0 : 5.0, Paint()..color = Colors.white);
  }

  void _paintSnake(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final splitX = size.width * progress;

    canvas.drawLine(
      Offset(splitX, midY),
      Offset(size.width, midY),
      Paint()
        ..color = inactiveColor
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );

    double endY = midY;
    if (splitX > 1) {
      final path = Path();
      final steps = (splitX / 2.2).ceil().clamp(2, 180);
      for (int i = 0; i <= steps; i++) {
        final frac = i / steps;
        final x = frac * splitX;
        final t = x / size.width;
        final spec = isPlaying ? _sampleSpectrum((t * 1.4) % 1.0) : 0.2;
        final amp = 3.0 + _sampleBar(t) * 6.5 + spec * 5.0;
        final y = midY + math.sin(x * 0.14 - animPhase * 3.2) * amp;
        endY = y;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(colors: [secondaryColor, activeColor])
              .createShader(Rect.fromLTWH(0, 0, splitX, size.height))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.6
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.drawCircle(Offset(splitX, endY), scrubbing ? 6.5 : 4.5, Paint()..color = Colors.white);
  }

  void _paintWave(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    final n = bars.length;
    final step = size.width / n;
    final barW = (step * 0.58).clamp(2.0, 4.5);
    final midY = size.height / 2;
    final activePaint = Paint()..style = PaintingStyle.fill;
    final inactivePaint = Paint()
      ..color = inactiveColor
      ..style = PaintingStyle.fill;

    for (int i = 0; i < n; i++) {
      final t = i / n;
      final live = isPlaying && t <= progress ? _sampleSpectrum((t * 1.5) % 1.0) * 0.25 : 0.0;
      final amp = (bars[i] + live).clamp(0.12, 1.0);
      final h = amp * (size.height - 8);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(i * step + step / 2, midY), width: barW, height: h),
        const Radius.circular(2),
      );
      if (t <= progress) {
        activePaint.color = activeColor.withValues(alpha: scrubbing ? 1.0 : 0.94);
        canvas.drawRRect(rect, activePaint);
      } else {
        canvas.drawRRect(rect, inactivePaint);
      }
    }

    final curX = progress * size.width;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(curX, midY), width: scrubbing ? 4.0 : 2.5, height: size.height - 4),
        const Radius.circular(2),
      ),
      Paint()..color = Colors.white,
    );
  }

  void _paintPill(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final splitX = size.width * progress;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(size.width / 2, midY), width: size.width, height: 8),
        const Radius.circular(4),
      ),
      Paint()..color = inactiveColor,
    );
    if (splitX > 2) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, midY - 4, splitX, 8), const Radius.circular(4)),
        Paint()
          ..shader = LinearGradient(colors: [secondaryColor, activeColor])
              .createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );
    }
    canvas.drawCircle(Offset(splitX, midY), scrubbing ? 9 : 6.5, Paint()..color = Colors.white);
  }

  void _paintNormal(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final splitX = size.width * progress;
    canvas.drawLine(
      Offset(0, midY),
      Offset(size.width, midY),
      Paint()
        ..color = inactiveColor
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(0, midY),
      Offset(splitX, midY),
      Paint()
        ..color = activeColor
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(splitX, midY), scrubbing ? 8.5 : 6.0, Paint()..color = activeColor);
  }

  @override
  bool shouldRepaint(covariant _SeekPainter old) =>
      old.progress != progress ||
      old.animPhase != animPhase ||
      old.isPlaying != isPlaying ||
      old.style != style ||
      old.scrubbing != scrubbing ||
      old.activeColor != activeColor ||
      old.bars != bars ||
      old.spectrum != spectrum;
}
