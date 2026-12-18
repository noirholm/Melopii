import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/languages_regions.dart';
import '../engine/art_cache.dart';
import '../engine/melopii_ai.dart';
import '../engine/player_state.dart';
import '../theme/melopii_theme.dart';
import '../widgets/sw_menu.dart';

enum LibraryViewStyle {
  listArt,
  listBasic,
  grid,
}

class LibraryTab extends StatefulWidget {
  final List<Map<String, dynamic>> tracks;
  final List<Map<String, dynamic>> trashTracks;
  final ValueChanged<Map<String, dynamic>>? onRestoreTrash;
  final ValueChanged<Map<String, dynamic>>? onDeleteForever;
  final VoidCallback? onEmptyTrash;
  final List<Map<String, dynamic>> queue;
  final List<Map<String, dynamic>> playlists;
  final Map<String, int> ratings;
  final String? currentPath;
  final PlayerTelemetry? telemetry;
  final bool discMode;
  final LibraryViewStyle viewStyle;
  final String regionCode;
  final String languageCode;
  final VoidCallback? onOpenAi;
  final Future<void> Function(AiAgentResult res)? onExecuteAiAction;
  final VoidCallback onRescan;
  final ValueChanged<LibraryViewStyle>? onViewStyleChanged;
  final void Function(List<Map<String, dynamic>> queue, int index) onPlayQueue;
  final ValueChanged<Rect?>? onMorphOriginRect;
  final void Function(Map<String, dynamic> track, String action)? onTrackAction;
  final VoidCallback? onCreatePlaylist;
  final void Function(String name, List<Map<String, dynamic>> tracks)? onImportOnlinePlaylist;
  final void Function(int oldIndex, int newIndex)? onReorderQueue;
  final ValueChanged<int>? onRemoveFromQueue;
  final VoidCallback? onSaveQueueAsPlaylist;
  final ValueChanged<String>? onDeletePlaylist;

  const LibraryTab({
    super.key,
    required this.tracks,
    this.trashTracks = const [],
    this.onRestoreTrash,
    this.onDeleteForever,
    this.onEmptyTrash,
    required this.queue,
    this.playlists = const [],
    this.ratings = const {},
    required this.currentPath,
    this.telemetry,
    this.discMode = false,
    this.viewStyle = LibraryViewStyle.listArt,
    this.regionCode = 'GLOBAL',
    this.languageCode = 'en',
    this.onOpenAi,
    this.onExecuteAiAction,
    required this.onRescan,
    this.onViewStyleChanged,
    required this.onPlayQueue,
    this.onMorphOriginRect,
    this.onTrackAction,
    this.onCreatePlaylist,
    this.onImportOnlinePlaylist,
    this.onReorderQueue,
    this.onRemoveFromQueue,
    this.onSaveQueueAsPlaylist,
    this.onDeletePlaylist,
  });

  @override
  State<LibraryTab> createState() => LibraryTabState();
}

class LibraryTabState extends State<LibraryTab> with TickerProviderStateMixin {
  // -1: Main Library list, 0: All Songs, 1: Playlists, 2: Albums, 3: Artists, 4: Folders, 5: Top Rated, 6: Queue, 7: Genres, 8: Folders Hierarchy
  int _subTab = -1;
  String _query = '';
  String _sortBy = 'title';
  String? _activeGroupName;
  double _pinchScale = 1.0;
  int _lastPlayTab = 0;
  String? _lastPlayGroup;
  LibraryViewStyle? _groupViewOverride;
  bool _selectionMode = false;
  final Set<String> _selectedPaths = {};
  final Map<String, GlobalKey> _trackItemKeys = {};
  static const _channel = MethodChannel('com.nholm.melopii/system');
  static final ValueNotifier<(int, int)?> spotifyProgress = ValueNotifier(null);
  final TextEditingController _onlineSearchCtrl = TextEditingController();
  List<Map<String, dynamic>> _onlineResults = const [];
  List<Map<String, dynamic>> _onlineFeed = const [];
  bool _onlineLoading = false;
  bool _onlineFeedLoading = false;
  bool _loadingMoreOnlineFeed = false;
  int _onlineFeedPage = 0;
  bool _spotifyImporting = false;
  final Set<String> _downloadingIds = {};
  final ScrollController _onlineFeedScrollCtrl = ScrollController();

  GlobalKey _keyForTrack(String path) => _trackItemKeys.putIfAbsent(path, () => GlobalKey());

  Rect? rectForTrack(String? path) {
    if (path == null || path.isEmpty) return null;
    final ctx = _trackItemKeys[path]?.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    final pos = box.localToGlobal(Offset.zero);
    return pos & box.size;
  }

  LibraryViewStyle get _effectiveViewStyle {
    final inGroupRoot = (_subTab == 2 || _subTab == 3 || _subTab == 4 || _subTab == 7 || _subTab == 8) && _activeGroupName == null;
    if (inGroupRoot) return _groupViewOverride ?? LibraryViewStyle.grid;
    return widget.viewStyle;
  }

  late final AnimationController _searchAnim;
  late final AnimationController _aiPanelAnim;
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  final _aiCtrl = TextEditingController();
  final _aiFocus = FocusNode();
  bool _aiOpen = false;
  bool _aiThinking = false;
  bool _aiHasText = false;
  final List<({bool isUser, String text, String? engine})> _aiMessages = [
    (
      isUser: false,
      text: 'Pii-pii! ♪ Ask me to shuffle, build a mood mix, find a song, or tune EQ~',
      engine: 'Melo-Pii Quick DJ',
    ),
  ];
  final ScrollController _rootScrollCtrl = ScrollController();
  final ScrollController _groupScrollCtrl = ScrollController();
  final ScrollController _trackScrollCtrl = ScrollController();
  final Map<int, GlobalKey> _rootCatKeys = {};
  final Map<String, GlobalKey> _groupItemKeys = {};
  double _savedRootOffset = 0.0;
  double _savedGroupOffset = 0.0;

  List<Map<String, dynamic>> _cachedFiltered = const [];
  String _cacheKey = '';

  @override
  void initState() {
    super.initState();
    _searchAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
    _aiPanelAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
    _aiCtrl.addListener(() {
      final has = _aiCtrl.text.trim().isNotEmpty;
      if (has != _aiHasText && mounted) setState(() => _aiHasText = has);
    });
    _onlineFeedScrollCtrl.addListener(() {
      if (_onlineFeedScrollCtrl.hasClients &&
          _onlineFeedScrollCtrl.position.pixels >= _onlineFeedScrollCtrl.position.maxScrollExtent - 340) {
        _loadMoreOnlineFeed();
      }
    });
    _rebuildCacheIfNeeded();
  }

