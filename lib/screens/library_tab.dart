import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/art_cache.dart';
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
  final List<Map<String, dynamic>> queue;
  final List<Map<String, dynamic>> playlists;
  final Map<String, int> ratings;
  final String? currentPath;
  final PlayerTelemetry? telemetry;
  final bool discMode;
  final LibraryViewStyle viewStyle;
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
    required this.queue,
    this.playlists = const [],
    this.ratings = const {},
    required this.currentPath,
    this.telemetry,
    this.discMode = false,
    this.viewStyle = LibraryViewStyle.listArt,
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

class LibraryTabState extends State<LibraryTab> with SingleTickerProviderStateMixin {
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
  bool _spotifyImporting = false;
  final Set<String> _downloadingIds = {};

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
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  List<Map<String, dynamic>> _cachedFiltered = const [];
  String _cacheKey = '';

  @override
  void initState() {
    super.initState();
    _searchAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
    _rebuildCacheIfNeeded();
  }

  @override
  void didUpdateWidget(covariant LibraryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tracks != widget.tracks || oldWidget.queue != widget.queue) {
      _cacheKey = '';
      _rebuildCacheIfNeeded();
    }
  }

  @override
  void dispose() {
    _searchAnim.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _onlineSearchCtrl.dispose();
    super.dispose();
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
      setState(() {
        _activeGroupName = null;
        _rebuildCacheIfNeeded();
      });
      return true;
    }
    if (_subTab != -1) {
      setState(() {
        _subTab = -1;
        _activeGroupName = null;
        _rebuildCacheIfNeeded();
      });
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
      setState(() {
        _activeGroupName = null;
        _rebuildCacheIfNeeded();
      });
    } else if (_subTab != -1) {
      setState(() {
        _subTab = -1;
        _activeGroupName = null;
        _rebuildCacheIfNeeded();
      });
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
                // Dynamic Top-Left Poweramp [← Library / Parent] Pill
                AnimatedSize(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutQuart,
                  child: (_activeGroupName != null || _subTab != -1)
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SubtleSpringTap(
                              onTap: _navigateBackUp,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.turn_left_rounded, size: 15, color: cs.primary),
                                    const SizedBox(width: 6),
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
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                    ),
                                  ],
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
                                  -1 => 'Library',
                                  0 => 'All Songs',
                                  1 => 'Playlists',
                                  2 => 'Albums',
                                  3 => 'Artists',
                                  4 => 'Folders',
                                  5 => 'Top Rated',
                                  6 => 'Queue',
                                  7 => 'Genres',
                                  8 => 'Folders Hierarchy',
                                  9 => 'Online Music',
                                  _ => 'Library',
                                },
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                  const SizedBox(width: 8),
                  if (widget.onViewStyleChanged != null)
                    SubtleSpringTap(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        final inGroupRoot = (_subTab == 2 || _subTab == 3 || _subTab == 4) && _activeGroupName == null;
                        final cur = _effectiveViewStyle;
                        final next = LibraryViewStyle.values[(cur.index + 1) % LibraryViewStyle.values.length];
                        if (inGroupRoot) {
                          setState(() => _groupViewOverride = next);
                        } else {
                          widget.onViewStyleChanged!(next);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          switch (_effectiveViewStyle) {
                            LibraryViewStyle.listArt => Icons.view_agenda_rounded,
                            LibraryViewStyle.listBasic => Icons.view_headline_rounded,
                            LibraryViewStyle.grid => Icons.grid_view_rounded,
                          },
                          size: 18,
                          color: cs.primary,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Builder(
                    builder: (btnCtx) => SubtleSpringTap(
                      onTap: () async {
                        final box = btnCtx.findRenderObject() as RenderBox;
                        final pos = box.localToGlobal(Offset.zero);
                        final screen = MediaQuery.of(btnCtx).size;
                        final chosen = await showSwMenu<String>(
                          context: btnCtx,
                          position: RelativeRect.fromLTRB(
                            pos.dx,
                            pos.dy + box.size.height + 6,
                            screen.width - pos.dx - box.size.width,
                            0,
                          ),
                          items: [
                            SwMenuOption(value: 'title', label: 'Sort by Title', icon: Icons.sort_by_alpha_rounded, selected: _sortBy == 'title'),
                            SwMenuOption(value: 'artist', label: 'Sort by Artist', icon: Icons.person_outline_rounded, selected: _sortBy == 'artist'),
                            SwMenuOption(value: 'album', label: 'Sort by Album', icon: Icons.album_outlined, selected: _sortBy == 'album'),
                            SwMenuOption(value: 'duration', label: 'Sort by Duration', icon: Icons.schedule_rounded, selected: _sortBy == 'duration'),
                          ],
                        );
                        if (chosen != null) {
                          setState(() {
                            _sortBy = chosen;
                            _rebuildCacheIfNeeded();
                          });
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(Icons.sort_rounded, size: 18, color: cs.primary),
                      ),
                    ),
                  ),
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
                              ? 'Search mainstream songs, artists...'
                              : 'Search songs, artists, albums',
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
                    duration: const Duration(milliseconds: 300),
                    switchInCurve: const Interval(0.32, 1.0, curve: Curves.easeOutCubic),
                    switchOutCurve: const Interval(0.0, 0.36, curve: Curves.easeInCubic),
                    transitionBuilder: (child, anim) {
                      return FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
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
      ('All Songs', Icons.music_note_rounded, const Color(0xFF6E85D6), 0, '${widget.tracks.length}'),
      ('Folders', Icons.folder_rounded, const Color(0xFF5A8DEE), 4, ''),
      ('Folders Hierarchy', Icons.folder_copy_rounded, const Color(0xFF5C6BC0), 8, ''),
      ('Albums', Icons.album_rounded, const Color(0xFF7E57C2), 2, ''),
      ('Artists', Icons.mic_rounded, const Color(0xFF8E7CC3), 3, ''),
      ('Genres', Icons.piano_rounded, const Color(0xFF9C4E8B), 7, ''),
      ('Playlists', Icons.queue_music_rounded, const Color(0xFFA67C52), 1, '${widget.playlists.length}'),
      ('Top Rated', Icons.star_rounded, const Color(0xFFD46A8E), 5, ''),
      ('Queue', Icons.playlist_play_rounded, const Color(0xFF4DB6AC), 6, '${widget.queue.length}'),
      ('Online Music', Icons.cloud_queue_rounded, const Color(0xFF38BDF8), 9, 'Stream'),
      ('Import Spotify Playlist', Icons.playlist_add_check_rounded, const Color(0xFF1DB954), -2, 'Import'),
    ];

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 175),
      itemCount: categories.length,
      itemBuilder: (context, i) {
        final (label, icon, tint, tabIdx, badge) = categories[i];
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: SubtleSpringTap(
            scaleDown: 0.97,
            onTap: () {
              HapticFeedback.selectionClick();
              if (tabIdx == -2) {
                _openSpotifyImportDialog(cs);
                return;
              }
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
                        icon: const Icon(Icons.more_vert_rounded, size: 18, color: SwTheme.textMuted),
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
                            items: const [
                              SwMenuOption(value: 'play_next', label: 'Play Next', icon: Icons.playlist_play_rounded),
                              SwMenuOption(value: 'add_queue', label: 'Add to Queue', icon: Icons.queue_music_rounded),
                              SwMenuOption(value: 'add_playlist', label: 'Add to Playlist', icon: Icons.playlist_add_rounded),
                              SwMenuOption(value: 'lyrics', label: 'Lyrics', icon: Icons.lyrics_outlined),
                              SwMenuOption(value: 'info', label: 'Track Info', icon: Icons.info_outline_rounded),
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _selBarBtn(Icons.add_rounded, 'Playlist', () {
                    for (final t in selectedTracks) {
                      widget.onTrackAction?.call(t, 'add_playlist');
                      break;
                    }
                    setState(() { _selectionMode = false; _selectedPaths.clear(); });
                  }),
                  _selBarBtn(Icons.queue_music_rounded, 'Queue', () {
                    for (final t in selectedTracks) {
                      widget.onTrackAction?.call(t, 'add_queue');
                    }
                    setState(() { _selectionMode = false; _selectedPaths.clear(); });
                  }),
                  _selBarBtn(Icons.play_arrow_rounded, 'Play Next', () {
                    for (final t in selectedTracks.reversed) {
                      widget.onTrackAction?.call(t, 'play_next');
                    }
                    setState(() { _selectionMode = false; _selectedPaths.clear(); });
                  }),
                  _selBarBtn(Icons.info_outline_rounded, 'Info/Tags', () {
                    if (selectedTracks.isNotEmpty) {
                      widget.onTrackAction?.call(selectedTracks.first, 'info');
                    }
                    setState(() { _selectionMode = false; _selectedPaths.clear(); });
                  }),
                  _selBarBtn(Icons.image_outlined, 'Album Art', () {
                    if (selectedTracks.isNotEmpty) {
                      widget.onTrackAction?.call(selectedTracks.first, 'reload_art');
                    }
                    setState(() { _selectionMode = false; _selectedPaths.clear(); });
                  }),
                ],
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
            onLongPress: () => _showGroupArtPopup(display, group, fbIcon, cs),
            child: SubtleSpringTap(
              scaleDown: 0.96,
              onTap: () => setState(() {
                _activeGroupName = name;
                _rebuildCacheIfNeeded();
              }),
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
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 160),
      itemCount: keys.length,
      itemBuilder: (_, i) {
        final name = keys[i];
        final group = map[name]!;
        final display = key == 'folder' ? name.split('/').last : name;
        return ListTile(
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
          onTap: () => setState(() {
            _activeGroupName = name;
            _rebuildCacheIfNeeded();
          }),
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
                        _paActionTile(Icons.album_outlined, 'Album', () {
                          Navigator.pop(ctx);
                          widget.onTrackAction?.call(track, 'goto_album');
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
    setState(() => _onlineFeedLoading = true);
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getOnlineHomeFeed');
      if (!mounted) return;
      setState(() {
        _onlineFeed = (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (_) {} finally {
      if (mounted) setState(() => _onlineFeedLoading = false);
    }
  }

  Future<void> _runOnlineSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    setState(() => _onlineLoading = true);
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('searchOnlineMusic', {'query': q, 'limit': 25});
      if (!mounted) return;
      setState(() {
        _onlineResults = (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (_) {} finally {
      if (mounted) setState(() => _onlineLoading = false);
    }
  }

  Widget _buildOnlineSearchView(ColorScheme cs) {
    return Column(
      children: [
        if (_subTab == 9) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.graphic_eq_rounded, size: 15, color: cs.primary),
                      const SizedBox(width: 6),
                      Text(
                        'Mainstream Stream',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                SubtleSpringTap(
                  onTap: () => _openSpotifyImportDialog(cs),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1DB954).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.playlist_add_check_rounded, size: 16, color: Color(0xFF1DB954)),
                        SizedBox(width: 6),
                        Text(
                          'Spotify Import',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF1DB954)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          AnimatedBuilder(
            animation: _searchAnim,
            builder: (_, __) {
              if (_searchAnim.value < 0.1 || _onlineResults.isNotEmpty || _onlineLoading) {
                return const SizedBox.shrink();
              }
              const suggestions = [
                'The Weeknd',
                'Taylor Swift',
                'Sabrina Carpenter',
                'Billie Eilish',
                'Bruno Mars',
                'Arijit Singh',
                'Kendrick Lamar',
                'Lo-Fi Beats',
              ];
              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.09), width: 0.7),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.auto_awesome_rounded, size: 14, color: cs.primary),
                              const SizedBox(width: 6),
                              Text(
                                'Trending Searches',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SwTheme.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: suggestions.map((s) {
                              return SubtleSpringTap(
                                onTap: () {
                                  _searchCtrl.text = s;
                                  _onlineSearchCtrl.text = s;
                                  _runOnlineSearch(s);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: cs.primary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    s,
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cs.primary),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
        if (_onlineLoading || (_onlineResults.isEmpty && _onlineFeedLoading && _onlineFeed.isEmpty))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: CircularProgressIndicator(color: cs.primary),
          )
        else if (_onlineResults.isEmpty && _onlineFeed.isNotEmpty)
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadOnlineHomeFeed,
              color: cs.primary,
              child: ListView.builder(
                cacheExtent: 320,
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 175),
                itemCount: _onlineFeed.length,
                itemBuilder: (_, secIdx) {
                  final sec = _onlineFeed[secIdx];
                  final secTitle = sec['title'] as String? ?? 'Discover';
                  final items = (sec['tracks'] as List<dynamic>? ?? [])
                      .map((e) => Map<String, dynamic>.from(e as Map))
                      .toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 10),
                        child: Text(
                          secTitle,
                          style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                        ),
                      ),
                      SizedBox(
                        height: 176,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 12),
                          itemBuilder: (_, i) {
                            final t = items[i];
                            final path = t['path'] as String? ?? '';
                            final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? (t['artUrl'] as String) : path;
                            final isCur = path == widget.currentPath;
                            return SubtleSpringTap(
                              scaleDown: 0.96,
                              onTap: () => _playFromSource(items, i, sourceTab: 9, sourceGroup: null),
                              child: SizedBox(
                                width: 124,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Stack(
                                      children: [
                                        TrackArtThumbnail(path: artKey, size: 124, radius: 18),
                                        if (isCur)
                                          Positioned(
                                            right: 6,
                                            bottom: 6,
                                            child: Container(
                                              padding: const EdgeInsets.all(5),
                                              decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primary),
                                              child: const Icon(Icons.graphic_eq_rounded, size: 14, color: Colors.black),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      t['title'] as String? ?? 'Unknown',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: isCur ? cs.primary : SwTheme.textPrimary),
                                    ),
                                    Text(
                                      t['artist'] as String? ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11, color: SwTheme.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  );
                },
              ),
            ),
          )
        else if (_onlineResults.isEmpty)
          Expanded(
            child: Center(
              child: SubtleSpringTap(
                onTap: _loadOnlineHomeFeed,
                child: GlassSurface(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Text('Tap to Load Online Feed', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 175),
              itemCount: _onlineResults.length,
              itemBuilder: (_, i) {
                final t = _onlineResults[i];
                final path = t['path'] as String? ?? '';
                final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? t['artUrl'] as String : path;
                final isCur = path == widget.currentPath;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Material(
                    color: isCur ? cs.primary.withValues(alpha: 0.14) : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      leading: TrackArtThumbnail(path: artKey, size: 46, radius: 12),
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
                      onTap: () => _playFromSource(_onlineResults, i, sourceTab: 9, sourceGroup: null),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Future<void> _openSpotifyImportDialog(ColorScheme cs) async {
    final ctrl = TextEditingController();
    String? errorMsg;
    await showDialog<void>(
      context: context,
      barrierDismissible: !_spotifyImporting,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlg) => AlertDialog(
          backgroundColor: const Color(0xFF171722),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Row(
            children: [
              Icon(Icons.playlist_add_check_rounded, color: Color(0xFF1DB954), size: 26),
              SizedBox(width: 10),
              Text('Import Spotify Playlist', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste any public Spotify playlist URL or URI. Tracks are matched automatically for streaming.',
                style: TextStyle(fontSize: 12.5, color: SwTheme.textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                enabled: !_spotifyImporting,
                decoration: InputDecoration(
                  hintText: 'https://open.spotify.com/playlist/...',
                  hintStyle: const TextStyle(fontSize: 13, color: SwTheme.textMuted),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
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
                Text(errorMsg!, style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: _spotifyImporting ? null : () => Navigator.pop(dlgCtx),
              child: const Text('Cancel', style: TextStyle(color: SwTheme.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1DB954),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _spotifyImporting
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
              child: const Text('Import', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}
