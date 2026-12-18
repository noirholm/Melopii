import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/player_state.dart';
import '../theme/melopii_theme.dart';

enum LyricsStyle { classic, karaokeGlow, typewriterPill, minimalCenter, neonWave }

class LyricsPrefs {
  static LyricsStyle style = LyricsStyle.classic;
  static double fontScale = 1.0;
  static bool autoScroll = true;
  static bool glowActive = true;
}

class _LyricLine {
  final int ms;
  final String text;
  const _LyricLine(this.ms, this.text);
}

class LyricsSheet extends StatefulWidget {
  final Map<String, dynamic> track;
  final PlayerTelemetry telemetry;
  final ValueChanged<int> onSeek;
  final bool inline;
  final bool hideHeader;
  final VoidCallback? onCloseInline;

  const LyricsSheet({
    super.key,
    required this.track,
    required this.telemetry,
    required this.onSeek,
    this.inline = false,
    this.hideHeader = false,
    this.onCloseInline,
  });

  @override
  State<LyricsSheet> createState() => LyricsSheetState();
}

class LyricsSheetState extends State<LyricsSheet> {
  static const _channel = MethodChannel('com.nholm.melopii/system');
  final _scrollCtrl = ScrollController();

  String? _raw;
  List<_LyricLine> _synced = [];
  bool _loading = true;
  bool _fetchingOnline = false;
  int _lastActiveIdx = -1;
  double _viewportH = 360.0;
  static const double _itemExtent = 54.0;

  @override
  void initState() {
    super.initState();
    _loadLocal();
    widget.telemetry.addListener(_onTick);
  }

