import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/art_cache.dart';
import '../engine/melopii_ai.dart';
import '../theme/melopii_theme.dart';

class HomeTab extends StatefulWidget {
  final List<Map<String, dynamic>> localTracks;
  final List<Map<String, dynamic>> playlists;
  final Map<String, int> ratings;
  final String? currentPath;
  final String regionCode;
  final String languageCode;
  final VoidCallback? onOpenAi;
  final Future<void> Function(AiAgentResult res)? onExecuteAiAction;
  final void Function(List<Map<String, dynamic>> queue, int index) onPlayQueue;
  final ValueChanged<Rect?>? onMorphOriginRect;
  final void Function(String name, List<Map<String, dynamic>> tracks)? onSavePlaylist;
  final Future<void> Function(String name, List<Map<String, dynamic>> tracks)? onDownloadPlaylist;

  const HomeTab({
    super.key,
    required this.localTracks,
    this.playlists = const [],
    this.ratings = const {},
    this.currentPath,
    this.regionCode = 'GLOBAL',
    this.languageCode = 'en',
    this.onOpenAi,
    this.onExecuteAiAction,
    required this.onPlayQueue,
    this.onMorphOriginRect,
    this.onSavePlaylist,
    this.onDownloadPlaylist,
  });

  @override
  State<HomeTab> createState() => HomeTabState();
}

class HomeTabState extends State<HomeTab> with TickerProviderStateMixin {
  static const _channel = MethodChannel('com.nholm.melopii/system');

  late final AnimationController _searchAnim;
  late final AnimationController _aiPanelAnim;
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  final _aiCtrl = TextEditingController();
  final _aiFocus = FocusNode();
  final ScrollController _scrollCtrl = ScrollController();
  final Map<String, GlobalKey> _trackKeys = {};

  bool _searchOpen = false;
  bool _aiOpen = false;
  bool _aiThinking = false;
  bool _aiHasText = false;
  bool _loadingFeed = false;
  bool _loadingMore = false;
  bool _searching = false;
  int _feedPage = 0;

  List<Map<String, dynamic>> _onlineFeed = [];
  List<Map<String, dynamic>> _searchResults = [];
  final List<({bool isUser, String text})> _aiMessages = [
    (isUser: false, text: 'Pii-pii! ♪ Ask me to find any song, build a mix, or tune EQ~'),
  ];

  static const List<(String, String)> _extraHomeQueries = [
    ('Global Top Hits', 'Top Global Hits 2025'),
    ('Chill Vibes', 'Lo-Fi Chill Beats'),
    ('Anime & J-Pop', 'Anime Opening Hits'),
    ('Phonk & Energy', 'Workout Phonk Hits'),
    ('R&B & Velvet', 'Smooth R&B Hits'),
    ('Electronic & Neon', 'EDM Dance Hits'),
    ('Acoustic Nights', 'Acoustic Chill Mix'),
    ('Indie Spotlight', 'Indie Pop Favorites'),
  ];

