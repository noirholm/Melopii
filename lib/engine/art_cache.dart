import 'dart:collection';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum AlbumArtStyle {
  rounded,    // Classic soft rounded
  vinyl,      // Spinning vinyl disc + center spindle
  animeFrame, // Neon glowing corner brackets + crisp card
  circle,     // Circular cover
  sharp,      // Minimal sharp 4dp corners
}

class AlbumArtCache {
  static final AlbumArtCache instance = AlbumArtCache._();
  AlbumArtCache._();

  static const _channel = MethodChannel('com.nholm.melopii/system');
  static const int _maxEntries = 140;

  final LinkedHashMap<String, Uint8List?> _cache = LinkedHashMap();
  final Map<String, Future<Uint8List?>> _inflight = {};

  Uint8List? getCached(String path) => _cache[path];

  void clear() {
    _cache.clear();
  }

  Future<Uint8List?> load(String path) {
    if (_cache.containsKey(path)) {
      final val = _cache.remove(path);
      _cache[path] = val;
      return Future.value(val);
    }
    return _inflight.putIfAbsent(path, () async {
      try {
        final bytes = await _channel.invokeMethod<Uint8List>('getAlbumArt', {'path': path});
        if (_cache.length >= _maxEntries) {
          _cache.remove(_cache.keys.first);
        }
        _cache[path] = bytes;
        return bytes;
      } catch (_) {
        _cache[path] = null;
        return null;
      } finally {
        _inflight.remove(path);
      }
    });
  }
}

class TrackArtThumbnail extends StatefulWidget {
  final String? path;
  final double size;
  final double radius;
  final IconData fallbackIcon;
  final Color? fallbackColor;

  const TrackArtThumbnail({
    super.key,
    required this.path,
    this.size = 44,
    this.radius = 12,
    this.fallbackIcon = Icons.music_note_rounded,
    this.fallbackColor,
  });

  @override
  State<TrackArtThumbnail> createState() => _TrackArtThumbnailState();
}

class _TrackArtThumbnailState extends State<TrackArtThumbnail> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TrackArtThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  void _load() {
    final p = widget.path;
    if (p == null) {
      setState(() => _bytes = null);
      return;
    }
    final cached = AlbumArtCache.instance.getCached(p);
    if (cached != null) {
      setState(() => _bytes = cached);
      return;
    }
    if (_bytes != null) {
      setState(() => _bytes = null);
    }
    AlbumArtCache.instance.load(p).then((b) {
      if (mounted && widget.path == p) {
        setState(() => _bytes = b);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(widget.radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: _bytes != null
          ? Image.memory(_bytes!, fit: BoxFit.cover, gaplessPlayback: true)
          : AnimatedMelopiiPlaceholder(
              size: widget.size,
              color: widget.fallbackColor ?? cs.primary.withValues(alpha: 0.78),
            ),
    );
  }
}

/// Subtle animated breathing Melopii tile-icon placeholder when no cover art is available.
class AnimatedMelopiiPlaceholder extends StatefulWidget {
  final double size;
  final Color color;

  const AnimatedMelopiiPlaceholder({
    super.key,
    required this.size,
    required this.color,
  });

  @override
  State<AnimatedMelopiiPlaceholder> createState() => _AnimatedMelopiiPlaceholderState();
}

class _AnimatedMelopiiPlaceholderState extends State<AnimatedMelopiiPlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final iconSize = (widget.size * 0.56).clamp(16.0, 140.0);
    return Center(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) {
          final t = Curves.easeInOut.transform(_ctrl.value);
          return Transform.scale(
            scale: 0.92 + t * 0.10,
            child: Opacity(
              opacity: 0.55 + t * 0.30,
              child: Image.asset(
                'assets/ic_tile_melopii.png',
                width: iconSize,
                height: iconSize,
                fit: BoxFit.contain,
                color: widget.color,
                colorBlendMode: BlendMode.srcIn,
                filterQuality: FilterQuality.medium,
              ),
            ),
          );
        },
      ),
    );
  }
}