  @override
  void dispose() {
    widget.telemetry.removeListener(_onTick);
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LyricsSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track['path'] != widget.track['path']) {
      _lastActiveIdx = -1;
      _loading = true;
      _loadLocal();
    }
  }

  Future<void> _loadLocal() async {
    final path = widget.track['path'] as String?;
    String? res;
    if (path != null) {
      res = await _channel.invokeMethod<String>('getLyrics', {'path': path});
    }
    if (!mounted) return;
    _applyRaw(res);
    setState(() => _loading = false);
    if ((res == null || res.isEmpty)) {
      _fetchOnline();
    }
  }

  void fetchOnline() => _fetchOnline();
  void pickFileLyrics() => _pickFileLyrics();
  void openEditDialog() => _importCustomDialog();

  Future<void> _fetchOnline() async {
    if (_fetchingOnline) return;
    setState(() => _fetchingOnline = true);
    try {
      final res = await _channel.invokeMethod<String>('fetchOnlineLyrics', {
        'title': widget.track['title'] ?? '',
        'artist': widget.track['artist'] ?? '',
        'album': widget.track['album'] ?? '',
        'durationSec': ((widget.track['durationMs'] as num?)?.toInt() ?? 0) ~/ 1000,
      });
      if (res != null && res.trim().isNotEmpty && mounted) {
        _applyRaw(res);
        final path = widget.track['path'] as String?;
        if (path != null) {
          await _channel.invokeMethod('saveLyricsLrc', {'path': path, 'lyrics': res});
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _fetchingOnline = false);
  }

  Future<void> _pickFileLyrics() async {
    try {
      final text = await _channel.invokeMethod<String>('pickLyricsFile');
      if (text != null && text.trim().isNotEmpty && mounted) {
        _applyRaw(text.trim());
        final path = widget.track['path'] as String?;
        if (path != null) {
          await _channel.invokeMethod('saveLyricsLrc', {'path': path, 'lyrics': text.trim()});
        }
        setState(() {});
      }
    } catch (_) {}
  }

  void _importCustomDialog() {
    final ctrl = TextEditingController(text: _raw ?? '');
    final cs = Theme.of(context).colorScheme;
    showIosSpringDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              padding: const EdgeInsets.all(22),
              color: const Color(0xD8151520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lyrics_rounded, size: 30, color: cs.primary, shadows: [Shadow(color: cs.primary.withValues(alpha: 0.4), blurRadius: 12)]),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Lyrics Editor',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: ctrl,
                    maxLines: 8,
                    decoration: InputDecoration(
                      hintText: '[00:12.30] Paste LRC or plain lyrics...',
                      hintStyle: const TextStyle(fontSize: 13.5, color: SwTheme.textMuted),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.07),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      SubtleSpringTap(
                        onTap: () => Navigator.pop(ctx),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: const Text('Cancel', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: SwTheme.textSecondary)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SubtleSpringTap(
                        onTap: () async {
                          final text = ctrl.text.trim();
                          if (text.isNotEmpty) {
                            _applyRaw(text);
                            final path = widget.track['path'] as String?;
                            if (path != null) {
                              await _channel.invokeMethod('saveLyricsLrc', {'path': path, 'lyrics': text});
                            }
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                          decoration: BoxDecoration(
                            color: cs.primary,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Text('Save Lyrics', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.black)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _applyRaw(String? text) {
    _raw = text;
    _synced = [];
    if (text == null || text.isEmpty) return;
    final reg = RegExp(r'\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]\s*(.*)');
    for (final line in text.split('\n')) {
      final m = reg.firstMatch(line.trim());
      if (m != null) {
        final min = int.parse(m.group(1)!);
        final sec = int.parse(m.group(2)!);
        final fracStr = (m.group(3) ?? '0').padRight(3, '0').substring(0, 3);
        final ms = min * 60000 + sec * 1000 + int.parse(fracStr);
        final lyric = m.group(4)!.trim();
        if (lyric.isNotEmpty) _synced.add(_LyricLine(ms, lyric));
      }
    }
    _synced.sort((a, b) => a.ms.compareTo(b.ms));
  }

  void _onTick() {
    if (_synced.isEmpty || !mounted) return;
    final pos = widget.telemetry.positionMs;
    int idx = -1;
    for (int i = 0; i < _synced.length; i++) {
      if (_synced[i].ms <= pos) idx = i;
    }
    if (idx != _lastActiveIdx && idx >= 0) {
      _lastActiveIdx = idx;
      setState(() {});
      if (LyricsPrefs.autoScroll && _scrollCtrl.hasClients) {
        // Keep highlighted lyric centered inside the viewport (accounting for top/bottom padding = _viewportH / 2)
        final target = (idx * _itemExtent).clamp(0.0, _scrollCtrl.position.maxScrollExtent);
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(widget.inline ? 14 : 20, widget.inline ? 2 : 12, widget.inline ? 14 : 20, widget.inline ? 6 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Top Menu (hidden when morphing player handles top-nav & seekbar-nav)
          if (!widget.hideHeader)
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.inline ? 'Lyrics' : (widget.track['title'] as String? ?? 'Lyrics'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: widget.inline ? 16 : 18.5, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                    ),
                    if (!widget.inline)
                      Text(widget.track['artist'] as String? ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary)),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Find Online Lyrics',
                icon: _fetchingOnline
                    ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary))
                    : Icon(Icons.cloud_download_outlined, size: 20, color: cs.primary),
                onPressed: _fetchOnline,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Import .lrc / .txt File',
                icon: const Icon(Icons.folder_open_rounded, size: 20, color: SwTheme.textSecondary),
                onPressed: _pickFileLyrics,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Paste / Edit Lyrics',
                icon: const Icon(Icons.edit_note_rounded, size: 20, color: SwTheme.textSecondary),
                onPressed: _importCustomDialog,
              ),
              if (widget.inline && widget.onCloseInline != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Back to Cover',
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 24, color: Colors.white),
                  onPressed: widget.onCloseInline,
                ),
            ],
          ),
          if (!widget.hideHeader) const SizedBox(height: 4),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: cs.primary))
                : ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
                      stops: [0.0, 0.16, 0.84, 1.0],
                    ).createShader(bounds),
                    blendMode: BlendMode.dstIn,
                    child: LayoutBuilder(
                      builder: (_, constraints) {
                        _viewportH = constraints.maxHeight;
                        final padV = (_viewportH * 0.5 - _itemExtent * 0.5).clamp(24.0, 220.0);
                        if (_synced.isNotEmpty) {
                          return ListView.builder(
                            controller: _scrollCtrl,
                            padding: EdgeInsets.symmetric(vertical: padV),
                            itemExtent: _itemExtent,
                            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                            itemCount: _synced.length,
                            itemBuilder: (_, i) {
                              final active = i == _lastActiveIdx;
                              final st = LyricsPrefs.style;
                              final fs = LyricsPrefs.fontScale;
                              final baseColor = Theme.of(context).brightness == Brightness.light
                                  ? const Color(0xFF161622)
                                  : Colors.white;
                              final textWidget = AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 240),
                                curve: Curves.easeOutCubic,
                                textAlign: st == LyricsStyle.classic ? TextAlign.left : TextAlign.center,
                                style: TextStyle(
                                  fontSize: (active ? 23.0 : 16.5) * fs,
                                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                                  letterSpacing: active ? -0.35 : -0.1,
                                  color: active
                                      ? (st == LyricsStyle.neonWave ? cs.secondary : cs.primary)
                                      : baseColor.withValues(alpha: st == LyricsStyle.minimalCenter ? 0.28 : 0.42),
                                  height: 1.25,
                                  shadows: (active && (LyricsPrefs.glowActive || st == LyricsStyle.karaokeGlow || st == LyricsStyle.neonWave))
                                      ? [Shadow(color: cs.primary.withValues(alpha: st == LyricsStyle.karaokeGlow ? 0.72 : 0.45), blurRadius: st == LyricsStyle.karaokeGlow ? 20 : 14)]
                                      : null,
                                ),
                                child: Text(
                                  _synced[i].text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: st == LyricsStyle.classic ? TextAlign.left : TextAlign.center,
                                ),
                              );
                              return GestureDetector(
                                onTap: () => widget.onSeek(_synced[i].ms),
                                child: Center(
                                  child: st == LyricsStyle.typewriterPill && active
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: cs.primary.withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(18),
                                          ),
                                          child: textWidget,
                                        )
                                      : textWidget,
                                ),
                              );
                            },
                          );
                        }
                        if (_raw != null && _raw!.isNotEmpty) {
                          return SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 10),
                            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                            child: Text(
                              _raw!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.75),
                            ),
                          );
                        }
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('No lyrics found locally.', style: TextStyle(color: SwTheme.textSecondary)),
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                onPressed: _fetchOnline,
                                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                                label: const Text('Search Online'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );

    if (widget.inline) return content;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.72,
      child: content,
    );
  }
}
