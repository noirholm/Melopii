import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

enum MelopiiThemeStyle { piiPii, noir, materialYou, hollowLight }

class SwTheme {
  static MelopiiThemeStyle activeStyle = MelopiiThemeStyle.piiPii;
  static bool get isLight => activeStyle == MelopiiThemeStyle.hollowLight;

  static const canvas = Color(0xFF101013);
  static const canvasLight = Color(0xFFF4F5FA);
  static const canvasNoir = Color(0xFF050507);
  static const surfaceLowest = Color(0xFF0E0E11);
  static const surfaceGlass = Color(0x0EFFFFFF);
  static const surfaceGlassLight = Color(0xB8FFFFFF);
  static const surfaceGlassHigh = Color(0x18FFFFFF);
  static const textPrimary = Color(0xFFF2F2F7);
  static const textSecondary = Color(0xFF9A9AA3);
  static const textMuted = Color(0xFF63636B);
  static const defaultPrimary = Color(0xFFC5C0FF);
  static const defaultSecondary = Color(0xFF8CD1E6);

  static Color adaptiveText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light ? const Color(0xFF161622) : textPrimary;

  static Color adaptiveSubText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light ? const Color(0xFF56566A) : textSecondary;
}

/// Lightweight borderless glass surface (adapts to Pii-Pii, Noir, Material You, and Hollow Light)
class GlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? tint;

  const GlassSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final defaultTint = isLight
        ? SwTheme.surfaceGlassLight
        : (SwTheme.activeStyle == MelopiiThemeStyle.noir
            ? const Color(0x0CFFFFFF)
            : (SwTheme.activeStyle == MelopiiThemeStyle.materialYou
                ? const Color(0x18242836)
                : SwTheme.surfaceGlass));
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tint ?? defaultTint,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
  }
}

/// True frosted glass only for floating overlays (dock, mini-player, full player)
class FrostedOverlay extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? tint;
  final double blur;

  const FrostedOverlay({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.radius = 28,
    this.tint,
    this.blur = 22,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: tint ?? const Color(0x14FFFFFF),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Subtle spring scale without jiggle/wobble on every tap
class SubtleSpringTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;

  const SubtleSpringTap({
    super.key,
    required this.child,
    this.onTap,
    this.scaleDown = 0.96,
  });

  @override
  State<SubtleSpringTap> createState() => _SubtleSpringTapState();
}

class _SubtleSpringTapState extends State<SubtleSpringTap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(vsync: this, value: 1.0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _to(double target) {
    final sim = SpringSimulation(
      const SpringDescription(mass: 1.0, stiffness: 520.0, damping: 28.0),
      _ctrl.value,
      target,
      0.0,
    );
    _ctrl.animateWith(sim);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _to(widget.scaleDown),
      onTapUp: (_) {
        _to(1.0);
        widget.onTap?.call();
      },
      onTapCancel: () => _to(1.0),
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) {
          final v = _ctrl.value;
          final pressT = ((1.0 - v) / (1.0 - widget.scaleDown).clamp(0.01, 1.0)).clamp(0.0, 1.0);
          return Opacity(
            opacity: 1.0 - pressT * 0.22,
            child: Transform.scale(scale: v, child: child),
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Gummy / Jelly squash-and-stretch spring tap for Player Control buttons.
class JellySpringTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const JellySpringTap({
    super.key,
    required this.child,
    this.onTap,
  });

  @override
  State<JellySpringTap> createState() => _JellySpringTapState();
}

class _JellySpringTapState extends State<JellySpringTap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(vsync: this, value: 1.0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _to(double target, {bool jelly = false}) {
    final sim = SpringSimulation(
      SpringDescription(
        mass: 1.0,
        stiffness: jelly ? 380.0 : 520.0,
        damping: jelly ? 13.5 : 34.0,
      ),
      _ctrl.value,
      target,
      jelly ? 1.8 : 0.0,
    );
    _ctrl.animateWith(sim);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _to(0.84),
      onTapUp: (_) {
        _to(1.0, jelly: true);
        widget.onTap?.call();
      },
      onTapCancel: () => _to(1.0, jelly: true),
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) {
          final v = _ctrl.value;
          final sx = 1.0 + (1.0 - v) * 0.45; // squash horizontally on press, stretch on rebound
          final sy = v;
          return Transform.scale(scaleX: sx, scaleY: sy, child: child);
        },
        child: widget.child,
      ),
    );
  }
}

/// iOS-style frosted spring dialog (smooth scale + fade + blur, no Material snap).
Future<T?> showIosSpringDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (ctx, _, __) => builder(ctx),
    transitionBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}