  @override
  void didUpdateWidget(covariant LibraryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tracks != widget.tracks || oldWidget.queue != widget.queue) {
      _cacheKey = '';
      _rebuildCacheIfNeeded();
    }
    if (oldWidget.regionCode != widget.regionCode) {
      _onlineFeed = [];
      if (_subTab == 9) _loadOnlineHomeFeed();
    }
  }

  @override
  void dispose() {
    _searchAnim.dispose();
    _aiPanelAnim.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _aiCtrl.dispose();
    _aiFocus.dispose();
    _onlineSearchCtrl.dispose();
    _onlineFeedScrollCtrl.dispose();
    _rootScrollCtrl.dispose();
    _groupScrollCtrl.dispose();
    super.dispose();
  }

  void _ensureVisiblePostFrame(GlobalKey? key, {ScrollController? ctrl, double savedOffset = 0.0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ctrl != null && ctrl.hasClients && savedOffset > 0) {
        final target = savedOffset.clamp(0.0, ctrl.position.maxScrollExtent);
        ctrl.jumpTo(target);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = key?.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.35,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
          );
        }
      });
    });
  }

  void openFolder(String folderPath) {
    setState(() {
      _selectionMode = false;
      _selectedPaths.clear();
      _subTab = 4; // Folders
      _activeGroupName = folderPath;
      _rebuildCacheIfNeeded();
    });
  }

  void resetToRoot() {
    if (!mounted) return;
    HapticFeedback.selectionClick();
    if (_searchAnim.value > 0.1 || _query.isNotEmpty) {
      _searchFocus.unfocus();
      _searchCtrl.clear();
      _onlineSearchCtrl.clear();
      _searchAnim.reverse();
    }
    setState(() {
      _selectionMode = false;
      _selectedPaths.clear();
      _query = '';
      _onlineResults = [];
      _activeGroupName = null;
      _subTab = -1;
      _rebuildCacheIfNeeded();
    });
    if (_rootScrollCtrl.hasClients) {
      _rootScrollCtrl.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }

  bool handleBack() {
    if (_selectionMode) {
      setState(() {
        _selectionMode = false;
        _selectedPaths.clear();
      });
      return true;
    }
    if (_searchAnim.value > 0.3 || _query.isNotEmpty) {
      _closeSearch();
      return true;
    }
    if (_activeGroupName != null) {
      final prevGroup = _activeGroupName;
      setState(() {
        _activeGroupName = null;
        _rebuildCacheIfNeeded();
      });
      _ensureVisiblePostFrame(prevGroup != null ? _groupItemKeys[prevGroup] : null, ctrl: _groupScrollCtrl, savedOffset: _savedGroupOffset);
      return true;
    }
    if (_subTab != -1) {
      final prevTab = _subTab;
      setState(() {
        _subTab = -1;
        _activeGroupName = null;
        _rebuildCacheIfNeeded();
      });
      _ensureVisiblePostFrame(_rootCatKeys[prevTab], ctrl: _rootScrollCtrl, savedOffset: _savedRootOffset);
      return true;
    }
    return false;
  }

  void _enterSelectionMode(String path) {
    HapticFeedback.mediumImpact();
    setState(() {
      _selectionMode = true;
      _selectedPaths.add(path);
    });
  }

  void _toggleSelected(String path) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedPaths.contains(path)) {
        _selectedPaths.remove(path);
        if (_selectedPaths.isEmpty) _selectionMode = false;
      } else {
        _selectedPaths.add(path);
      }
    });
  }

  void _selectRange(List<Map<String, dynamic>> tracks) {
    if (_selectedPaths.isEmpty || tracks.isEmpty) return;
    int first = -1, last = -1;
    for (int i = 0; i < tracks.length; i++) {
      if (_selectedPaths.contains(tracks[i]['path'])) {
        if (first < 0) first = i;
        last = i;
      }
    }
    if (first >= 0 && last > first) {
      HapticFeedback.selectionClick();
      setState(() {
        for (int i = first; i <= last; i++) {
          final p = tracks[i]['path'] as String?;
          if (p != null) _selectedPaths.add(p);
        }
      });
    }
  }

  void _playFromSource(List<Map<String, dynamic>> queue, int index, {int? sourceTab, String? sourceGroup, Rect? originRect}) {
    final effectiveTab = sourceTab ?? (_subTab < 0 ? 0 : _subTab);
    _lastPlayTab = effectiveTab;
    _lastPlayGroup = sourceGroup ?? _activeGroupName;
    final path = (index >= 0 && index < queue.length) ? (queue[index]['path'] as String?) : null;
    widget.onMorphOriginRect?.call(originRect ?? rectForTrack(path));
    widget.onPlayQueue(queue, index);
  }

  void restorePlaybackSource() {
    if (!mounted) return;
    final targetTab = _lastPlayTab < 0 ? 0 : _lastPlayTab;
    if (_subTab != targetTab || _activeGroupName != _lastPlayGroup) {
      setState(() {
        _subTab = targetTab;
        _activeGroupName = _lastPlayGroup;
        _rebuildCacheIfNeeded();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollActiveTrackIntoView());
  }

  void _scrollActiveTrackIntoView() {
    if (!mounted || !_trackScrollCtrl.hasClients) return;
    final cur = widget.currentPath;
    if (cur == null || cur.isEmpty) return;
    final idx = _cachedFiltered.indexWhere((t) => t['path'] == cur);
    if (idx < 0) return;
    final isGrid = _effectiveViewStyle == LibraryViewStyle.grid;
    final approxOffset = isGrid ? (idx ~/ 2) * 212.0 : idx * 66.0 - 120.0;
    final max = _trackScrollCtrl.position.maxScrollExtent;
    final target = approxOffset.clamp(0.0, max);
    if ((_trackScrollCtrl.offset - target).abs() > 80.0) {
      _trackScrollCtrl.jumpTo(target);
    }
  }

  void _rebuildCacheIfNeeded() {
    final key = '${widget.tracks.length}|${widget.queue.length}|$_subTab|$_query|$_sortBy|$_activeGroupName';
    if (key == _cacheKey) return;
    _cacheKey = key;

    List<Map<String, dynamic>> base;
    if (_subTab == 6) {
      base = List<Map<String, dynamic>>.from(widget.queue);
    } else if (_subTab == 5) {
      base = widget.tracks.where((t) => (widget.ratings[t['path']] ?? 0) > 0).toList();
    } else if (_subTab == 11) {
      final savedPlaylistPaths = widget.playlists.expand((p) => (p['paths'] as List<dynamic>? ?? []).map((e) => e.toString())).toSet();
      base = widget.tracks.where((t) => (widget.ratings[t['path']] ?? 0) >= 4 || savedPlaylistPaths.contains(t['path'])).toList();
    } else if (_subTab == 12) {
      base = widget.tracks.where((t) {
        final p = (t['path'] as String? ?? '').toLowerCase();
        return p.contains('melopii') || p.contains('menopii') || p.contains('/download');
      }).toList();
    } else if ((_subTab == 2 || _subTab == 3 || _subTab == 4 || _subTab == 7 || _subTab == 8) && _activeGroupName != null) {
      final groupKey = switch (_subTab) {
        2 => 'album',
        3 => 'artist',
        7 => 'genre',
        _ => 'folder',
      };
      base = widget.tracks.where((t) => (t[groupKey] as String? ?? 'Unknown') == _activeGroupName).toList();
    } else {
      base = List<Map<String, dynamic>>.from(widget.tracks);
    }

    final filtered = _query.isEmpty
        ? base
        : base.where((t) {
            final q = _query.toLowerCase();
            return (t['title'] as String? ?? '').toLowerCase().contains(q) ||
                (t['artist'] as String? ?? '').toLowerCase().contains(q) ||
                (t['album'] as String? ?? '').toLowerCase().contains(q);
          }).toList();

    if (_subTab != 6) {
      filtered.sort((a, b) {
        if (_sortBy == 'duration') {
          return ((b['durationMs'] as num?)?.toInt() ?? 0).compareTo((a['durationMs'] as num?)?.toInt() ?? 0);
        }
        return (a[_sortBy] as String? ?? '').toLowerCase().compareTo((b[_sortBy] as String? ?? '').toLowerCase());
      });
    }
    _cachedFiltered = filtered;
  }

  String _fmt(int ms) {
    final s = (ms ~/ 1000).clamp(0, 99999);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  void _openSearch() {
    HapticFeedback.selectionClick();
    if (_aiOpen) {
      _aiOpen = false;
      _aiFocus.unfocus();
      _aiPanelAnim.reverse();
    }
    _searchAnim.forward();
    Future.delayed(const Duration(milliseconds: 140), () {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    HapticFeedback.selectionClick();
    _searchFocus.unfocus();
    _searchCtrl.clear();
    _onlineSearchCtrl.clear();
    _searchAnim.reverse();
    setState(() {
      _query = '';
      if (_subTab == 9) _onlineResults = [];
      _rebuildCacheIfNeeded();
    });
  }

  void _toggleAiPanel() {
    HapticFeedback.selectionClick();
    if (!_aiOpen && _searchAnim.value > 0.1) {
      _closeSearch();
    }
    setState(() => _aiOpen = !_aiOpen);
    if (_aiOpen) {
      _aiPanelAnim.forward();
    } else {
      _aiFocus.unfocus();
      _aiPanelAnim.reverse();
    }
  }

  Future<void> _sendQuickAi(String text) async {
    final q = text.trim();
    if (q.isEmpty || _aiThinking) return;
    HapticFeedback.selectionClick();
    _aiCtrl.clear();
    setState(() {
      _aiMessages.add((isUser: true, text: q, engine: null));
      _aiThinking = true;
    });
    final res = await MelopiiAiEngine.instance.processPrompt(
      prompt: q,
      library: widget.tracks,
      regionCode: widget.regionCode,
      languageCode: widget.languageCode,
    );
    await widget.onExecuteAiAction?.call(res);
    if (mounted) {
      setState(() {
        _aiMessages.add((isUser: false, text: res.reply, engine: res.engineUsed));
        _aiThinking = false;
      });
    }
  }

  Widget _buildFloatingAiPanel(ColorScheme cs) {
    const quickTasks = [
      ('Shuffle all', 'shuffle my library'),
      ('Chill mix', 'chill mix'),
      ('Workout mix', 'workout mix'),
      ('Library stats', 'how many songs do I have'),
      ('Bass Boost', 'bass boost eq'),
    ];
    final recent = _aiMessages.length > 6
        ? _aiMessages.sublist(_aiMessages.length - 6)
        : _aiMessages;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xD91A1628),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.34),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.pets_rounded, size: 17, color: cs.primary),
              const SizedBox(width: 7),
              const Text(
                'Melo-Pii Quick DJ',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              if (widget.onOpenAi != null)
                SubtleSpringTap(
                  onTap: () {
                    _toggleAiPanel();
                    widget.onOpenAi!();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Icon(Icons.open_in_full_rounded, size: 15, color: cs.primary),
                  ),
                ),
              SubtleSpringTap(
                onTap: _toggleAiPanel,
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.close_rounded, size: 18, color: SwTheme.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: quickTasks.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) => SubtleSpringTap(
                onTap: () => _sendQuickAi(quickTasks[i].$2),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    quickTasks[i].$1,
                    style: TextStyle(fontSize: 11.2, fontWeight: FontWeight.w700, color: cs.primary),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 132),
            child: ListView.builder(
              shrinkWrap: true,
              reverse: true,
              padding: EdgeInsets.zero,
              itemCount: recent.length + (_aiThinking ? 1 : 0),
              itemBuilder: (_, idx) {
                if (_aiThinking && idx == 0) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Pii-pii... thinking ♪',
                        style: TextStyle(fontSize: 11.5, color: cs.primary.withValues(alpha: 0.85)),
                      ),
                    ),
                  );
                }
                final msgIdx = _aiThinking ? idx - 1 : idx;
                final m = recent[recent.length - 1 - msgIdx];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Align(
                    alignment: m.isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 260),
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(
                        color: m.isUser
                            ? cs.primary.withValues(alpha: 0.24)
                            : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        m.text,
                        style: const TextStyle(fontSize: 12, height: 1.3),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 2, 6, 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _aiCtrl,
                    focusNode: _aiFocus,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _sendQuickAi,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: 'Ask library, mood mix, EQ, or chat...',
                      hintStyle: TextStyle(color: SwTheme.textMuted, fontSize: 12.2),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 190),
                  curve: Curves.easeOutCubic,
                  child: _aiHasText
                      ? AnimatedOpacity(
                          duration: const Duration(milliseconds: 170),
                          opacity: _aiHasText ? 1.0 : 0.0,
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 190),
                            curve: Curves.easeOutBack,
                            scale: _aiHasText ? 1.0 : 0.6,
                            child: SubtleSpringTap(
                              onTap: () => _sendQuickAi(_aiCtrl.text),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(Icons.arrow_upward_rounded, size: 20, color: cs.primary),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _navigateBackUp() {
    HapticFeedback.selectionClick();
    if (_selectionMode) {
      setState(() {
        _selectionMode = false;
        _selectedPaths.clear();
      });
      return;
    }
    if (_activeGroupName != null) {
      final prevGroup = _activeGroupName;
      setState(() {
        _activeGroupName = null;
        _rebuildCacheIfNeeded();
      });
      _ensureVisiblePostFrame(prevGroup != null ? _groupItemKeys[prevGroup] : null, ctrl: _groupScrollCtrl, savedOffset: _savedGroupOffset);
    } else if (_subTab != -1) {
      final prevTab = _subTab;
      setState(() {
        _subTab = -1;
        _activeGroupName = null;
        _rebuildCacheIfNeeded();
      });
      _ensureVisiblePostFrame(_rootCatKeys[prevTab], ctrl: _rootScrollCtrl, savedOffset: _savedRootOffset);
    }
  }

  void _handlePinchEnd() {
    if (_pinchScale < 0.78) {
      _navigateBackUp();
    } else if (_pinchScale > 1.24) {
      HapticFeedback.selectionClick();
      if (_subTab == 4 && _activeGroupName == null) {
        setState(() => _groupViewOverride = LibraryViewStyle.grid);
      } else if (_subTab != 4) {
        setState(() {
          _subTab = 4;
          _activeGroupName = null;
          _groupViewOverride = LibraryViewStyle.grid;
          _rebuildCacheIfNeeded();
        });
      }
    }
    setState(() => _pinchScale = 1.0);
  }

  String _topArtist() {
    final counts = <String, int>{};
    for (final t in widget.tracks) {
      final a = (t['artist'] as String? ?? '').trim();
      if (a.isNotEmpty && !a.toLowerCase().contains('unknown')) {
        counts[a] = (counts[a] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return '';
    return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  void _playSmartMix(String kind) {
    if (widget.tracks.isEmpty) return;
    HapticFeedback.selectionClick();
    final rng = math.Random();
    List<Map<String, dynamic>> mix;
    switch (kind) {
      case 'quick':
        mix = List.of(widget.tracks)..shuffle(rng);
        mix = mix.take(25).toList();
      case 'rated':
        mix = widget.tracks.where((t) => (widget.ratings[t['path']] ?? 0) > 0).toList();
        if (mix.isEmpty) mix = List.of(widget.tracks);
        mix.shuffle(rng);
      case 'artist':
        final top = _topArtist();
        mix = top.isNotEmpty
            ? widget.tracks.where((t) => t['artist'] == top).toList()
            : List.of(widget.tracks);
        mix.shuffle(rng);
      case 'deep':
        mix = List.of(widget.tracks)
          ..sort((a, b) => ((b['durationMs'] as num?)?.toInt() ?? 0).compareTo((a['durationMs'] as num?)?.toInt() ?? 0));
        mix = mix.take(20).toList();
      default:
        mix = List.of(widget.tracks)..shuffle(rng);
    }
    if (mix.isNotEmpty) widget.onPlayQueue(mix, 0);
  }

  void _openViewAndSortMenu(ColorScheme cs) {
    HapticFeedback.selectionClick();
    showIosSpringDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final inGroupRoot = (_subTab == 2 || _subTab == 3 || _subTab == 4) && _activeGroupName == null;
          final curView = _effectiveViewStyle;

          void pickView(LibraryViewStyle next) {
            HapticFeedback.selectionClick();
            if (inGroupRoot) {
              setState(() => _groupViewOverride = next);
            } else {
              widget.onViewStyleChanged?.call(next);
            }
            setDialogState(() {});
          }

          void pickSort(String key) {
            HapticFeedback.selectionClick();
            setState(() {
              _sortBy = key;
              _rebuildCacheIfNeeded();
            });
            setDialogState(() {});
          }

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                  color: const Color(0xD9141422),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.tune_rounded, size: 20, color: cs.primary),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'View & Sort',
                              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                            ),
                          ),
                          SubtleSpringTap(
                            onTap: () => Navigator.pop(ctx),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded, size: 17, color: SwTheme.textSecondary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'VIEW STYLE',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SwTheme.textMuted, letterSpacing: 0.8),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final v in [
                            (LibraryViewStyle.listArt, 'List + Art', Icons.view_agenda_rounded),
                            (LibraryViewStyle.listBasic, 'Compact', Icons.view_headline_rounded),
                            (LibraryViewStyle.grid, 'Grid', Icons.grid_view_rounded),
                          ]) ...[
                            Expanded(
                              child: SubtleSpringTap(
                                onTap: () => pickView(v.$1),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                    color: curView == v.$1
                                        ? cs.primary.withValues(alpha: 0.24)
                                        : Colors.white.withValues(alpha: 0.07),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(v.$3, size: 19, color: curView == v.$1 ? cs.primary : SwTheme.textSecondary),
                                      const SizedBox(height: 4),
                                      Text(
                                        v.$2,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: curView == v.$1 ? cs.primary : SwTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (v.$1 != LibraryViewStyle.grid) const SizedBox(width: 8),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'SORT BY',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SwTheme.textMuted, letterSpacing: 0.8),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final s in [
                            ('title', 'Title', Icons.sort_by_alpha_rounded),
                            ('artist', 'Artist', Icons.person_outline_rounded),
                            ('album', 'Album', Icons.album_outlined),
                            ('duration', 'Duration', Icons.schedule_rounded),
                          ])
                            SubtleSpringTap(
                              onTap: () => pickSort(s.$1),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOutCubic,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                decoration: BoxDecoration(
                                  color: _sortBy == s.$1
                                      ? cs.primary.withValues(alpha: 0.24)
                                      : Colors.white.withValues(alpha: 0.07),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(s.$3, size: 15, color: _sortBy == s.$1 ? cs.primary : SwTheme.textSecondary),
                                    const SizedBox(width: 6),
                                    Text(
                                      s.$2,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: _sortBy == s.$1 ? cs.primary : SwTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _rebuildCacheIfNeeded();
    final cs = Theme.of(context).colorScheme;
    final tracks = _cachedFiltered;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (_searchAnim.value > 0.5 && _query.isEmpty) _closeSearch();
      },
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                // Dynamic Top-Left Feathered Fluffy Back Button (no borders, all-edge feathered blend)
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: (_activeGroupName != null || _subTab != -1)
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 18, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SubtleSpringTap(
                              onTap: _navigateBackUp,
                              child: ShaderMask(
                                shaderCallback: (rect) => const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
                                  stops: [0.0, 0.16, 0.84, 1.0],
                                ).createShader(rect),
                                blendMode: BlendMode.dstIn,
                                child: ShaderMask(
                                  shaderCallback: (rect) => const LinearGradient(
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                    colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
                                    stops: [0.0, 0.08, 0.76, 1.0],
                                  ).createShader(rect),
                                  blendMode: BlendMode.dstIn,
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(14, 9, 28, 9),
                                    decoration: BoxDecoration(
                                      gradient: RadialGradient(
                                        center: const Alignment(-0.25, 0.0),
                                        radius: 1.35,
                                        colors: [
                                          cs.primary.withValues(alpha: 0.24),
                                          cs.primary.withValues(alpha: 0.08),
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.arrow_back_ios_new_rounded,
                                          size: 20,
                                          color: cs.primary,
                                          shadows: [Shadow(color: cs.primary.withValues(alpha: 0.55), blurRadius: 12)],
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          _activeGroupName != null
                                              ? switch (_subTab) {
                                                  2 => 'Albums',
                                                  3 => 'Artists',
                                                  7 => 'Genres',
                                                  8 => 'Folders Hierarchy',
                                                  _ => 'Folders',
                                                }
                                              : 'Library',
                                          style: TextStyle(
                                            fontSize: 18.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.35,
                                            color: Colors.white,
                                            shadows: [Shadow(color: cs.primary.withValues(alpha: 0.42), blurRadius: 14)],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _activeGroupName != null
                              ? ((_subTab == 4 || _subTab == 8) ? _activeGroupName!.split('/').last : _activeGroupName!)
                              : switch (_subTab) {
                                  -1 => MelopiiL10n.label(widget.languageCode, 'library'),
                                  0 => MelopiiL10n.label(widget.languageCode, 'all_songs'),
                                  1 => MelopiiL10n.label(widget.languageCode, 'playlists'),
                                  2 => MelopiiL10n.label(widget.languageCode, 'albums'),
                                  3 => MelopiiL10n.label(widget.languageCode, 'artists'),
                                  4 => MelopiiL10n.label(widget.languageCode, 'folders'),
                                  5 => MelopiiL10n.label(widget.languageCode, 'top_rated'),
                                  6 => MelopiiL10n.label(widget.languageCode, 'queue'),
                                  7 => 'Genres',
                                  8 => 'Folders Hierarchy',
                                  9 => MelopiiL10n.label(widget.languageCode, 'online_music'),
                                  10 => MelopiiL10n.label(widget.languageCode, 'recently_deleted'),
                                  11 => 'Saved',
                                  12 => 'Downloads',
                                  _ => MelopiiL10n.label(widget.languageCode, 'library'),
                                },
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            shadows: [Shadow(color: cs.primary.withValues(alpha: 0.25), blurRadius: 14)],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                  if (widget.onOpenAi != null || widget.onExecuteAiAction != null) ...[
                    SubtleSpringTap(
                      onTap: _toggleAiPanel,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: (_aiOpen ? cs.primary.withValues(alpha: 0.28) : cs.primary.withValues(alpha: 0.16)),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(Icons.pets_rounded, size: 18, color: cs.primary),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  AnimatedBuilder(
                    animation: _searchAnim,
                    builder: (_, child) => Opacity(
                      opacity: (1.0 - _searchAnim.value * 2.0).clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, _searchAnim.value * 24),
                        child: IgnorePointer(ignoring: _searchAnim.value > 0.3, child: child),
                      ),
                    ),
                    child: SubtleSpringTap(
                      onTap: _openSearch,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(Icons.search_rounded, size: 18, color: cs.primary),
                      ),
                    ),
                  ),
                  if (_subTab != -1) ...[
                    const SizedBox(width: 8),
                    SubtleSpringTap(
                      onTap: () => _openViewAndSortMenu(cs),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(Icons.tune_rounded, size: 18, color: cs.primary),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  SubtleSpringTap(
                    onTap: widget.onRescan,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.refresh_rounded, size: 18, color: cs.primary),
                    ),
                  ),
                ],
              ),
            ),

            // Seamless Morphing Searchbar (smoothly glides down & expands horizontally)
            AnimatedBuilder(
              animation: _searchAnim,
              builder: (context, child) {
                final t = Curves.easeOutCubic.transform(_searchAnim.value);
                if (t <= 0.001) return const SizedBox.shrink();
                return ClipRect(
                  child: Align(
                    alignment: Alignment.topRight,
                    heightFactor: t,
                    child: Opacity(
                      opacity: t,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                        child: FractionallySizedBox(
                          widthFactor: 0.20 + 0.80 * t,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 18, color: cs.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        focusNode: _searchFocus,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (v) {
                          if (_subTab == 9) {
                            _onlineSearchCtrl.text = v.trim();
                            _runOnlineSearch(v.trim());
                          }
                        },
                        onChanged: (v) {
                          if (_subTab == 9) {
                            _onlineSearchCtrl.text = v;
                            if (v.trim().isEmpty && _onlineResults.isNotEmpty) {
                              setState(() => _onlineResults = []);
                            }
                            return;
                          }
                          setState(() {
                            _query = v.trim();
                            _rebuildCacheIfNeeded();
                          });
                        },
                        decoration: InputDecoration(
                          hintText: _subTab == 9
                              ? MelopiiL10n.label(widget.languageCode, 'online_search_hint')
                              : MelopiiL10n.label(widget.languageCode, 'search_hint'),
                          hintStyle: const TextStyle(color: SwTheme.textMuted, fontSize: 14),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: SwTheme.textSecondary),
                      onPressed: _closeSearch,
                    ),
                  ],
                ),
              ),
            ),

            // Compact Floating AI Chat Drop Menu (expands smoothly from the AI button)
            AnimatedBuilder(
              animation: _aiPanelAnim,
              builder: (context, child) {
                final t = Curves.easeOutCubic.transform(_aiPanelAnim.value);
                if (t <= 0.001) return const SizedBox.shrink();
                return ClipRect(
                  child: Align(
                    alignment: Alignment.topRight,
                    heightFactor: t,
                    child: Opacity(
                      opacity: t,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                        child: FractionallySizedBox(
                          widthFactor: 0.35 + 0.65 * t,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: _buildFloatingAiPanel(cs),
            ),

            // Top row tab pills removed — Library root shows Poweramp-style category list

            // Folder/Album/Artist breadcrumb when zoomed into a group
            if (_activeGroupName != null && (_subTab == 2 || _subTab == 3 || _subTab == 4 || _subTab == 7 || _subTab == 8))
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
                child: Row(
                  children: [
                    SubtleSpringTap(
                      onTap: () => setState(() {
                        _activeGroupName = null;
                        _rebuildCacheIfNeeded();
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.arrow_back_rounded, size: 15, color: cs.primary),
                            const SizedBox(width: 5),
                            Text(
                              _subTab == 4 ? _activeGroupName!.split('/').last : _activeGroupName!,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    const Text('Pinch in to zoom out', style: TextStyle(fontSize: 11, color: SwTheme.textMuted)),
                  ],
                ),
              ),

            // Pinch In/Out Zoom & Swipe-Down Back Gesture around Library Body (Poweramp folder/view zoom)
            Expanded(
              child: NotificationListener<OverscrollNotification>(
                onNotification: (n) {
                  if (n.overscroll < -28 && (_activeGroupName != null || _subTab == 0 || _subTab == 5 || _subTab == 6)) {
                    _navigateBackUp();
                  }
                  return false;
                },
                child: GestureDetector(
                  onScaleUpdate: (d) {
                    if ((d.scale - 1.0).abs() > 0.05) {
                      setState(() => _pinchScale = d.scale.clamp(0.70, 1.35));
                    }
                  },
                  onScaleEnd: (_) => _handlePinchEnd(),
                  child: AnimatedScale(
                  scale: 1.0 + (_pinchScale - 1.0) * 0.18,
                  duration: const Duration(milliseconds: 90),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 340),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) {
                      return FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.97, end: 1.0).animate(anim),
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey('lib_${_subTab}_${_activeGroupName}_${_effectiveViewStyle.name}_${_query.isNotEmpty}'),
                      child: (_subTab == -1 && _query.isEmpty)
                          ? _buildRootLibrary(cs)
                          : _subTab == 9
                              ? _buildOnlineSearchView(cs)
                              : _subTab == 10
                                  ? _buildRecentlyDeletedView(cs)
                                  : _subTab == 1
                                  ? _buildPlaylistsAndMixes(cs)
                              : tracks.isEmpty
                                  ? Center(
                                      child: SubtleSpringTap(
                                        onTap: widget.onRescan,
                                        child: GlassSurface(
                                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                          child: Text(_subTab == 5 ? 'No Rated Tracks Yet' : 'Scan Audio Library', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
                                        ),
                                      ),
                                    )
                                  : (_subTab == 6 && _query.isEmpty)
                                      ? _buildReorderableQueue(tracks, cs)
                                      : (_subTab <= 0 || _subTab == 5 || _subTab == 6 || _activeGroupName != null)
                                          ? _buildTrackCollection(tracks, cs)
                                      : _buildGrouped(
                                          tracks,
                                          switch (_subTab) {
                                            2 => 'album',
                                            3 => 'artist',
                                            7 => 'genre',
                                            _ => 'folder',
                                          },
                                          cs,
                                        ),
                    ),
                  ),
                  ),
                ),
              ),
            ),
              ],
            ),
            if (_selectionMode)
              Positioned(
                left: 12,
                right: 12,
                bottom: MediaQuery.of(context).padding.bottom + 70,
                child: _buildSelectionBar(tracks, cs),
              ),
          ],
        ),
      ),
    );
  }

  Widget _mixCard(IconData icon, String title, String sub, Color accent, VoidCallback onTap) {
    return SubtleSpringTap(
      scaleDown: 0.95,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: accent),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: SwTheme.textSecondary)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRootLibrary(ColorScheme cs) {
    final categories = <(String, IconData, Color, int, String)>[
      (MelopiiL10n.label(widget.languageCode, 'online_music'), Icons.cloud_queue_rounded, const Color(0xFF38BDF8), 9, 'Stream'),
      (MelopiiL10n.label(widget.languageCode, 'all_songs'), Icons.music_note_rounded, const Color(0xFF6E85D6), 0, '${widget.tracks.length}'),
      ('Saved', Icons.bookmark_rounded, const Color(0xFFFF8FAB), 11, ''),
      ('Downloads', Icons.download_done_rounded, const Color(0xFF34D399), 12, ''),
      (MelopiiL10n.label(widget.languageCode, 'folders'), Icons.folder_rounded, const Color(0xFF5A8DEE), 4, ''),
      ('Folders Hierarchy', Icons.folder_copy_rounded, const Color(0xFF5C6BC0), 8, ''),
      (MelopiiL10n.label(widget.languageCode, 'albums'), Icons.album_rounded, const Color(0xFF7E57C2), 2, ''),
      (MelopiiL10n.label(widget.languageCode, 'artists'), Icons.mic_rounded, const Color(0xFF8E7CC3), 3, ''),
      ('Genres', Icons.piano_rounded, const Color(0xFF9C4E8B), 7, ''),
      (MelopiiL10n.label(widget.languageCode, 'playlists'), Icons.queue_music_rounded, const Color(0xFFA67C52), 1, '${widget.playlists.length}'),
      (MelopiiL10n.label(widget.languageCode, 'top_rated'), Icons.star_rounded, const Color(0xFFD46A8E), 5, ''),
      (MelopiiL10n.label(widget.languageCode, 'queue'), Icons.playlist_play_rounded, const Color(0xFF4DB6AC), 6, '${widget.queue.length}'),
      (MelopiiL10n.label(widget.languageCode, 'recently_deleted'), Icons.delete_outline_rounded, const Color(0xFFFF8A80), 10, widget.trashTracks.isEmpty ? '' : '${widget.trashTracks.length}'),
    ];

    return ListView.builder(
      controller: _rootScrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 175),
      itemCount: categories.length,
      itemBuilder: (context, i) {
        final (label, icon, tint, tabIdx, badge) = categories[i];
        return Padding(
          key: _rootCatKeys.putIfAbsent(tabIdx, () => GlobalKey()),
          padding: const EdgeInsets.only(bottom: 4),
          child: SubtleSpringTap(
            scaleDown: 0.97,
            onTap: () {
              HapticFeedback.selectionClick();
              if (tabIdx == -2) {
                _openSpotifyImportDialog(cs);
                return;
              }
              if (_rootScrollCtrl.hasClients) _savedRootOffset = _rootScrollCtrl.offset;
              setState(() {
                _subTab = tabIdx;
                _activeGroupName = null;
                _rebuildCacheIfNeeded();
              });
              if (tabIdx == 9 && _onlineFeed.isEmpty && !_onlineFeedLoading) {
                _loadOnlineHomeFeed();
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: Colors.transparent,
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tint.withValues(alpha: 0.22),
                      boxShadow: [BoxShadow(color: tint.withValues(alpha: 0.16), blurRadius: 12)],
                    ),
                    child: Icon(icon, size: 24, color: tint.withValues(alpha: 0.98)),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: SwTheme.textPrimary,
                      ),
                    ),
                  ),
                  if (badge.isNotEmpty)
                    Text(
                      badge,
                      style: const TextStyle(fontSize: 12.5, color: SwTheme.textMuted, fontWeight: FontWeight.w500),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildReorderableQueue(List<Map<String, dynamic>> tracks, ColorScheme cs) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
          child: Row(
            children: [
              Text('${tracks.length} queued', style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (widget.onSaveQueueAsPlaylist != null)
                SubtleSpringTap(
                  onTap: widget.onSaveQueueAsPlaylist,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.playlist_add_rounded, size: 15, color: cs.primary),
                        const SizedBox(width: 5),
                        Text('Save as Playlist', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 180),
            itemCount: tracks.length,
            onReorder: (oldIndex, newIndex) => widget.onReorderQueue?.call(oldIndex, newIndex),
            itemBuilder: (_, i) {
              final t = tracks[i];
              final path = t['path'] as String? ?? '$i';
              final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? (t['artUrl'] as String) : path;
              final isCur = path == widget.currentPath;
              return Dismissible(
                key: ValueKey('q_${path}_$i'),
                direction: DismissDirection.endToStart,
                onDismissed: (_) => widget.onRemoveFromQueue?.call(i),
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                ),
                child: Material(
                  color: isCur ? cs.primary.withValues(alpha: 0.12) : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    leading: _buildArtWithOptionalDisc(artKey, 44, 12, isCur, cs),
                    title: Text(
                      t['title'] as String? ?? 'Unknown',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, color: isCur ? cs.primary : SwTheme.textPrimary),
                    ),
                    subtitle: Text(
                      t['artist'] as String? ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary),
                    ),
                    trailing: ReorderableDragStartListener(
                      index: i,
                      child: const Icon(Icons.drag_handle_rounded, color: SwTheme.textMuted),
                    ),
                    onTap: () => _playFromSource(tracks, i, sourceTab: 6, sourceGroup: null),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildArtWithOptionalDisc(String? path, double size, double radius, bool isCur, ColorScheme cs) {
    if (widget.discMode && isCur && widget.telemetry != null) {
      return ListenableBuilder(
        listenable: widget.telemetry!,
        builder: (_, child) => Transform.rotate(
          angle: widget.telemetry!.visPhase * 0.55,
          child: child,
        ),
        child: ClipOval(
          child: Stack(
            alignment: Alignment.center,
            children: [
              TrackArtThumbnail(path: path, size: size, radius: size / 2),
              Container(
                width: (size * 0.24).clamp(9.0, 28.0),
                height: (size * 0.24).clamp(9.0, 28.0),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF0A0A10),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.45), width: 1.4),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        TrackArtThumbnail(path: path, size: size, radius: radius),
        if (isCur)
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.40),
              borderRadius: BorderRadius.circular(radius),
            ),
            child: Icon(Icons.graphic_eq_rounded, color: cs.primary, size: size * 0.42),
          ),
      ],
    );
  }

  Widget _buildTrackCollection(List<Map<String, dynamic>> tracks, ColorScheme cs) {
    final style = _effectiveViewStyle;
    if (style == LibraryViewStyle.grid) {
      return GridView.builder(
        controller: _trackScrollCtrl,
        cacheExtent: 320,
        addAutomaticKeepAlives: false,
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 180),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.84,
        ),
        itemCount: tracks.length,
        itemBuilder: (_, i) {
          final t = tracks[i];
          final path = t['path'] as String? ?? '';
          final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? (t['artUrl'] as String) : path;
          final isCur = path == widget.currentPath;
          final selected = _selectedPaths.contains(path);
          return SubtleSpringTap(
            key: _keyForTrack(path),
            scaleDown: 0.96,
            onTap: () => _selectionMode ? _toggleSelected(path) : _playFromSource(tracks, i),
            child: GestureDetector(
              onLongPress: () => _selectionMode ? _toggleSelected(path) : _enterSelectionMode(path),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: selected
                      ? cs.primary.withValues(alpha: 0.24)
                      : (isCur ? cs.primary.withValues(alpha: 0.16) : Colors.white.withValues(alpha: 0.05)),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Center(
                        child: GestureDetector(
                          onTap: () => _selectionMode ? _toggleSelected(path) : _playFromSource(tracks, i),
                          onLongPress: () => _showTrackArtPopup(t, tracks, i, cs),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              _buildArtWithOptionalDisc(artKey, 140, 14, isCur, cs),
                              if (_selectionMode)
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: Icon(
                                    selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                    color: selected ? cs.primary : Colors.white,
                                    size: 24,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      t['title'] as String? ?? 'Unknown',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isCur ? cs.primary : SwTheme.textPrimary),
                    ),
                    Text(
                      t['artist'] as String? ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: SwTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    final showArt = style == LibraryViewStyle.listArt;
    return ListView.builder(
      controller: _trackScrollCtrl,
      cacheExtent: 320,
      addAutomaticKeepAlives: false,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 180),
      itemCount: tracks.length,
      itemBuilder: (_, i) {
        final t = tracks[i];
        final path = t['path'] as String? ?? '';
        final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? (t['artUrl'] as String) : path;
        final isCur = path == widget.currentPath;
        final selected = _selectedPaths.contains(path);
        return Padding(
          key: _keyForTrack(path),
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: selected
                ? cs.primary.withValues(alpha: 0.22)
                : (isCur ? cs.primary.withValues(alpha: 0.12) : Colors.transparent),
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              dense: !showArt,
              contentPadding: const EdgeInsets.only(left: 14, right: 2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: showArt
                  ? GestureDetector(
                      onTap: () => _selectionMode ? _toggleSelected(path) : _playFromSource(tracks, i),
                      onLongPress: () => _showTrackArtPopup(t, tracks, i, cs),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          _buildArtWithOptionalDisc(artKey, 44, 12, isCur, cs),
                          if (_selectionMode)
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: selected ? 0.52 : 0.34),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                color: selected ? cs.primary : Colors.white,
                                size: 22,
                              ),
                            ),
                        ],
                      ),
                    )
                  : (_selectionMode
                      ? Icon(
                          selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                          color: selected ? cs.primary : Colors.white70,
                          size: 20,
                        )
                      : Icon(
                          isCur ? Icons.graphic_eq_rounded : Icons.music_note_rounded,
                          color: isCur ? cs.primary : SwTheme.textMuted,
                          size: 18,
                        )),
              title: Text(
                t['title'] as String? ?? 'Unknown',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: isCur ? FontWeight.w600 : FontWeight.w500,
                  color: isCur ? cs.primary : SwTheme.textPrimary,
                ),
              ),
              subtitle: Text(
                '${t['artist'] ?? ''} · ${t['album'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_fmt((t['durationMs'] as num?)?.toInt() ?? 0), style: const TextStyle(fontSize: 12, color: SwTheme.textMuted)),
                  if (widget.onTrackAction != null && !_selectionMode)
                    Builder(
                      builder: (btnCtx) => IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.more_vert_rounded, size: 19, color: SwTheme.textMuted),
                        onPressed: () async {
                          final box = btnCtx.findRenderObject() as RenderBox;
                          final pos = box.localToGlobal(Offset.zero);
                          final screen = MediaQuery.of(btnCtx).size;
                          final act = await showSwMenu<String>(
                            context: btnCtx,
                            position: RelativeRect.fromLTRB(
                              pos.dx,
                              pos.dy + box.size.height,
                              screen.width - pos.dx - box.size.width,
                              0,
                            ),
                            items: [
                              SwMenuOption(value: 'play_next', label: MelopiiL10n.label(widget.languageCode, 'play_next'), icon: Icons.playlist_play_rounded),
                              SwMenuOption(value: 'add_queue', label: MelopiiL10n.label(widget.languageCode, 'add_queue'), icon: Icons.queue_music_rounded),
                              SwMenuOption(value: 'add_playlist', label: MelopiiL10n.label(widget.languageCode, 'add_playlist'), icon: Icons.playlist_add_rounded),
                              SwMenuOption(value: 'lyrics', label: MelopiiL10n.label(widget.languageCode, 'lyrics'), icon: Icons.lyrics_outlined),
                              SwMenuOption(value: 'info', label: MelopiiL10n.label(widget.languageCode, 'track_info'), icon: Icons.info_outline_rounded),
                              SwMenuOption(value: 'trash', label: MelopiiL10n.label(widget.languageCode, 'move_to_trash'), icon: Icons.delete_outline_rounded),
                            ],
                          );
                          if (act != null) widget.onTrackAction!(t, act);
                        },
                      ),
                    ),
                ],
              ),
              onTap: () => _selectionMode ? _toggleSelected(path) : _playFromSource(tracks, i),
              onLongPress: () => _selectionMode ? _toggleSelected(path) : _enterSelectionMode(path),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSelectionBar(List<Map<String, dynamic>> tracks, ColorScheme cs) {
    final allSelected = tracks.isNotEmpty && _selectedPaths.length >= tracks.length;
    final selectedTracks = tracks.where((t) => _selectedPaths.contains(t['path'])).toList();
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: const Color(0xEC181822),
            border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        if (allSelected) {
                          _selectedPaths.clear();
                          _selectionMode = false;
                        } else {
                          for (final t in tracks) {
                            final p = t['path'] as String?;
                            if (p != null) _selectedPaths.add(p);
                          }
                        }
                      });
                    },
                    child: Row(
                      children: [
                        Icon(allSelected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 19, color: cs.primary),
                        const SizedBox(width: 6),
                        const Text('All', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  GestureDetector(
                    onTap: () => _selectRange(tracks),
                    child: const Row(
                      children: [
                        Icon(Icons.swap_vert_rounded, size: 19, color: SwTheme.textSecondary),
                        SizedBox(width: 4),
                        Text('Range', style: TextStyle(fontSize: 13, color: SwTheme.textSecondary)),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text('${selectedTracks.length} / ${tracks.length}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 10),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => setState(() {
                      _selectionMode = false;
                      _selectedPaths.clear();
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _selBarBtn(Icons.play_arrow_rounded, 'Play Next', () {
                      for (final t in selectedTracks.reversed) {
                        widget.onTrackAction?.call(t, 'play_next');
                      }
                      setState(() { _selectionMode = false; _selectedPaths.clear(); });
                    }),
                    const SizedBox(width: 14),
                    _selBarBtn(Icons.queue_music_rounded, 'Queue', () {
                      for (final t in selectedTracks) {
                        widget.onTrackAction?.call(t, 'add_queue');
                      }
                      setState(() { _selectionMode = false; _selectedPaths.clear(); });
                    }),
                    const SizedBox(width: 14),
                    _selBarBtn(Icons.add_rounded, 'Playlist', () {
                      for (final t in selectedTracks) {
                        widget.onTrackAction?.call(t, 'add_playlist');
                        break;
                      }
                      setState(() { _selectionMode = false; _selectedPaths.clear(); });
                    }),
                    const SizedBox(width: 14),
                    _selBarBtn(Icons.favorite_rounded, 'Like', () {
                      for (final t in selectedTracks) {
                        widget.onTrackAction?.call(t, 'toggle_rating');
                      }
                      setState(() { _selectionMode = false; _selectedPaths.clear(); });
                    }),
                    const SizedBox(width: 14),
                    _selBarBtn(Icons.edit_rounded, 'Edit Tags', () {
                      if (selectedTracks.isNotEmpty) {
                        widget.onTrackAction?.call(selectedTracks.first, 'edit_tags');
                      }
                      setState(() { _selectionMode = false; _selectedPaths.clear(); });
                    }),
                    const SizedBox(width: 14),
                    _selBarBtn(Icons.info_outline_rounded, 'Track Info', () {
                      if (selectedTracks.isNotEmpty) {
                        widget.onTrackAction?.call(selectedTracks.first, 'info');
                      }
                      setState(() { _selectionMode = false; _selectedPaths.clear(); });
                    }),
                    const SizedBox(width: 14),
                    _selBarBtn(Icons.image_outlined, 'Album Art', () {
                      if (selectedTracks.isNotEmpty) {
                        widget.onTrackAction?.call(selectedTracks.first, 'reload_art');
                      }
                      setState(() { _selectionMode = false; _selectedPaths.clear(); });
                    }),
                    const SizedBox(width: 14),
                    _selBarBtn(Icons.delete_outline_rounded, 'Trash', () {
                      for (final t in selectedTracks) {
                        widget.onTrackAction?.call(t, 'trash');
                      }
                      setState(() { _selectionMode = false; _selectedPaths.clear(); });
                    }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _selBarBtn(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: Colors.white),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(fontSize: 10.5, color: SwTheme.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildPlaylistsAndMixes(ColorScheme cs) {
    final trackMap = {for (final t in widget.tracks) t['path'] as String: t};
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 160),
      children: [
        if (widget.tracks.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Text('AUTO MIXES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
          ),
          SizedBox(
            height: 66,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _mixCard(Icons.shuffle_rounded, 'Quick Mix', '25 shuffled', cs.primary, () => _playSmartMix('quick')),
                const SizedBox(width: 8),
                _mixCard(Icons.favorite_rounded, 'Top Rated', 'Favorites', const Color(0xFFFF79C6), () => _playSmartMix('rated')),
                const SizedBox(width: 8),
                _mixCard(Icons.auto_awesome_rounded, 'Artist Mix', _topArtist().isNotEmpty ? _topArtist() : 'Spotlight', const Color(0xFF8BE9FD), () => _playSmartMix('artist')),
                const SizedBox(width: 8),
                _mixCard(Icons.timelapse_rounded, 'Deep Cuts', 'Longest sets', const Color(0xFFFFB86C), () => _playSmartMix('deep')),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Text('YOUR PLAYLISTS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
        ),
        if (widget.onCreatePlaylist != null)
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.add_rounded, color: cs.primary),
            ),
            title: Text('New Playlist', style: TextStyle(fontWeight: FontWeight.w600, color: cs.primary)),
            onTap: widget.onCreatePlaylist,
          ),
        ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: const Color(0xFF1DB954).withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.playlist_add_check_rounded, color: Color(0xFF1DB954)),
          ),
          title: const Text('Import Spotify Playlist', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF1DB954))),
          subtitle: const Text('Paste any public Spotify playlist link', style: TextStyle(fontSize: 11.5, color: SwTheme.textMuted)),
          onTap: () => _openSpotifyImportDialog(cs),
        ),
        ...widget.playlists.map((pl) {
          final name = pl['name'] as String? ?? 'Playlist';
          final rawItems = pl['items'] as List<dynamic>?;
          final paths = (pl['paths'] as List<dynamic>? ?? []).cast<String>();
          final items = (rawItems != null && rawItems.isNotEmpty)
              ? rawItems.map((e) => Map<String, dynamic>.from(e as Map)).toList()
              : paths.map((p) => trackMap[p]).whereType<Map<String, dynamic>>().toList();
          return ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: SwTheme.surfaceGlass, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.queue_music_rounded, color: cs.primary, size: 20),
            ),
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${items.length} tracks', style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.onDeletePlaylist != null)
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 18, color: SwTheme.textMuted),
                    onPressed: () => widget.onDeletePlaylist!(name),
                  ),
                Icon(Icons.play_arrow_rounded, color: cs.primary),
              ],
            ),
            onTap: items.isEmpty ? null : () => _playFromSource(items, 0, sourceTab: 1, sourceGroup: null),
            onLongPress: items.isEmpty ? null : () => _showGroupArtPopup(name, items, Icons.queue_music_rounded, cs),
          );
        }),
      ],
    );
  }

  Widget _buildGrouped(List<Map<String, dynamic>> tracks, String key, ColorScheme cs) {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final t in tracks) {
      map.putIfAbsent(t[key] as String? ?? 'Unknown', () => []).add(t);
    }
    final keys = map.keys.toList()..sort();
    final fbIcon = key == 'folder' ? Icons.folder_rounded : (key == 'album' ? Icons.album_rounded : Icons.person_rounded);

    if (_effectiveViewStyle == LibraryViewStyle.grid) {
      return GridView.builder(
        controller: _groupScrollCtrl,
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 160),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.88,
        ),
        itemCount: keys.length,
        itemBuilder: (_, i) {
          final name = keys[i];
          final group = map[name]!;
          final display = key == 'folder' ? name.split('/').last : name;
          return GestureDetector(
            key: _groupItemKeys.putIfAbsent(name, () => GlobalKey()),
            onLongPress: () => _showGroupArtPopup(display, group, fbIcon, cs),
            child: SubtleSpringTap(
              scaleDown: 0.96,
              onTap: () {
                if (_groupScrollCtrl.hasClients) _savedGroupOffset = _groupScrollCtrl.offset;
                setState(() {
                  _activeGroupName = name;
                  _rebuildCacheIfNeeded();
                });
              },
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Center(
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _activeGroupName = name;
                            _rebuildCacheIfNeeded();
                          }),
                          onLongPress: () => _showGroupArtPopup(display, group, fbIcon, cs),
                          child: TrackArtThumbnail(
                            path: group.isNotEmpty ? group.first['path'] as String? : null,
                            size: 136,
                            radius: 14,
                            fallbackIcon: fbIcon,
                            fallbackColor: cs.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(display, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    Text('${group.length} tracks', style: const TextStyle(fontSize: 11, color: SwTheme.textSecondary)),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    return ListView.builder(
      controller: _groupScrollCtrl,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 160),
      itemCount: keys.length,
      itemBuilder: (_, i) {
        final name = keys[i];
        final group = map[name]!;
        final display = key == 'folder' ? name.split('/').last : name;
        return ListTile(
          key: _groupItemKeys.putIfAbsent(name, () => GlobalKey()),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          leading: GestureDetector(
            onTap: () => _showGroupArtPopup(display, group, fbIcon, cs),
            child: TrackArtThumbnail(
              path: group.isNotEmpty ? group.first['path'] as String? : null,
              size: 44,
              radius: 12,
              fallbackIcon: fbIcon,
              fallbackColor: cs.primary,
            ),
          ),
          title: Text(display, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${group.length} tracks', style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
          trailing: Icon(Icons.chevron_right_rounded, color: cs.primary),
          onTap: () {
            if (_groupScrollCtrl.hasClients) _savedGroupOffset = _groupScrollCtrl.offset;
            setState(() {
              _activeGroupName = name;
              _rebuildCacheIfNeeded();
            });
          },
          onLongPress: () => _showGroupArtPopup(display, group, fbIcon, cs),
        );
      },
    );
  }

  void _showTrackArtPopup(Map<String, dynamic> track, List<Map<String, dynamic>> queue, int index, ColorScheme cs) {
    HapticFeedback.mediumImpact();
    final path = track['path'] as String? ?? '';
    final ext = path.contains('.') ? path.split('.').last.toLowerCase() : 'audio';
    final dur = _fmt((track['durationMs'] as num?)?.toInt() ?? 0);
    bool liked = (widget.ratings[path] ?? 0) > 0;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Track Actions',
      barrierColor: Colors.black.withValues(alpha: 0.58),
      transitionDuration: const Duration(milliseconds: 240),
      transitionBuilder: (_, anim, __, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(
            CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
      ),
      pageBuilder: (ctx, _, __) => StatefulBuilder(
        builder: (ctx, setPopupState) => Center(
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(34),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  width: MediaQuery.of(ctx).size.width * 0.87,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(34),
                    gradient: RadialGradient(
                      center: const Alignment(-0.5, -0.7),
                      radius: 1.35,
                      colors: [
                        Color.alphaBlend(cs.primary.withValues(alpha: 0.24), const Color(0xDC14141D)),
                        const Color(0xE6101018),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(color: cs.primary.withValues(alpha: 0.22), blurRadius: 36, offset: const Offset(0, 14)),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Poweramp Hero Header: Wide Rounded Art Left + Title/Meta/Thumbs Right
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 108,
                            height: 76,
                            child: TrackArtThumbnail(path: path, size: 108, radius: 16),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track['title'] as String? ?? 'Unknown',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${track['artist'] ?? ''} - ${track['album'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary),
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    const Icon(Icons.music_note_rounded, size: 12, color: SwTheme.textMuted),
                                    const SizedBox(width: 3),
                                    Text('$dur | $ext', style: const TextStyle(fontSize: 11.5, color: SwTheme.textMuted)),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    _paThumbBtn(Icons.thumb_up_alt_outlined, liked, cs, () {
                                      HapticFeedback.selectionClick();
                                      setPopupState(() => liked = !liked);
                                      widget.onTrackAction?.call(track, 'toggle_rating');
                                    }),
                                    const SizedBox(width: 8),
                                    _paThumbBtn(Icons.thumb_down_alt_outlined, false, cs, () {
                                      HapticFeedback.selectionClick();
                                      if (liked) {
                                        setPopupState(() => liked = false);
                                        widget.onTrackAction?.call(track, 'toggle_rating');
                                      }
                                    }),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
                      const SizedBox(height: 10),
                      // Poweramp 2-Column Action Grid
                      _paActionRow(
                        _paActionTile(Icons.play_arrow_rounded, 'Play', () {
                          Navigator.pop(ctx);
                          _playFromSource(queue, index);
                        }),
                        _paActionTile(Icons.playlist_play_rounded, 'Play Next', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'play_next');
                        }),
                      ),
                      _paActionRow(
                        _paActionTile(Icons.add_rounded, 'Playlist', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'add_playlist');
                        }),
                        _paActionTile(Icons.queue_music_rounded, 'Queue', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'add_queue');
                        }),
                      ),
                      _paActionRow(
                        _paActionTile(Icons.image_outlined, 'Album Art', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'reload_art');
                        }),
                        _paActionTile(Icons.lyrics_outlined, 'Lyrics', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'lyrics');
                        }),
                      ),
                      _paActionRow(
                        _paActionTile(Icons.edit_rounded, 'Edit Tags', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'edit_tags');
                        }),
                        _paActionTile(Icons.info_outline_rounded, 'Info/Tags', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'info');
                        }),
                      ),
                      _paActionRow(
                        _paActionTile(Icons.mic_none_rounded, 'Artist', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'goto_artist');
                        }),
                        _paActionTile(Icons.delete_outline_rounded, 'Trash', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'trash');
                        }),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showGroupArtPopup(String title, List<Map<String, dynamic>> group, IconData fbIcon, ColorScheme cs) {
    HapticFeedback.mediumImpact();
    final firstPath = group.isNotEmpty ? group.first['path'] as String? : null;
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Group Actions',
      barrierColor: Colors.black.withValues(alpha: 0.58),
      transitionDuration: const Duration(milliseconds: 240),
      transitionBuilder: (_, anim, __, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(
            CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
      ),
      pageBuilder: (ctx, _, __) => Center(
        child: Material(
          color: Colors.transparent,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(34),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                width: MediaQuery.of(ctx).size.width * 0.87,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(34),
                  gradient: RadialGradient(
                    center: const Alignment(-0.5, -0.7),
                    radius: 1.35,
                    colors: [
                      Color.alphaBlend(cs.primary.withValues(alpha: 0.24), const Color(0xDC14141D)),
                      const Color(0xE6101018),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(color: cs.primary.withValues(alpha: 0.22), blurRadius: 36, offset: const Offset(0, 14)),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 108,
                          height: 76,
                          child: TrackArtThumbnail(
                            path: firstPath,
                            size: 108,
                            radius: 16,
                            fallbackIcon: fbIcon,
                            fallbackColor: cs.primary,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 3),
                              Text('${group.length} tracks', style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
                    const SizedBox(height: 10),
                    _paActionRow(
                      _paActionTile(Icons.play_arrow_rounded, 'Play', () {
                        Navigator.pop(ctx);
                        if (group.isNotEmpty) _playFromSource(group, 0);
                      }),
                      _paActionTile(Icons.shuffle_rounded, 'Shuffle', () {
                        Navigator.pop(ctx);
                        if (group.isNotEmpty) {
                          final shuffled = List.of(group)..shuffle();
                          _playFromSource(shuffled, 0);
                        }
                      }),
                    ),
                    _paActionRow(
                      _paActionTile(Icons.queue_music_rounded, 'Queue', () {
                        Navigator.pop(ctx);
                        for (final t in group) {
                          widget.onTrackAction?.call(t, 'add_queue');
                        }
                      }),
                      _paActionTile(Icons.add_rounded, 'Playlist', () {
                        Navigator.pop(ctx);
                        if (group.isNotEmpty) widget.onTrackAction?.call(group.first, 'add_playlist');
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _paThumbBtn(IconData icon, bool active, ColorScheme cs, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        width: 46,
        height: 29,
        decoration: BoxDecoration(
          color: active ? cs.primary.withValues(alpha: 0.22) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? cs.primary : Colors.white.withValues(alpha: 0.18),
          ),
        ),
        child: Icon(icon, size: 15, color: active ? cs.primary : Colors.white.withValues(alpha: 0.85)),
      ),
    );
  }

  Widget _paActionRow(Widget left, Widget right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: left),
          const SizedBox(width: 8),
          Expanded(child: right),
        ],
      ),
    );
  }

  Widget _paActionTile(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 20, color: Colors.white.withValues(alpha: 0.88)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _loadOnlineHomeFeed() async {
    setState(() {
      _onlineFeedLoading = true;
      _onlineFeedPage = 0;
    });
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getOnlineHomeFeed', {
        'region': widget.regionCode,
        'hl': widget.languageCode,
      });
      if (!mounted) return;
      final sections = (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      setState(() => _onlineFeed = sections);
      final artUrls = sections
          .expand((s) => (s['tracks'] as List<dynamic>? ?? []))
          .map((t) => (t as Map)['artUrl'] as String? ?? '')
          .where((u) => u.isNotEmpty);
      AlbumArtCache.instance.prefetch(artUrls);
    } catch (_) {} finally {
      if (mounted) setState(() => _onlineFeedLoading = false);
    }
  }

  static const List<(String, String)> _extraFeedQueries = [
    ('Global Top Hits', 'Top Global Hits 2025'),
    ('Late Night Lo-Fi', 'Lo-Fi Chill Beats'),
    ('Anime & J-Pop', 'Anime Opening Hits'),
    ('Gym & Phonk', 'Workout Phonk Hits'),
    ('R&B & Soul', 'Smooth R&B Hits'),
    ('Electronic & Dance', 'EDM Dance Hits'),
    ('Acoustic & Cozy', 'Acoustic Chill Mix'),
    ('Indie Spotlight', 'Indie Pop Favorites'),
  ];

  Future<void> _loadMoreOnlineFeed() async {
    if (_loadingMoreOnlineFeed || _onlineFeedLoading) return;
    if (_onlineFeedPage >= _extraFeedQueries.length) return;
    setState(() => _loadingMoreOnlineFeed = true);
    final (secTitle, query) = _extraFeedQueries[_onlineFeedPage];
    _onlineFeedPage++;
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('searchOnlineMusic', {
        'query': query,
        'limit': 12,
        'hl': widget.languageCode,
        'region': widget.regionCode,
      });
      if (!mounted) return;
      final items = (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (items.isNotEmpty) {
        setState(() {
          _onlineFeed = [..._onlineFeed, {'title': secTitle, 'tracks': items}];
        });
        AlbumArtCache.instance.prefetch(
          items.map((t) => t['artUrl'] as String? ?? '').where((u) => u.isNotEmpty),
        );
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loadingMoreOnlineFeed = false);
    }
  }

  Future<void> _runOnlineSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    setState(() => _onlineLoading = true);
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('searchOnlineMusic', {
        'query': q,
        'limit': 25,
        'hl': widget.languageCode,
        'region': widget.regionCode,
      });
      if (!mounted) return;
      setState(() {
        _onlineResults = (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (_) {} finally {
      if (mounted) setState(() => _onlineLoading = false);
    }
  }

  Widget _buildOnlineSearchView(ColorScheme cs) {
    return _buildOnlineSearchViewBody(cs);
  }

  List<Map<String, dynamic>> _sortedOnlineCopy(List<Map<String, dynamic>> list) {
    final copy = List<Map<String, dynamic>>.from(list);
    if (_sortBy == 'title' && copy.length <= 1) return copy;
    copy.sort((a, b) {
      return switch (_sortBy) {
        'artist' => (a['artist'] as String? ?? '').toLowerCase().compareTo((b['artist'] as String? ?? '').toLowerCase()),
        'album' => (a['album'] as String? ?? '').toLowerCase().compareTo((b['album'] as String? ?? '').toLowerCase()),
        'duration' => ((b['durationMs'] as num?)?.toInt() ?? 0).compareTo((a['durationMs'] as num?)?.toInt() ?? 0),
        _ => (a['title'] as String? ?? '').toLowerCase().compareTo((b['title'] as String? ?? '').toLowerCase()),
      };
    });
    return copy;
  }

  Widget _buildOnlineTrackView(List<Map<String, dynamic>> items, ColorScheme cs) {
    if (items.isEmpty) {
      return const Center(child: Text('No tracks found', style: TextStyle(color: SwTheme.textMuted)));
    }
    final style = _effectiveViewStyle;
    if (style == LibraryViewStyle.grid) {
      return GridView.builder(
        cacheExtent: 320,
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 175),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.82,
        ),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final t = items[i];
          final path = t['path'] as String? ?? '';
          final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? t['artUrl'] as String : path;
          final isCur = path == widget.currentPath;
          return SubtleSpringTap(
            scaleDown: 0.96,
            onTap: () => _playFromSource(items, i, sourceTab: 9, sourceGroup: null),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isCur ? cs.primary.withValues(alpha: 0.16) : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: TrackArtThumbnail(path: artKey, size: 132, radius: 16),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t['title'] as String? ?? 'Unknown',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: isCur ? cs.primary : SwTheme.textPrimary),
                  ),
                  Text(
                    t['artist'] as String? ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: SwTheme.textMuted),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    final showArt = style == LibraryViewStyle.listArt;
    return ListView.builder(
      controller: _onlineFeedScrollCtrl,
      cacheExtent: 360,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 175),
      itemCount: items.length + (_loadingMoreOnlineFeed ? 1 : 0),
      itemBuilder: (_, i) {
        if (i >= items.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2.2, color: cs.primary)),
          );
        }
        final t = items[i];
        final path = t['path'] as String? ?? '';
        final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? t['artUrl'] as String : path;
        final isCur = path == widget.currentPath;
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: isCur ? cs.primary.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              dense: !showArt,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: showArt ? TrackArtThumbnail(path: artKey, size: 46, radius: 12) : null,
              title: Text(
                t['title'] as String? ?? 'Unknown',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w600, color: isCur ? cs.primary : SwTheme.textPrimary),
              ),
              subtitle: Text(
                '${t['artist'] ?? ''} • Online',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_downloadingIds.contains(path))
                    const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  else
                    IconButton(
                      icon: const Icon(Icons.download_rounded, size: 20, color: SwTheme.textSecondary),
                      onPressed: () async {
                        final vid = t['videoId'] as String? ?? path.replaceFirst('online://', '');
                        setState(() => _downloadingIds.add(path));
                        try {
                          final saved = await _channel.invokeMethod<String>('downloadOnlineTrack', {
                            'videoId': vid,
                            'title': t['title'] ?? 'Track',
                            'artist': t['artist'] ?? 'Melopii',
                          });
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(saved != null ? 'Saved offline to Music/Melopii' : 'Download failed'),
                              ),
                            );
                            if (saved != null) widget.onRescan();
                          }
                        } finally {
                          if (mounted) setState(() => _downloadingIds.remove(path));
                        }
                      },
                    ),
                  Icon(Icons.play_circle_fill_rounded, color: cs.primary, size: 28),
                ],
              ),
              onTap: () => _playFromSource(items, i, sourceTab: 9, sourceGroup: null),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOnlineSearchViewBody(ColorScheme cs) {
    final flatFeed = _sortedOnlineCopy(
      _onlineFeed
          .expand((s) => (s['tracks'] as List<dynamic>? ?? []))
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
    return Column(
      children: [
        if (_onlineLoading || (_onlineResults.isEmpty && _onlineFeedLoading && _onlineFeed.isEmpty))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: CircularProgressIndicator(color: cs.primary),
          )
        else if (_onlineResults.isEmpty && flatFeed.isNotEmpty)
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadOnlineHomeFeed,
              color: cs.primary,
              child: _buildOnlineTrackView(flatFeed, cs),
            ),
          )
        else if (_onlineResults.isEmpty)
          Expanded(
            child: Center(
              child: SubtleSpringTap(
                onTap: _loadOnlineHomeFeed,
                child: GlassSurface(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Text('Tap to Load Online Music', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: _buildOnlineTrackView(_sortedOnlineCopy(_onlineResults), cs),
          ),
      ],
    );
  }

  Future<void> _openSpotifyImportDialog(ColorScheme cs) async {
    final ctrl = TextEditingController();
    String? errorMsg;
    await showIosSpringDialog<void>(
      context: context,
      barrierDismissible: !_spotifyImporting,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlg) => Dialog(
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
                    const Row(
                      children: [
                        Icon(
                          Icons.playlist_add_check_rounded,
                          color: Color(0xFF1DB954),
                          size: 32,
                          shadows: [Shadow(color: Color(0x661DB954), blurRadius: 14)],
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Spotify Import',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Paste any public Spotify playlist URL or URI. Tracks are matched automatically for streaming.',
                      style: TextStyle(fontSize: 13, color: SwTheme.textSecondary),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: ctrl,
                      enabled: !_spotifyImporting,
                      decoration: InputDecoration(
                        hintText: 'https://open.spotify.com/playlist/...',
                        hintStyle: const TextStyle(fontSize: 13.5, color: SwTheme.textMuted),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.07),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
                      ),
                    ),
                    if (_spotifyImporting) ...[
                      const SizedBox(height: 14),
                      ValueListenableBuilder<(int, int)?>(
                        valueListenable: spotifyProgress,
                        builder: (_, prog, __) {
                          final label = prog == null ? 'Fetching Spotify playlist...' : 'Matching tracks ${prog.$1} / ${prog.$2}...';
                          return Row(
                            children: [
                              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1DB954))),
                              const SizedBox(width: 10),
                              Text(label, style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary)),
                            ],
                          );
                        },
                      ),
                    ],
                    if (errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Text(errorMsg!, style: const TextStyle(fontSize: 12.5, color: Colors.redAccent)),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        SubtleSpringTap(
                          onTap: _spotifyImporting ? null : () => Navigator.pop(dlgCtx),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Text('Cancel', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: SwTheme.textSecondary)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SubtleSpringTap(
                          onTap: _spotifyImporting
                              ? null
                              : () async {
                                  final url = ctrl.text.trim();
                                  if (url.isEmpty) return;
                                  setDlg(() {
                                    _spotifyImporting = true;
                                    errorMsg = null;
                                  });
                                  try {
                                    final res = await _channel.invokeMethod<Map<dynamic, dynamic>>('importSpotifyPlaylist', {'url': url});
                                    if (res != null) {
                                      final name = res['name'] as String? ?? 'Spotify Import';
                                      final rawTracks = (res['tracks'] as List<dynamic>? ?? [])
                                          .map((e) => Map<String, dynamic>.from(e as Map))
                                          .toList();
                                      if (rawTracks.isEmpty) {
                                        setDlg(() {
                                          _spotifyImporting = false;
                                          errorMsg = 'No playable matches found.';
                                        });
                                        return;
                                      }
                                      widget.onImportOnlinePlaylist?.call(name, rawTracks);
                                      if (dlgCtx.mounted) Navigator.pop(dlgCtx);
                                      if (mounted) {
                                        setState(() => _subTab = 1);
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('Imported "$name" (${rawTracks.length} tracks)')),
                                        );
                                      }
                                    }
                                  } catch (e) {
                                    setDlg(() {
                                      _spotifyImporting = false;
                                      errorMsg = e.toString().replaceFirst('PlatformException(SPOTIFY_IMPORT, ', '').replaceAll(', null, null)', '');
                                    });
                                  } finally {
                                    _spotifyImporting = false;
                                  }
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1DB954),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Text('Import', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.black)),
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
      ),
    );
  }

  Widget _buildRecentlyDeletedView(ColorScheme cs) {
    final items = widget.trashTracks;
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_sweep_rounded, size: 54, color: SwTheme.textMuted.withValues(alpha: 0.6)),
            const SizedBox(height: 10),
            const Text('Recently Deleted is empty', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: SwTheme.textSecondary)),
            const SizedBox(height: 4),
            const Text('Moved tracks appear here so you can restore them anytime', style: TextStyle(fontSize: 12.5, color: SwTheme.textMuted)),
          ],
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
          child: Row(
            children: [
              Text('${items.length} deleted tracks', style: const TextStyle(fontSize: 13, color: SwTheme.textSecondary, fontWeight: FontWeight.w600)),
              const Spacer(),
              SubtleSpringTap(
                onTap: () => widget.onEmptyTrash?.call(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text('Empty Trash', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.redAccent)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 175),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final t = items[i];
              final path = t['path'] as String? ?? '';
              final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? (t['artUrl'] as String) : path;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: GlassSurface(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  radius: 18,
                  child: Row(
                    children: [
                      TrackArtThumbnail(path: artKey, size: 46, radius: 12),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t['title'] as String? ?? 'Unknown', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                            Text('${t['artist'] ?? ''} · ${t['album'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Restore',
                        icon: Icon(Icons.restore_rounded, color: cs.primary),
                        onPressed: () => widget.onRestoreTrash?.call(t),
                      ),
                      IconButton(
                        tooltip: 'Delete Forever',
                        icon: const Icon(Icons.delete_forever_rounded, color: Colors.redAccent),
                        onPressed: () => widget.onDeleteForever?.call(t),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
