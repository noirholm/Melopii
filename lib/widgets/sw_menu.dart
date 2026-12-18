import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/melopii_theme.dart';

class SwMenuOption<T> {
  final T value;
  final String label;
  final IconData icon;
  final bool selected;

  const SwMenuOption({
    required this.value,
    required this.label,
    required this.icon,
    this.selected = false,
  });
}

/// Smooth Scale + Fade popup menu (no Material vertical wipe animation).
Future<T?> showSwMenu<T>({
  required BuildContext context,
  required RelativeRect position,
  required List<SwMenuOption<T>> items,
  double maxHeight = 320,
}) {
  final cs = Theme.of(context).colorScheme;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black26,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (ctx, _, __) {
      return Stack(
        children: [
          Positioned(
            right: position.right > 0 ? position.right : null,
            left: position.right <= 0 ? position.left : null,
            top: position.top,
            child: Material(
              color: Colors.transparent,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: Container(
                    width: 218,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xBF161622),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 0.8),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withValues(alpha: 0.42), blurRadius: 24, offset: const Offset(0, 8)),
                      ],
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: maxHeight),
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: items.map((item) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.of(ctx).pop(item.value),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        child: Row(
                          children: [
                            Icon(
                              item.icon,
                              size: 18,
                              color: item.selected ? cs.primary : SwTheme.textSecondary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.label,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: item.selected ? FontWeight.w600 : FontWeight.w400,
                                  color: item.selected ? cs.primary : SwTheme.textPrimary,
                                ),
                              ),
                            ),
                            if (item.selected)
                              Icon(Icons.check_rounded, size: 16, color: cs.primary),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.86, end: 1.0).animate(curved),
          alignment: position.right > 0 ? Alignment.topRight : Alignment.topLeft,
          child: child,
        ),
      );
    },
  );
}