  @override
  void initState() {
    super.initState();
    _searchAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 240));
    _aiPanelAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 250));
    _aiCtrl.addListener(() {
      final has = _aiCtrl.text.trim().isNotEmpty;
      if (has != _aiHasText && mounted) setState(() => _aiHasText = has);
    });
    _scrollCtrl.addListener(() {
      if (_scrollCtrl.hasClients &&
          _scrollCtrl.position.pixels >= _scrollCtrl.position.maxScrollExtent - 340) {
        _loadMore();
      }
    });
    _loadFeed();
  }

  @override
  void didUpdateWidget(covariant HomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.regionCode != widget.regionCode) {
      _loadFeed();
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
    _scrollCtrl.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String path, [int secIdx = -1]) =>
      _trackKeys.putIfAbsent('s${secIdx}_$path', () => GlobalKey());

  Rect? rectForTrack(String? path) {
    if (path == null || path.isEmpty) return null;
    for (final entry in _trackKeys.entries) {
      if (!entry.key.endsWith('_$path')) continue;
      final ctx = entry.value.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && box.attached) {
        return box.localToGlobal(Offset.zero) & box.size;
      }
    }
    return null;
  }

  static final _variantPenaltyRe = RegExp(
    r'\b(remix|cover|sped up|slowed|reverb|8d|nightcore|karaoke|instrumental|live|acoustic version|tribute|lo-fi version)\b',
    caseSensitive: false,
  );

  List<Map<String, dynamic>> _dedupeAndPrioritizeOriginals(List<Map<String, dynamic>> input, {String? query}) {
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    final ql = query?.toLowerCase().trim() ?? '';

    int scoreTrack(Map<String, dynamic> t) {
      final title = (t['title'] as String? ?? '').toLowerCase();
      final artist = (t['artist'] as String? ?? '').toLowerCase();
      int s = 0;
      if (_variantPenaltyRe.hasMatch(title) || _variantPenaltyRe.hasMatch(artist)) {
        s -= 50;
      } else {
        s += 30;
      }
      if (ql.isNotEmpty) {
        if (title == ql) s += 40;
        if (title.startsWith(ql)) s += 20;
        if (artist.contains(ql)) s += 12;
      }
      return s;
    }

    final sorted = List<Map<String, dynamic>>.from(input)
      ..sort((a, b) => scoreTrack(b).compareTo(scoreTrack(a)));

    for (final t in sorted) {
      final normTitle = (t['title'] as String? ?? '')
          .toLowerCase()
          .replaceAll(RegExp(r'\s*\(.*?\)\s*|\s*\[.*?\]\s*'), ' ')
          .replaceAll(RegExp(r'[^a-z0-9\u00C0-\u024F\u0900-\u09FF\u3040-\u30FF\u4E00-\u9FFF]+'), ' ')
          .trim();
      final normArtist = (t['artist'] as String? ?? '').toLowerCase().trim();
      final key = '$normTitle::$normArtist';
      if (normTitle.isEmpty || !seen.add(key)) continue;
      out.add(t);
    }
    return out;
  }

  Future<void> _loadFeed() async {
    setState(() {
      _loadingFeed = true;
      _feedPage = 0;
    });
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getOnlineHomeFeed', {
        'region': widget.regionCode,
        'hl': widget.languageCode,
      });
      if (!mounted) return;
      final sections = <Map<String, dynamic>>[];
      for (final item in (raw ?? [])) {
        final m = Map<String, dynamic>.from(item as Map);
        final rawTracks = (m['tracks'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final clean = _dedupeAndPrioritizeOriginals(rawTracks);
        if (clean.isNotEmpty) {
          sections.add({'title': m['title'] ?? 'Trending', 'tracks': clean});
        }
      }
      setState(() => _onlineFeed = sections);
      AlbumArtCache.instance.prefetch(
        sections.expand((s) => (s['tracks'] as List<Map<String, dynamic>>))
            .map((t) => t['artUrl'] as String? ?? '')
            .where((u) => u.isNotEmpty),
      );
    } catch (_) {} finally {
      if (mounted) setState(() => _loadingFeed = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loadingFeed || _feedPage >= _extraHomeQueries.length) return;
    setState(() => _loadingMore = true);
    final (secTitle, q) = _extraHomeQueries[_feedPage++];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('searchOnlineMusic', {
        'query': q,
        'limit': 14,
        'hl': widget.languageCode,
        'region': widget.regionCode,
      });
      if (!mounted) return;
      final items = _dedupeAndPrioritizeOriginals(
        (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        query: q,
      );
      if (items.isNotEmpty) {
        setState(() {
          _onlineFeed = [..._onlineFeed, {'title': secTitle, 'tracks': items}];
        });
        AlbumArtCache.instance.prefetch(
          items.map((t) => t['artUrl'] as String? ?? '').where((u) => u.isNotEmpty),
        );
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _runSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    setState(() => _searching = true);
    final localHits = widget.localTracks.where((t) {
      final title = (t['title'] as String? ?? '').toLowerCase();
      final artist = (t['artist'] as String? ?? '').toLowerCase();
      final ql = q.toLowerCase();
      return title.contains(ql) || artist.contains(ql);
    }).toList();
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('searchOnlineMusic', {
        'query': q,
        'limit': 24,
        'hl': widget.languageCode,
        'region': widget.regionCode,
      });
      if (!mounted) return;
      final onlineHits = (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      setState(() {
        _searchResults = _dedupeAndPrioritizeOriginals([...localHits, ...onlineHits], query: q);
      });
    } catch (_) {
      if (mounted) setState(() => _searchResults = _dedupeAndPrioritizeOriginals(localHits, query: q));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _toggleSearch() {
    HapticFeedback.selectionClick();
    if (_aiOpen) _toggleAi();
    setState(() => _searchOpen = !_searchOpen);
    if (_searchOpen) {
      _searchAnim.forward();
      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted) _searchFocus.requestFocus();
      });
    } else {
      _searchFocus.unfocus();
      _searchCtrl.clear();
      _searchResults = [];
      _searchAnim.reverse();
    }
  }

  void _toggleAi() {
    HapticFeedback.selectionClick();
    if (_searchOpen) _toggleSearch();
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
      _aiMessages.add((isUser: true, text: q));
      _aiThinking = true;
    });
    final res = await MelopiiAiEngine.instance.processPrompt(
      prompt: q,
      library: widget.localTracks,
      regionCode: widget.regionCode,
      languageCode: widget.languageCode,
    );
    await widget.onExecuteAiAction?.call(res);
    if (mounted) {
      setState(() {
        _aiMessages.add((isUser: false, text: res.reply));
        _aiThinking = false;
      });
    }
  }

  void _playItem(List<Map<String, dynamic>> list, int idx) {
    final path = list[idx]['path'] as String? ?? '';
    widget.onMorphOriginRect?.call(rectForTrack(path));
    widget.onPlayQueue(list, idx);
  }

  List<Map<String, dynamic>> _buildPersonalizedLocalPicks() {
    if (widget.localTracks.isEmpty) return const [];
    final liked = widget.localTracks.where((t) => (widget.ratings[t['path']] ?? 0) >= 4).toList();
    if (liked.length >= 4) return liked.take(12).toList();
    final copy = List<Map<String, dynamic>>.from(widget.localTracks);
    return copy.take(12).toList();
  }

  List<Map<String, dynamic>> _buildPiiPiiVibesMix(List<Map<String, dynamic>> localPicks) {
    final mixed = <Map<String, dynamic>>[];
    final seen = <String>{};
    void addUnique(Map<String, dynamic> t) {
      final path = t['path'] as String? ?? '';
      if (path.isNotEmpty && seen.add(path)) {
        mixed.add(t);
      }
    }

    // Prioritize top-rated tracks across local & saved playlists, then blend online feed favorites
    final rated = widget.localTracks
        .where((t) => (widget.ratings[t['path'] as String? ?? ''] ?? 0) > 0)
        .toList()
      ..sort((a, b) => (widget.ratings[b['path'] as String? ?? ''] ?? 0)
          .compareTo(widget.ratings[a['path'] as String? ?? ''] ?? 0));
    for (final t in rated.take(6)) {
      addUnique(t);
    }
    for (final pl in widget.playlists.take(2)) {
      final items = (pl['items'] as List<dynamic>?)?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];
      for (final t in items.take(4)) {
        addUnique(t);
      }
    }
    final onlineFlat = _onlineFeed
        .expand((s) => (s['tracks'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>())
        .toList();
    int li = 0, oi = 0;
    while (mixed.length < 16 && (li < localPicks.length || oi < onlineFlat.length)) {
      if (oi < onlineFlat.length) addUnique(onlineFlat[oi++]);
      if (li < localPicks.length && mixed.length < 16) addUnique(localPicks[li++]);
    }
    return mixed;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final topPad = MediaQuery.of(context).padding.top;
    final textPrimary = SwTheme.adaptiveText(context);
    final textSub = SwTheme.adaptiveSubText(context);
    final localPicks = _buildPersonalizedLocalPicks();
    final piiVibes = _buildPiiPiiVibesMix(localPicks);

    final allSections = <Map<String, dynamic>>[
      if (piiVibes.isNotEmpty) {'title': 'Pii-Pii Vibes', 'tracks': piiVibes},
      if (localPicks.isNotEmpty) {'title': 'Your Library', 'tracks': localPicks},
      ..._onlineFeed,
    ];

    return Padding(
      padding: EdgeInsets.only(top: topPad + 6),
      child: Column(
        children: [
          // Top bar: Melopii title + containerless Search (left), AI (middle), Refresh (right)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 16, 8),
            child: Row(
              children: [
                Text(
                  'Melopii',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: textPrimary,
                  ),
                ),
                const Spacer(),
                SubtleSpringTap(
                  onTap: _toggleSearch,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(Icons.search_rounded, size: 26, color: _searchOpen ? cs.primary : textPrimary),
                  ),
                ),
                const SizedBox(width: 6),
                SubtleSpringTap(
                  onTap: _toggleAi,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(Icons.pets_rounded, size: 25, color: _aiOpen ? cs.primary : textPrimary),
                  ),
                ),
                const SizedBox(width: 6),
                SubtleSpringTap(
                  onTap: _loadFeed,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(Icons.refresh_rounded, size: 26, color: textPrimary),
                  ),
                ),
              ],
            ),
          ),

          // Morphing Search Bar
          AnimatedBuilder(
            animation: _searchAnim,
            builder: (_, child) {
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
                      child: child,
                    ),
                  ),
                ),
              );
            },
            child: GlassSurface(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              radius: 20,
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 19, color: cs.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      focusNode: _searchFocus,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _runSearch,
                      onChanged: (v) {
                        if (v.trim().isEmpty && _searchResults.isNotEmpty) {
                          setState(() => _searchResults = []);
                        }
                      },
                      style: TextStyle(color: textPrimary, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Search songs, artists, albums...',
                        hintStyle: TextStyle(color: textSub, fontSize: 13.5),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 18, color: textSub),
                    onPressed: _toggleSearch,
                  ),
                ],
              ),
            ),
          ),

          // Compact Floating AI Drop Panel
          AnimatedBuilder(
            animation: _aiPanelAnim,
            builder: (_, child) {
              final t = Curves.easeOutCubic.transform(_aiPanelAnim.value);
              if (t <= 0.001) return const SizedBox.shrink();
              return ClipRect(
                child: Align(
                  alignment: Alignment.topRight,
                  heightFactor: t,
                  child: Opacity(
                    opacity: t,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: child,
                    ),
                  ),
                ),
              );
            },
            child: GlassSurface(
              padding: const EdgeInsets.all(12),
              radius: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(Icons.pets_rounded, size: 17, color: cs.primary),
                      const SizedBox(width: 7),
                      Text('Melo-Pii Quick DJ', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: textPrimary)),
                      const Spacer(),
                      if (widget.onOpenAi != null)
                        SubtleSpringTap(
                          onTap: () {
                            _toggleAi();
                            widget.onOpenAi!();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            child: Icon(Icons.open_in_full_rounded, size: 15, color: cs.primary),
                          ),
                        ),
                      SubtleSpringTap(
                        onTap: _toggleAi,
                        child: Icon(Icons.close_rounded, size: 18, color: textSub),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 110),
                    child: ListView.builder(
                      shrinkWrap: true,
                      reverse: true,
                      padding: EdgeInsets.zero,
                      itemCount: math.min(_aiMessages.length, 4) + (_aiThinking ? 1 : 0),
                      itemBuilder: (_, idx) {
                        if (_aiThinking && idx == 0) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text('Pii-pii... thinking ♪', style: TextStyle(fontSize: 11.5, color: cs.primary)),
                          );
                        }
                        final msgIdx = _aiThinking ? idx - 1 : idx;
                        final m = _aiMessages[_aiMessages.length - 1 - msgIdx];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Align(
                            alignment: m.isUser ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: m.isUser ? cs.primary.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(m.text, style: TextStyle(fontSize: 12, color: textPrimary)),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _aiCtrl,
                          focusNode: _aiFocus,
                          textInputAction: TextInputAction.send,
                          onSubmitted: _sendQuickAi,
                          style: TextStyle(fontSize: 13, color: textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Find a song, mood mix, or chat...',
                            hintStyle: TextStyle(color: textSub, fontSize: 12),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        child: _aiHasText
                            ? SubtleSpringTap(
                                onTap: () => _sendQuickAi(_aiCtrl.text),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Icon(Icons.arrow_upward_rounded, size: 20, color: cs.primary),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Main Feed / Search Results
          Expanded(
            child: _searching
                ? Center(child: CircularProgressIndicator(color: cs.primary))
                : _searchResults.isNotEmpty
                    ? ListView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 175),
                        itemCount: _searchResults.length,
                        itemBuilder: (_, i) {
                          final t = _searchResults[i];
                          final path = t['path'] as String? ?? '';
                          final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? (t['artUrl'] as String) : path;
                          final isCur = path == widget.currentPath;
                          return Padding(
                            key: _keyFor(path),
                            padding: const EdgeInsets.only(bottom: 8),
                            child: SubtleSpringTap(
                              onTap: () => _playItem(_searchResults, i),
                              child: Row(
                                children: [
                                  TrackArtThumbnail(path: artKey, size: 52, radius: 14),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          t['title'] as String? ?? 'Unknown',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: isCur ? cs.primary : textPrimary),
                                        ),
                                        Text(
                                          t['artist'] as String? ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12, color: textSub),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      )
                    : RefreshIndicator(
                        onRefresh: _loadFeed,
                        color: cs.primary,
                        child: _loadingFeed && _onlineFeed.isEmpty && localPicks.isEmpty
                            ? Center(child: CircularProgressIndicator(color: cs.primary))
                            : ListView.builder(
                                controller: _scrollCtrl,
                                cacheExtent: 420,
                                padding: const EdgeInsets.fromLTRB(18, 4, 18, 175),
                                itemCount: allSections.length + (_loadingMore ? 1 : 0),
                                itemBuilder: (_, secIdx) {
                                  if (secIdx >= allSections.length) {
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 18),
                                      child: Center(child: CircularProgressIndicator(strokeWidth: 2.2, color: cs.primary)),
                                    );
                                  }
                                  final sec = allSections[secIdx];
                                  final secTitle = sec['title'] as String? ?? 'Discover';
                                  final items = (sec['tracks'] as List<dynamic>).cast<Map<String, dynamic>>();
                                  final styleMode = secIdx % 3;

                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 12, bottom: 10),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                secTitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: textPrimary),
                                              ),
                                            ),
                                            if (widget.onSavePlaylist != null)
                                              SubtleSpringTap(
                                                onTap: () {
                                                  widget.onSavePlaylist!(secTitle, items);
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(content: Text('Saved "$secTitle" playlist ♪')),
                                                  );
                                                },
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                                  child: Icon(Icons.bookmark_add_rounded, size: 20, color: cs.primary),
                                                ),
                                              ),
                                            if (widget.onDownloadPlaylist != null && secTitle != 'Your Library')
                                              SubtleSpringTap(
                                                onTap: () => widget.onDownloadPlaylist!(secTitle, items),
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                                  child: Icon(Icons.download_for_offline_rounded, size: 20, color: cs.primary),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (styleMode == 0)
                                        SizedBox(
                                          height: 148,
                                          child: GridView.builder(
                                            scrollDirection: Axis.horizontal,
                                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                              crossAxisCount: 2,
                                              mainAxisSpacing: 10,
                                              crossAxisSpacing: 8,
                                              childAspectRatio: 0.27,
                                            ),
                                            itemCount: items.length,
                                            itemBuilder: (_, i) {
                                              final t = items[i];
                                              final path = t['path'] as String? ?? '';
                                              final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? (t['artUrl'] as String) : path;
                                              final isCur = path == widget.currentPath;
                                              return SubtleSpringTap(
                                                key: _keyFor(path, secIdx),
                                                onTap: () => _playItem(items, i),
                                                child: GlassSurface(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                                  radius: 16,
                                                  child: Row(
                                                    children: [
                                                      TrackArtThumbnail(path: artKey, size: 48, radius: 12),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: Column(
                                                          mainAxisAlignment: MainAxisAlignment.center,
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Text(
                                                              t['title'] as String? ?? 'Unknown',
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: isCur ? cs.primary : textPrimary),
                                                            ),
                                                            Text(
                                                              t['artist'] as String? ?? '',
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                              style: TextStyle(fontSize: 11, color: textSub),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        )
                                      else if (styleMode == 2)
                                        Column(
                                          children: List.generate(math.min(items.length, 5), (i) {
                                            final t = items[i];
                                            final path = t['path'] as String? ?? '';
                                            final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? (t['artUrl'] as String) : path;
                                            final isCur = path == widget.currentPath;
                                            return SubtleSpringTap(
                                              key: _keyFor(path, secIdx),
                                              onTap: () => _playItem(items, i),
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(vertical: 5),
                                                child: Row(
                                                  children: [
                                                    SizedBox(
                                                      width: 24,
                                                      child: Text(
                                                        '${i + 1}',
                                                        textAlign: TextAlign.center,
                                                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: isCur ? cs.primary : textSub),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    TrackArtThumbnail(path: artKey, size: 48, radius: 13),
                                                    const SizedBox(width: 12),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: [
                                                          Text(
                                                            t['title'] as String? ?? 'Unknown',
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: isCur ? cs.primary : textPrimary),
                                                          ),
                                                          Text(
                                                            t['artist'] as String? ?? '',
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: TextStyle(fontSize: 11.5, color: textSub),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          }),
                                        )
                                      else
                                        SizedBox(
                                          height: 178,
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
                                                key: _keyFor(path, secIdx),
                                                onTap: () => _playItem(items, i),
                                                child: SizedBox(
                                                  width: 126,
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      TrackArtThumbnail(path: artKey, size: 126, radius: 20),
                                                      const SizedBox(height: 6),
                                                      Text(
                                                        t['title'] as String? ?? 'Unknown',
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: isCur ? cs.primary : textPrimary),
                                                      ),
                                                      Text(
                                                        t['artist'] as String? ?? '',
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: TextStyle(fontSize: 11, color: textSub),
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
          ),
        ],
      ),
    );
  }
}
