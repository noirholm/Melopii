import 'dart:collection';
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
  static const int _maxEntries = 320;

  final LinkedHashMap<String, Uint8List?> _cache = LinkedHashMap();
  final Map<String, Future<Uint8List?>> _inflight = {};

  Uint8List? getCached(String path) => _cache[path];

  void prefetch(Iterable<String> keys) {
    int count = 0;
    for (final k in keys) {
      if (k.isEmpty || _cache.containsKey(k) || _inflight.containsKey(k)) continue;
      load(k);
      if (++count >= 12) break;
    }
  }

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

/// Fast cached Melopii square placeholder when no cover art is available.
class AnimatedMelopiiPlaceholder extends StatelessWidget {
  final double size;
  final Color color;

  const AnimatedMelopiiPlaceholder({
    super.key,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final decodePx = (size * 2).round().clamp(64, 512);
    return Image.asset(
      'assets/no_art_square.png',
      width: size,
      height: size,
      cacheWidth: decodePx,
      cacheHeight: decodePx,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
    );
  }
}
