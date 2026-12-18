import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/art_cache.dart';
import '../engine/melopii_ai.dart';
import '../theme/melopii_theme.dart';

class MelopiiAiTab extends StatefulWidget {
  final List<Map<String, dynamic>> library;
  final String regionCode;
  final String languageCode;
  final double bottomInset;
  final String? currentPath;
  final Future<List<Map<String, dynamic>>> Function(AiAgentResult result) onExecuteAction;
  final void Function(List<Map<String, dynamic>> tracks, int index)? onPlayTracks;
  final VoidCallback onSaveAiPrefs;

  const MelopiiAiTab({
    super.key,
    required this.library,
    required this.regionCode,
    required this.languageCode,
    required this.bottomInset,
    this.currentPath,
    required this.onExecuteAction,
    this.onPlayTracks,
    required this.onSaveAiPrefs,
  });

  @override
  State<MelopiiAiTab> createState() => _MelopiiAiTabState();
}

class _AiChatEntry {
  final int id;
  final bool isUser;
  final String text;
  final String? engine;
  final String? action;
  final List<Map<String, dynamic>> tracks;

  const _AiChatEntry({
    required this.id,
    required this.isUser,
    required this.text,
    this.engine,
    this.action,
    this.tracks = const [],
  });
}

class _MelopiiAiTabState extends State<MelopiiAiTab>
    with TickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  static const _channel = MethodChannel('com.nholm.melopii/system');

  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _geminiCtrl = TextEditingController(text: MelopiiAiEngine.instance.geminiKey);
  final _groqCtrl = TextEditingController(text: MelopiiAiEngine.instance.groqKey);

  late final AnimationController _avatarCtrl;
  late final AnimationController _soundWaveCtrl;
  late final AnimationController _soundMorphCtrl;
  final List<_AiChatEntry> _messages = [
    const _AiChatEntry(
      id: 0,
      isUser: false,
      text: "Pii-pii! ♪ I'm Melo-Pii, your cute music companion~ Ask me to play, stream, shuffle, build a mood mix, or tune your EQ, nya-pii! ✧",
      engine: 'Hybrid Agent',
    ),
  ];

  int _nextId = 1;
  bool _thinking = false;
  bool _showConfig = false;
  bool _hasText = false;
  int _hintIdx = 0;
  Timer? _hintTimer;
  bool _soundSearchOpen = false;
  bool _soundListening = false;
  bool _soundFailed = false;
  int _soundFailCount = 0;
  String _soundStatus = 'Initializing...';
  double _soundLevel = 0.25;

  static const _inputHints = [
    'Ask Melo-Pii to find any song...',
    'Say "chill mix" or "workout mix" ♪',
    'Try "bass boost" or "3d surround"...',
    'Tap the wave icon to Sound Search ✧',
    'Chat about music, artists, or anything...',
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _avatarCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
    _soundWaveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _soundMorphCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _hintTimer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (mounted && !_hasText && _messages.length <= 1) {
        setState(() => _hintIdx = (_hintIdx + 1) % _inputHints.length);
      }
    });
    _ctrl.addListener(_onTextChanged);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSoundSearchLevel' && mounted && _soundSearchOpen) {
        final lvl = (call.arguments as num?)?.toDouble() ?? 0.25;
        setState(() => _soundLevel = lvl.clamp(0.12, 1.0));
      }
    });
    MelopiiAiEngine.instance.historyVersion.addListener(_syncFromHistory);
    _syncFromHistory();
  }

  void _onTextChanged() {
    final next = _ctrl.text.trim().isNotEmpty;
    if (next != _hasText && mounted) setState(() => _hasText = next);
  }

  void _syncFromHistory() {
    final log = MelopiiAiEngine.instance.chatLog;
    if (!mounted) return;
    setState(() {
      _messages.clear();
      if (log.isEmpty) {
        _messages.add(const _AiChatEntry(
          id: 0,
          isUser: false,
          text: "Hey! ♪ I'm Melo-Pii, your music companion. Ask me to find songs local or online, build a mood mix, or tune your EQ~",
          engine: 'Hybrid Agent',
        ));
        _nextId = 1;
      } else {
        for (var i = 0; i < log.length; i++) {
          final m = log[i];
          _messages.add(_AiChatEntry(
            id: i + 1,
            isUser: m['role'] == 'user',
            text: m['text'] ?? '',
            engine: (m['engine'] ?? '').isEmpty ? null : m['engine'],
            action: (m['action'] ?? '').isEmpty ? null : m['action'],
          ));
        }
        _nextId = log.length + 1;
      }
    });
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    _hintTimer?.cancel();
    _ctrl.removeListener(_onTextChanged);
    MelopiiAiEngine.instance.historyVersion.removeListener(_syncFromHistory);
    _avatarCtrl.dispose();
    _soundWaveCtrl.dispose();
    _soundMorphCtrl.dispose();
    _ctrl.dispose();
    _scrollCtrl.dispose();
    _geminiCtrl.dispose();
    _groqCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _thinking) return;
    HapticFeedback.selectionClick();
    _ctrl.clear();
    setState(() {
      _messages.add(_AiChatEntry(id: _nextId++, isUser: true, text: q));
      _thinking = true;
    });
    _scrollToBottom();

    final res = await MelopiiAiEngine.instance.processPrompt(
      prompt: q,
      library: widget.library,
      regionCode: widget.regionCode,
      languageCode: widget.languageCode,
    );
    final matchedTracks = await widget.onExecuteAction(res);
    if (mounted) {
      setState(() {
        _messages.add(_AiChatEntry(
          id: _nextId++,
          isUser: false,
          text: res.reply,
          engine: res.engineUsed,
          action: res.action,
          tracks: matchedTracks,
        ));
        _thinking = false;
      });
      _scrollToBottom();
    }
  }

  (String label, IconData icon)? _badgeForAction(String? action) {
    return switch (action) {
      'stream_query' => ('Streaming', Icons.wifi_tethering_rounded),
      'play_query' => ('Library Play', Icons.library_music_rounded),
      'mood_mix' => ('Mix Built', Icons.queue_music_rounded),
      'set_eq' => ('EQ Tuned', Icons.equalizer_rounded),
      'sleep_timer' => ('Timer Set', Icons.bedtime_rounded),
      'playback' => ('Playback', Icons.play_circle_rounded),
      'find_hybrid' => ('Found', Icons.manage_search_rounded),
      _ => null,
    };
  }

  void _openInlineSoundSearch() {
    HapticFeedback.mediumImpact();
    FocusScope.of(context).unfocus();
    setState(() {
      _soundSearchOpen = true;
      _soundFailCount = 0;
      _soundFailed = false;
    });
    _soundMorphCtrl.forward(from: 0.0);
    _startSoundListening();
  }

  void _closeInlineSoundSearch() {
    if (!_soundSearchOpen) return;
    HapticFeedback.selectionClick();
    _soundWaveCtrl.stop();
    _soundMorphCtrl.reverse().whenComplete(() {
      if (!mounted) return;
      setState(() {
        _soundSearchOpen = false;
        _soundListening = false;
        _soundFailed = false;
      });
    });
  }

  Future<void> _startSoundListening() async {
    if (!mounted || _soundListening) return;
    _soundWaveCtrl.repeat();
    setState(() {
      _soundListening = true;
      _soundFailed = false;
      _soundStatus = 'Initializing...';
      _soundLevel = 0.25;
    });
    try {
      await Future.delayed(const Duration(milliseconds: 220));
      if (!mounted || !_soundSearchOpen) return;
      setState(() => _soundStatus = 'Listening...');
      final wavPath = await _channel.invokeMethod<String>('captureSoundSearch', {'durationMs': 4500});
      if (!mounted || !_soundSearchOpen) return;
      if (wavPath != null) {
        setState(() => _soundStatus = 'Matching melody & lyrics...');
        final hit = await MelopiiAiEngine.instance.identifyWavSample(wavPath);
        if (!mounted || !_soundSearchOpen) return;
        if (hit != null) {
          final q = '${hit['title']} ${hit['artist'] ?? ''}'.trim();
          _closeInlineSoundSearch();
          _send('find $q');
          return;
        }
      }
      _soundWaveCtrl.stop();
      setState(() {
        _soundListening = false;
        _soundFailed = true;
        _soundFailCount++;
        _soundStatus = 'Tap to listen';
      });
    } catch (_) {
      if (!mounted) return;
      _soundWaveCtrl.stop();
      setState(() {
        _soundListening = false;
        _soundFailed = true;
        _soundFailCount++;
        _soundStatus = 'Tap to listen';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs = Theme.of(context).colorScheme;
    final topPad = MediaQuery.of(context).padding.top;
    final ai = MelopiiAiEngine.instance;
    final hasApi = (ai.mode == AiProviderMode.gemini && ai.geminiKey.trim().isNotEmpty) ||
        (ai.mode == AiProviderMode.groq && ai.effectiveGroqKey.isNotEmpty);
    final statusLabel = hasApi
        ? (ai.mode == AiProviderMode.gemini ? 'Online, Gemini 2.5 Flash' : 'Online, Groq 70B')
        : (ai.effectiveGroqKey.isNotEmpty ? 'Hybrid, Offline + Groq' : 'Offline Agentic AI');
    final statusIcon = hasApi
        ? Icons.cloud_done_rounded
        : (ai.effectiveGroqKey.isNotEmpty ? Icons.hub_rounded : Icons.psychology_alt_rounded);
    final statusColor = hasApi
        ? cs.primary
        : (ai.effectiveGroqKey.isNotEmpty ? cs.secondary : SwTheme.textSecondary);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, widget.bottomInset + 10),
      child: Column(
        children: [
          // Cute Header with animated breathing avatar + frosted borderless action pills
          Row(
            children: [
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _avatarCtrl,
                  builder: (_, child) {
                    final t = Curves.easeInOut.transform(_avatarCtrl.value);
                    return Transform.translate(
                      offset: Offset(0, -t * 3.5),
                      child: Transform.scale(scale: 0.96 + t * 0.06, child: child),
                    );
                  },
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [cs.primary.withValues(alpha: 0.34), Colors.transparent],
                      ),
                    ),
                    child: Image.asset(
                      'assets/melopii_agent.png',
                      cacheWidth: 160,
                      cacheHeight: 160,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  children: [
                    const Text(
                      'Melopii AI',
                      style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.6),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: statusLabel,
                      child: Icon(statusIcon, size: 19, color: statusColor),
                    ),
                  ],
                ),
              ),
              SubtleSpringTap(
                onTap: () {
                  HapticFeedback.selectionClick();
                  MelopiiAiEngine.instance.clearHistory();
                },
                child: _FrostedCircleIcon(
                  icon: Icons.refresh_rounded,
                  color: SwTheme.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              SubtleSpringTap(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _showConfig = !_showConfig);
                },
                child: _FrostedCircleIcon(
                  icon: _showConfig ? Icons.expand_less_rounded : Icons.tune_rounded,
                  color: _showConfig ? cs.primary : SwTheme.textPrimary,
                  tint: _showConfig ? cs.primary.withValues(alpha: 0.22) : null,
                ),
              ),
            ],
          ),

          // Smooth iOS AnimatedSwitcher + Size drawer for AI Model, Keys & Device System AI
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) => SizeTransition(
              sizeFactor: anim,
              axisAlignment: -1.0,
              child: FadeTransition(opacity: anim, child: child),
            ),
            child: _showConfig
                ? Padding(
                    key: const ValueKey('ai_cfg_open'),
                    padding: const EdgeInsets.only(top: 12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              for (int idx = 0; idx < 3; idx++) ...[
                                Expanded(
                                  child: Builder(builder: (_) {
                                    final m = const [
                                      (AiProviderMode.offline, 'Offline', Icons.memory_rounded),
                                      (AiProviderMode.gemini, 'Gemini', Icons.cloud_done_rounded),
                                      (AiProviderMode.groq, 'Groq 70B', Icons.bolt_rounded),
                                    ][idx];
                                    final sel = ai.mode == m.$1;
                                    return SubtleSpringTap(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(() => ai.mode = m.$1);
                                        widget.onSaveAiPrefs();
                                      },
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        curve: Curves.easeOutCubic,
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: sel
                                              ? cs.primary.withValues(alpha: 0.26)
                                              : Colors.white.withValues(alpha: 0.07),
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(m.$3, size: 14, color: sel ? cs.primary : SwTheme.textMuted),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: Text(
                                                m.$2,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: sel ? cs.primary : SwTheme.textSecondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                                if (idx < 2) const SizedBox(width: 6),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _geminiCtrl,
                            obscureText: true,
                            onChanged: (v) {
                              ai.geminiKey = v.trim();
                              widget.onSaveAiPrefs();
                            },
                            decoration: InputDecoration(
                              hintText: 'Gemini API Key (gemini-2.5-flash)',
                              hintStyle: const TextStyle(fontSize: 12, color: SwTheme.textMuted),
                              prefixIcon: Icon(Icons.key_rounded, size: 17, color: cs.primary),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.07),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _groqCtrl,
                            obscureText: true,
                            onChanged: (v) {
                              ai.groqKey = v.trim();
                              widget.onSaveAiPrefs();
                            },
                            decoration: InputDecoration(
                              hintText: 'Groq API Key (gpt-oss-20b / qwen3.8)',
                              hintStyle: const TextStyle(fontSize: 12, color: SwTheme.textMuted),
                              prefixIcon: Icon(Icons.bolt_rounded, size: 17, color: cs.secondary),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.07),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('ai_cfg_closed')),
          ),

          const SizedBox(height: 6),

          // Feathered frosted conversation stream (tapping outside closes inline Sound Search)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closeInlineSoundSearch,
              child: RepaintBoundary(
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.white,
                    Colors.white,
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.045, 0.945, 1.0],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: ListView.builder(
                  controller: _scrollCtrl,
                  physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  itemCount: _messages.length + (_thinking ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (_thinking && i == _messages.length) {
                      return _buildThinkingBubble(cs);
                    }
                    final entry = _messages[i];
                    return _IosSpringBubble(
                      key: ValueKey(entry.id),
                      entry: entry,
                      badge: _badgeForAction(entry.action),
                      cs: cs,
                      currentPath: widget.currentPath,
                      onPlayTracks: widget.onPlayTracks,
                    );
                  },
                ),
              ),
            ),
            ),
          ),

          const SizedBox(height: 6),

          // Feathered quick-prompt pills with cute icons
          SizedBox(
            height: 36,
            child: ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Colors.white, Colors.white, Colors.transparent],
                stops: [0.0, 0.92, 1.0],
              ).createShader(bounds),
              blendMode: BlendMode.dstIn,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.only(right: 18),
                children: [
                  for (final chip in [
                    ('Chill mix', Icons.spa_rounded),
                    ('Workout mix', Icons.fitness_center_rounded),
                    ('Boost bass', Icons.graphic_eq_rounded),
                    ('3D spatial', Icons.surround_sound_rounded),
                    ('Shuffle', Icons.shuffle_rounded),
                    ('Sleep 30m', Icons.bedtime_rounded),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SubtleSpringTap(
                        onTap: () => _send(chip.$1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(chip.$2, size: 14, color: cs.primary),
                              const SizedBox(width: 5),
                              Text(
                                chip.$1,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Single frosted input pill that smoothly expands inline into a fixed-ratio full-width Sound Search card
          GestureDetector(
            onVerticalDragEnd: _soundSearchOpen
                ? (d) {
                    if ((d.primaryVelocity ?? 0) > 120) _closeInlineSoundSearch();
                  }
                : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutQuart,
              width: double.infinity,
              height: _soundSearchOpen ? 186 : 54,
              padding: _soundSearchOpen
                  ? const EdgeInsets.fromLTRB(18, 10, 18, 14)
                  : const EdgeInsets.fromLTRB(18, 4, 10, 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: _soundSearchOpen ? 0.12 : 0.10),
                borderRadius: BorderRadius.circular(28),
              ),
              child: _soundSearchOpen
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Slim swipe-down gesture indicator bar
                        Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.30),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        GestureDetector(
                          onTap: _soundFailed ? _startSoundListening : null,
                          child: AnimatedBuilder(
                            animation: Listenable.merge([_soundWaveCtrl, _soundMorphCtrl]),
                            builder: (_, __) => _MorphingSoundWave(
                              morph: Curves.easeOutBack.transform(_soundMorphCtrl.value).clamp(0.0, 1.0),
                              phase: _soundWaveCtrl.value,
                              level: _soundFailed ? 0.0 : _soundLevel,
                              frozen: _soundFailed,
                              color: _soundFailed ? cs.primary.withValues(alpha: 0.55) : cs.primary,
                            ),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _soundStatus,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: _soundFailed ? SwTheme.textSecondary : cs.primary,
                              ),
                            ),
                            if (_soundFailed && _soundFailCount >= 2) ...[
                              const SizedBox(height: 5),
                              const Text(
                                'Melopii couldn\'t find the song, try Google Music Search',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 11.2, color: SwTheme.textMuted),
                              ),
                              const SizedBox(height: 6),
                              SubtleSpringTap(
                                onTap: () => _channel.invokeMethod('launchGoogleSoundSearch'),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: cs.primary.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.music_note_rounded, size: 15, color: cs.primary),
                                      const SizedBox(width: 4),
                                      Text('Google Song Search', style: TextStyle(fontSize: 11.2, fontWeight: FontWeight.w700, color: cs.primary)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    )
                  : Row(
                        children: [
                          Expanded(
                            child: Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                if (!_hasText)
                                  IgnorePointer(
                                    child: AnimatedSwitcher(
                                      duration: const Duration(milliseconds: 340),
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeInCubic,
                                      transitionBuilder: (child, anim) => FadeTransition(
                                        opacity: anim,
                                        child: SlideTransition(
                                          position: Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).animate(anim),
                                          child: child,
                                        ),
                                      ),
                                      child: Text(
                                        _messages.length <= 1 ? _inputHints[_hintIdx] : 'Message Melo-Pii...',
                                        key: ValueKey(_messages.length <= 1 ? _hintIdx : -1),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13.5, color: SwTheme.textMuted),
                                      ),
                                    ),
                                  ),
                                TextField(
                                  controller: _ctrl,
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: _send,
                                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(vertical: 10),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          SubtleSpringTap(
                            onTap: _hasText ? () => _send(_ctrl.text) : _openInlineSoundSearch,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                switchInCurve: Curves.easeOutBack,
                                switchOutCurve: Curves.easeInCubic,
                                transitionBuilder: (child, anim) => FadeTransition(
                                  opacity: anim,
                                  child: ScaleTransition(
                                    scale: anim,
                                    child: RotationTransition(
                                      turns: Tween<double>(begin: 0.88, end: 1.0).animate(anim),
                                      child: child,
                                    ),
                                  ),
                                ),
                                child: Icon(
                                  _hasText ? Icons.send_rounded : Icons.graphic_eq_rounded,
                                  key: ValueKey(_hasText),
                                  color: cs.primary,
                                  size: 26,
                                  shadows: [Shadow(color: cs.primary.withValues(alpha: 0.45), blurRadius: 10)],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThinkingBubble(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 2),
            child: Image.asset('assets/melopii_agent.png', width: 28, height: 28, cacheWidth: 96, cacheHeight: 96, fit: BoxFit.contain),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(22),
                topRight: Radius.circular(22),
                bottomRight: Radius.circular(22),
                bottomLeft: Radius.circular(6),
              ),
            ),
            child: AnimatedBuilder(
              animation: _avatarCtrl,
              builder: (_, _) {
                final t = _avatarCtrl.value;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int idx = 0; idx < 3; idx++) ...[
                        Transform.translate(
                          offset: Offset(0, -3.5 * math.sin((t * math.pi * 2) + idx * 0.9).clamp(0.0, 1.0)),
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.85),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        if (idx < 2) const SizedBox(width: 4),
                      ],
                      const SizedBox(width: 8),
                      Text(
                        'Pii-pii... thinking ♪',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: cs.primary.withValues(alpha: 0.65 + 0.35 * t),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FrostedCircleIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color? tint;

  const _FrostedCircleIcon({
    required this.icon,
    required this.color,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: tint ?? Colors.white.withValues(alpha: 0.10),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: color),
    );
  }
}

class _IosSpringBubble extends StatelessWidget {
  final _AiChatEntry entry;
  final (String label, IconData icon)? badge;
  final ColorScheme cs;
  final String? currentPath;
  final void Function(List<Map<String, dynamic>> tracks, int index)? onPlayTracks;

  const _IosSpringBubble({
    super.key,
    required this.entry,
    required this.badge,
    required this.cs,
    this.currentPath,
    this.onPlayTracks,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = entry.isUser;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(22),
      topRight: const Radius.circular(22),
      bottomLeft: Radius.circular(isUser ? 22 : 6),
      bottomRight: Radius.circular(isUser ? 6 : 22),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutBack,
      builder: (_, v, child) {
        final op = v.clamp(0.0, 1.0);
        final dy = (1.0 - op) * 14.0;
        final sc = 0.92 + 0.08 * v;
        return Opacity(
          opacity: op,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(
              scale: sc,
              alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
              child: child,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 11),
        child: Row(
          mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isUser) ...[
              Image.asset('assets/melopii_agent.png', width: 28, height: 28, cacheWidth: 96, cacheHeight: 96, fit: BoxFit.contain),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                decoration: BoxDecoration(
                  gradient: isUser
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            cs.primary.withValues(alpha: 0.32),
                            cs.secondary.withValues(alpha: 0.22),
                          ],
                        )
                      : null,
                  color: isUser ? null : Colors.white.withValues(alpha: 0.10),
                  borderRadius: radius,
                ),
                child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.text,
                          style: const TextStyle(fontSize: 13.8, height: 1.38, fontWeight: FontWeight.w500),
                        ),
                        if (entry.tracks.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          for (int ti = 0; ti < entry.tracks.length && ti < 5; ti++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: SubtleSpringTap(
                                onTap: () => onPlayTracks?.call(entry.tracks, ti),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: entry.tracks[ti]['path'] == currentPath
                                        ? cs.primary.withValues(alpha: 0.22)
                                        : Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    children: [
                                      TrackArtThumbnail(
                                        path: (entry.tracks[ti]['artUrl'] as String?)?.isNotEmpty == true
                                            ? entry.tracks[ti]['artUrl'] as String
                                            : entry.tracks[ti]['path'] as String?,
                                        size: 38,
                                        radius: 10,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              entry.tracks[ti]['title'] as String? ?? 'Unknown',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.8,
                                                fontWeight: FontWeight.w700,
                                                color: entry.tracks[ti]['path'] == currentPath ? cs.primary : null,
                                              ),
                                            ),
                                            Text(
                                              entry.tracks[ti]['artist'] as String? ?? '',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 11, color: SwTheme.textMuted),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        entry.tracks[ti]['path'] == currentPath
                                            ? Icons.graphic_eq_rounded
                                            : Icons.play_arrow_rounded,
                                        size: 20,
                                        color: cs.primary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                        if (entry.engine != null || badge != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (badge != null) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: cs.primary.withValues(alpha: 0.20),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(badge!.$2, size: 11, color: cs.primary),
                                        const SizedBox(width: 4),
                                        Text(
                                          badge!.$1,
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.primary),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                if (entry.engine != null)
                                  Text(
                                    entry.engine!,
                                    style: const TextStyle(fontSize: 10.5, color: SwTheme.textMuted),
                                  ),
                              ],
                            ),
                          ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MorphingSoundWave extends StatelessWidget {
  final double morph;
  final double phase;
  final double level;
  final bool frozen;
  final Color color;

  const _MorphingSoundWave({
    required this.morph,
    required this.phase,
    required this.level,
    required this.frozen,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    const baseWeights = [0.40, 0.65, 0.92, 0.72, 1.0, 0.76, 0.90, 0.62, 0.38];
    final m = morph.clamp(0.0, 1.0);
    final barW = 2.4 + 2.3 * m;
    final hMargin = 0.8 + 2.0 * m;
    return SizedBox(
      height: 48,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (int i = 0; i < baseWeights.length; i++)
            Builder(
              builder: (_) {
                final iconH = 6.0 + 14.0 * baseWeights[i];
                final wave = frozen
                    ? 0.52
                    : (0.45 + 0.55 * math.sin((phase * 2 * math.pi) + i * 0.72).abs());
                final amp = frozen ? 0.55 : (0.34 + level * 0.95).clamp(0.34, 1.25);
                final waveH = (12.0 + 30.0 * baseWeights[i] * wave * amp).clamp(10.0, 46.0);
                final h = iconH + (waveH - iconH) * m;
                return Container(
                  margin: EdgeInsets.symmetric(horizontal: hMargin),
                  width: barW,
                  height: h,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: (0.65 + 0.35 * baseWeights[i]).clamp(0.0, 1.0)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
