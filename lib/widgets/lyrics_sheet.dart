import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/player_state.dart';
import '../theme/soundwebs_theme.dart';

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
  final VoidCallback? onCloseInline;

  const LyricsSheet({
    super.key,
    required this.track,
    required this.telemetry,
    required this.onSeek,
    this.inline = false,
    this.onCloseInline,
  });

  @override
  State<LyricsSheet> createState() => _LyricsSheetState();
}

class _LyricsSheetState extends State<LyricsSheet> {
  static const _channel = MethodChannel('com.xpider.audiowebs/system');
  final _scrollCtrl = ScrollController();

  String? _raw;
  List<_LyricLine> _synced = [];
  bool _loading = true;
  bool _fetchingOnline = false;
  int _lastActiveIdx = -1;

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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A22),
        title: const Text('Import / Edit Lyrics (.lrc or text)'),
        content: TextField(
          controller: ctrl,
          maxLines: 8,
          decoration: const InputDecoration(hintText: '[00:12.30] Paste LRC or plain lyrics...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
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
            child: const Text('Save'),
          ),
        ],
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
      if (_scrollCtrl.hasClients) {
        final target = (idx * 48.0 - 120.0).clamp(0.0, _scrollCtrl.position.maxScrollExtent);
        _scrollCtrl.animateTo(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(widget.inline ? 16 : 20, widget.inline ? 12 : 16, widget.inline ? 16 : 20, widget.inline ? 12 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                      style: TextStyle(fontSize: widget.inline ? 15 : 18, fontWeight: FontWeight.w600),
                    ),
                    if (!widget.inline)
                      Text(widget.track['artist'] as String? ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Find Online Lyrics',
                icon: _fetchingOnline
                    ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary))
                    : Icon(Icons.cloud_download_outlined, size: 20, color: cs.primary),
                onPressed: _fetchOnline,
              ),
              IconButton(
                tooltip: 'Import .lrc / .txt File',
                icon: const Icon(Icons.folder_open_rounded, size: 20, color: SwTheme.textSecondary),
                onPressed: _pickFileLyrics,
              ),
              IconButton(
                tooltip: 'Paste / Edit Lyrics',
                icon: const Icon(Icons.edit_note_rounded, size: 20, color: SwTheme.textSecondary),
                onPressed: _importCustomDialog,
              ),
              if (widget.inline && widget.onCloseInline != null)
                IconButton(
                  tooltip: 'Back to Cover',
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 24, color: Colors.white),
                  onPressed: widget.onCloseInline,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: cs.primary))
                : _synced.isNotEmpty
                    ? ListView.builder(
                        controller: _scrollCtrl,
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        itemCount: _synced.length,
                        itemBuilder: (_, i) {
                          final active = i == _lastActiveIdx;
                          return GestureDetector(
                            onTap: () => widget.onSeek(_synced[i].ms),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                              child: Text(
                                _synced[i].text,
                                style: TextStyle(
                                  fontSize: active ? 17.5 : 14,
                                  fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                                  color: active ? cs.primary : Colors.white.withValues(alpha: 0.65),
                                  height: 1.35,
                                ),
                              ),
                            ),
                          );
                        },
                      )
                    : (_raw != null && _raw!.isNotEmpty)
                        ? SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                            child: Text(_raw!, style: const TextStyle(fontSize: 14.5, height: 1.65)),
                          )
                        : Center(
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
