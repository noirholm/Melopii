import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../engine/art_cache.dart';
import '../engine/player_state.dart';
import '../engine/melopii_ffi.dart';
import '../theme/melopii_theme.dart';
import 'lyrics_sheet.dart';
import 'milk_visualizer.dart';
import 'wave_seekbar.dart';

enum VisMode {
  overshadow,
  withAlbumArt,
  fullScreen,
}

enum _CenterStageMode {
  cover,
  lyrics,
  bento,
}

class MorphingPlayerOverlay extends StatefulWidget {
  final double progress;
  final double miniBottom;
  final Rect? morphOriginRect;
  final Map<String, dynamic>? currentTrack;
  final List<Map<String, dynamic>> queue;
  final int queueIndex;
  final Uint8List? albumArt;
  final PlayerTelemetry telemetry;
  final List<double> waveformBars;
  final MilkPresetConfig visPreset;
  final List<Map<String, dynamic>> visPresets;
  final int visIndex;
  final ValueChanged<int> onSelectVisPreset;
  final VisAutoMode visAutoMode;
  final VoidCallback onCycleVisAutoMode;
  final bool visEnabled;
  final double visOpacity;
  final VisMode visMode;
  final SeekbarStyle seekbarStyle;
  final AlbumArtStyle albumArtStyle;
  final bool eqEnabled;
  final bool shuffle;
  final int repeatMode;
  final bool monoEnabled;
  final double tempo;
  final int rating;
  final double albumCornerRadius;
  final int? sleepMinutesRemaining;
  final bool showSeekButtons;
  final String playerControlStyle; // 'fluffy', 'studio', 'minimal'
  final bool isLoading;

  final ValueChanged<double> onDragUpdate;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onExpand;
  final VoidCallback onCollapse;
  final VoidCallback onPlayPause;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<int>? onSeekRelative;
  final ValueChanged<int> onSelectQueueIndex;
  final VoidCallback onToggleShuffle;
  final VoidCallback onToggleRepeat;
  final VoidCallback onToggleMono;
  final VoidCallback onToggleRating;
  final ValueChanged<int> onSeek;
  final VoidCallback onCycleVis;
  final VoidCallback onCycleVisMode;
  final VoidCallback onOpenSleepTimer;
  final VoidCallback onOpenTempo;
  final VoidCallback onOpenAudioInfo;
  final VoidCallback onOpenEq;
  final VoidCallback onZoomOutToFolder;
  final void Function(Map<String, dynamic> track, String action) onTrackAction;

  const MorphingPlayerOverlay({
    super.key,
    required this.progress,
    required this.miniBottom,
    this.morphOriginRect,
    required this.currentTrack,
    required this.queue,
    required this.queueIndex,
    required this.albumArt,
    required this.telemetry,
    required this.waveformBars,
    required this.visPreset,
    this.visPresets = const [],
    this.visIndex = 0,
    required this.onSelectVisPreset,
    this.visAutoMode = VisAutoMode.off,
    required this.onCycleVisAutoMode,
    required this.visEnabled,
    this.visOpacity = 0.85,
    this.visMode = VisMode.overshadow,
    this.seekbarStyle = SeekbarStyle.ecg,
    this.albumArtStyle = AlbumArtStyle.animeFrame,
    this.eqEnabled = true,
    required this.shuffle,
    required this.repeatMode,
    required this.monoEnabled,
    required this.tempo,
    required this.rating,
    required this.albumCornerRadius,
    required this.sleepMinutesRemaining,
    this.showSeekButtons = false,
    this.playerControlStyle = 'fluffy',
    this.isLoading = false,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onExpand,
    required this.onCollapse,
    required this.onPlayPause,
    required this.onPrev,
    required this.onNext,
    this.onSeekRelative,
    required this.onSelectQueueIndex,
    required this.onToggleShuffle,
    required this.onToggleRepeat,
    required this.onToggleMono,
    required this.onToggleRating,
    required this.onSeek,
    required this.onCycleVis,
    required this.onCycleVisMode,
    required this.onOpenSleepTimer,
    required this.onOpenTempo,
    required this.onOpenAudioInfo,
    required this.onOpenEq,
    required this.onZoomOutToFolder,
    required this.onTrackAction,
  });

  @override
  State<MorphingPlayerOverlay> createState() => _MorphingPlayerOverlayState();
}

class _MorphingPlayerOverlayState extends State<MorphingPlayerOverlay> with TickerProviderStateMixin {
  late PageController _artPageCtrl;
  int? _programmaticPageTarget;
  bool _isUserScrollingPage = false;
  _CenterStageMode _stageMode = _CenterStageMode.cover;
  bool _visMenuOpen = false;
  bool _fsChromeHidden = false;
  Timer? _fsIdleTimer;
  double _coverPinchScale = 1.0;
  final Map<int, Offset> _coverPointers = {};
  double? _initialPinchDist;
  late final AnimationController _playPauseCtrl;
  late final AnimationController _discMorphCtrl;
  late final AnimationController _lyricsCtrl;
  final GlobalKey<LyricsSheetState> _lyricsKey = GlobalKey<LyricsSheetState>();
  bool _lyricsNavVisible = true;
  Timer? _lyricsNavTimer;
  final ValueNotifier<double> _discAngle = ValueNotifier<double>(0.0);
  double _prevNudge = 0.0;
  double _nextNudge = 0.0;
  double _lastVisPhase = 0.0;
  bool _djTracking = false;
  bool _djEngaged = false;
  double? _djLastAngle;
  double _djAccumAngle = 0.0;
  Offset? _djStartPos;
  int _djLastAudioMs = 0;

  @override
  void initState() {
    super.initState();
    _artPageCtrl = PageController(
      viewportFraction: 1.0,
      initialPage: widget.queueIndex.clamp(0, math.max(0, widget.queue.length - 1)),
    );
    _playPauseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: widget.telemetry.isPlaying ? 1.0 : 0.0,
    );
    final initDisc = widget.visEnabled && widget.visMode == VisMode.withAlbumArt;
    _discMorphCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: initDisc ? 1.0 : 0.0,
    );
    _lyricsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      value: 0.0,
    );
    _lastVisPhase = widget.telemetry.visPhase;
    widget.telemetry.addListener(_onTelemetryTick);
    _scheduleFullScreenTimer();
  }

  void _onTelemetryTick() {
    if (!mounted) return;
    if (widget.telemetry.isPlaying) {
      if (_playPauseCtrl.status != AnimationStatus.completed &&
          _playPauseCtrl.status != AnimationStatus.forward) {
        _playPauseCtrl.forward();
      }
    } else {
      if (_playPauseCtrl.status != AnimationStatus.dismissed &&
          _playPauseCtrl.status != AnimationStatus.reverse) {
        _playPauseCtrl.reverse();
      }
    }
    final dp = (widget.telemetry.visPhase - _lastVisPhase).clamp(0.0, 0.25);
    _lastVisPhase = widget.telemetry.visPhase;
    final wantDisc = widget.visEnabled && widget.visMode == VisMode.withAlbumArt;
    if (wantDisc && widget.telemetry.isPlaying && !_djEngaged) {
      _discAngle.value += dp * 0.55;
    }
  }

  void _scheduleFullScreenTimer() {
    _fsIdleTimer?.cancel();
    if (widget.visEnabled &&
        widget.visMode == VisMode.fullScreen &&
        widget.progress > 0.95 &&
        _stageMode == _CenterStageMode.cover) {
      _fsIdleTimer = Timer(const Duration(seconds: 4), () {
        if (mounted && widget.visMode == VisMode.fullScreen && widget.progress > 0.95) {
          setState(() => _fsChromeHidden = true);
        }
      });
    } else if (_fsChromeHidden) {
      _fsChromeHidden = false;
    }
  }

  void _revealChromeFromFullScreen() {
    if (_fsChromeHidden) setState(() => _fsChromeHidden = false);
    _scheduleFullScreenTimer();
  }

  void _showLyricsNavTemporarily() {
    _lyricsNavTimer?.cancel();
    if (!_lyricsNavVisible && mounted) {
      setState(() => _lyricsNavVisible = true);
    }
    _lyricsNavTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted && _stageMode == _CenterStageMode.lyrics) {
        setState(() => _lyricsNavVisible = false);
      }
    });
  }

  void _setStage(_CenterStageMode mode) {
    _revealChromeFromFullScreen();
    setState(() => _stageMode = mode);
    if (mode == _CenterStageMode.lyrics) {
      _lyricsCtrl.forward();
      _showLyricsNavTemporarily();
    } else {
      _lyricsNavTimer?.cancel();
      _lyricsCtrl.reverse();
    }
    _scheduleFullScreenTimer();
  }

  @override
  void didUpdateWidget(covariant MorphingPlayerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final queueChanged = widget.queue != oldWidget.queue ||
        widget.queue.length != oldWidget.queue.length ||
        (widget.queue.isNotEmpty &&
            oldWidget.queue.isNotEmpty &&
            widget.queue.first['path'] != oldWidget.queue.first['path']);
    final idxChanged = widget.queueIndex != oldWidget.queueIndex;
    if ((queueChanged || idxChanged) &&
        widget.queueIndex >= 0 &&
        widget.queueIndex < widget.queue.length) {
      if (_artPageCtrl.positions.length == 1) {
        final currentPage = _artPageCtrl.page?.round() ?? -1;
        if (queueChanged || (currentPage - widget.queueIndex).abs() > 2) {
          _programmaticPageTarget = widget.queueIndex;
          _artPageCtrl.jumpToPage(widget.queueIndex);
          _programmaticPageTarget = null;
        } else if (currentPage != widget.queueIndex) {
          _programmaticPageTarget = widget.queueIndex;
          _artPageCtrl
              .animateToPage(
                widget.queueIndex,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
              )
              .whenComplete(() {
                if (_programmaticPageTarget == widget.queueIndex) {
                  _programmaticPageTarget = null;
                }
              });
        }
      } else {
        _artPageCtrl.dispose();
        _artPageCtrl = PageController(viewportFraction: 1.0, initialPage: widget.queueIndex);
      }
    }
    if (widget.progress < 0.85 && (_stageMode != _CenterStageMode.cover || _fsChromeHidden || _visMenuOpen)) {
      _stageMode = _CenterStageMode.cover;
      _fsChromeHidden = false;
      _visMenuOpen = false;
    }
    if (!widget.visEnabled && _visMenuOpen) {
      _visMenuOpen = false;
    }
    if (widget.visMode != oldWidget.visMode || widget.progress != oldWidget.progress || widget.visEnabled != oldWidget.visEnabled) {
      _scheduleFullScreenTimer();
    }
    final wantDisc = widget.visEnabled && widget.visMode == VisMode.withAlbumArt;
    if (wantDisc) {
      if (_discMorphCtrl.status != AnimationStatus.completed &&
          _discMorphCtrl.status != AnimationStatus.forward) {
        _discMorphCtrl.forward();
      }
    } else {
      if (_discMorphCtrl.status != AnimationStatus.dismissed &&
          _discMorphCtrl.status != AnimationStatus.reverse) {
        // Normalize angle to [-pi, pi] so the square poster straightens via shortest path
        final a = _discAngle.value;
        _discAngle.value = math.atan2(math.sin(a), math.cos(a));
        _discMorphCtrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    widget.telemetry.removeListener(_onTelemetryTick);
    _playPauseCtrl.dispose();
    _discMorphCtrl.dispose();
    _lyricsCtrl.dispose();
    _lyricsNavTimer?.cancel();
    _discAngle.dispose();
    _fsIdleTimer?.cancel();
    _artPageCtrl.dispose();
    super.dispose();
  }

  String _fmt(int ms) {
    final s = (ms ~/ 1000).clamp(0, 99999);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.currentTrack == null) return const SizedBox.shrink();

    final mq = MediaQuery.of(context);
    final size = mq.size;
    final topPad = mq.padding.top;
    final bottomPad = mq.padding.bottom;
    final cs = Theme.of(context).colorScheme;
    final p = widget.progress.clamp(0.0, 1.0);
    final easedP = Curves.easeInOutCubicEmphasized.transform(p);

    final miniOpacity = (1.0 - p * 3.8).clamp(0.0, 1.0);
    final fullOpacity = ((p - 0.40) / 0.60).clamp(0.0, 1.0);
    final chromeVisFactor = _fsChromeHidden ? 0.0 : 1.0;

    const miniHeight = 62.0;
    final origin = widget.morphOriginRect;
    final hasArtOrigin = origin != null;
    // Dual transition:
    // - Player sheet ALWAYS morphs between Miniplayer (bottom pill) and Full Player
    // - Album Art morphs between Playlist Tile (when hasArtOrigin) or Miniplayer art, and Full Player art
    final marginH = lerpDouble(10.0, 0.0, easedP)!;
    final sheetRadius = lerpDouble(22.0, 0.0, easedP)!;
    final sheetBottom = lerpDouble(widget.miniBottom + 6.0, 0.0, easedP)!;
    final sheetHeight = lerpDouble(miniHeight, size.height, easedP)!;
    final sheetWidth = size.width - marginH * 2;
    final sheetLeft = marginH;

    return AnimatedBuilder(
      animation: _discMorphCtrl,
      builder: (context, _) {
    final discT = Curves.easeInOutCubicEmphasized.transform(_discMorphCtrl.value);
    final isDiskMode = discT > 0.5;
    final fullArtSize = math.min(
      size.width - 48.0,
      size.height * lerpDouble(0.41, 0.37, discT)!,
    );
    final fullArtLeft = (sheetWidth - fullArtSize) / 2.0;
    final fullArtTop = topPad + lerpDouble(62.0, 82.0, discT)!;

    final miniArtSize = 44.0;
    final miniArtLeft = 10.0;
    final miniArtTop = (miniHeight - miniArtSize) / 2.0;

    final targetStartArtLeft = hasArtOrigin ? (origin.left + 8.0 - sheetLeft) : miniArtLeft;
    final targetStartArtTop = hasArtOrigin
        ? (origin.top + (origin.height - miniArtSize) / 2.0 - (size.height - sheetBottom - sheetHeight))
        : miniArtTop;

    final artLeft = lerpDouble(targetStartArtLeft, fullArtLeft, easedP)!;
    final artTop = lerpDouble(targetStartArtTop, fullArtTop, easedP)!;
    final artSize = lerpDouble(miniArtSize, fullArtSize, easedP)!;
    final squareRadius = switch (widget.albumArtStyle) {
      AlbumArtStyle.circle || AlbumArtStyle.vinyl => fullArtSize / 2,
      AlbumArtStyle.sharp => 8.0,
      AlbumArtStyle.animeFrame => 30.0,
      AlbumArtStyle.rounded => math.max(widget.albumCornerRadius, 32.0),
    };
    final targetRadius = lerpDouble(squareRadius, fullArtSize / 2, discT)!;
    final miniTargetRadius = lerpDouble(16.0, miniArtSize / 2, discT)!;
    final artRadius = lerpDouble(miniTargetRadius, targetRadius, easedP)!;

    final title = widget.currentTrack?['title'] as String? ?? '';
    final artist = widget.currentTrack?['artist'] as String? ?? '';
    final album = widget.currentTrack?['album'] as String? ?? '';

    const opaqueBase = Color(0xFF07070B);
    final showFullScreenVis = widget.visEnabled && widget.visMode == VisMode.fullScreen && _fsChromeHidden && p > 0.85;
    final lyricsActive = _stageMode == _CenterStageMode.lyrics && p > 0.85;

    return Positioned(
      left: sheetLeft,
      width: sheetWidth,
      bottom: sheetBottom,
      height: sheetHeight,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          if (showFullScreenVis) {
            _revealChromeFromFullScreen();
          } else if (_stageMode == _CenterStageMode.bento) {
            _setStage(_CenterStageMode.cover);
          } else if (_visMenuOpen) {
            setState(() => _visMenuOpen = false);
          }
        },
        onVerticalDragUpdate: (d) {
          _revealChromeFromFullScreen();
          widget.onDragUpdate(-(d.primaryDelta ?? 0) / (size.height - widget.miniBottom - miniHeight));
        },
        onVerticalDragEnd: (d) {
          widget.onDragEnd(-(d.primaryVelocity ?? 0));
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(sheetRadius),
          child: Container(
            decoration: BoxDecoration(
              color: Color.lerp(const Color(0xFF14141D), opaqueBase, p),
              gradient: p > 0.08
                  ? RadialGradient(
                      center: const Alignment(0, -0.35),
                      radius: 1.2,
                      colors: [
                        Color.alphaBlend(cs.primary.withValues(alpha: 0.24 * p), opaqueBase),
                        opaqueBase,
                      ],
                    )
                  : LinearGradient(
                      colors: [
                        Color.alphaBlend(cs.primary.withValues(alpha: 0.14), const Color(0xFF14141D)),
                        const Color(0xFF121219),
                      ],
                    ),
            ),
            child: Stack(
              children: [
                // Zoomed & Heavy Frosted Blurred Full-Screen Album Art Background ONLY mounted when Lyrics active (zero idle GPU lag!)
                if (lyricsActive && widget.albumArt != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 1.0, end: 1.35),
                        duration: const Duration(milliseconds: 380),
                        curve: Curves.easeOutCubic,
                        builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(widget.albumArt!, fit: BoxFit.cover, gaplessPlayback: true),
                              Container(color: Colors.black.withValues(alpha: 0.56)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // Mode 3 Full-Screen Visualizer (ONLY mounted when active -> zero idle lag!)
                if (showFullScreenVis)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ListenableBuilder(
                        listenable: widget.telemetry,
                        builder: (_, __) => MilkVisualizerView(
                          spectrum: widget.telemetry.spectrum,
                          phase: widget.telemetry.visPhase,
                          preset: widget.visPreset,
                          primary: cs.primary,
                          secondary: cs.secondary,
                          enabled: widget.telemetry.isPlaying,
                        ),
                      ),
                    ),
                  ),

                // Mini-Player Content (slides up & fades in from bottom nav like Poweramp)
                if (miniOpacity > 0.01)
                  Opacity(
                    opacity: miniOpacity,
                    child: Transform.translate(
                      offset: Offset(0, (1.0 - miniOpacity) * 18.0),
                      child: Stack(
                        children: [
                          // Clean Liquid-Wave Frosted Fill (no vertical bar, no border)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: ListenableBuilder(
                                listenable: widget.telemetry,
                                builder: (_, __) {
                                  final dur = widget.telemetry.durationMs;
                                  final ratio = dur > 0 ? (widget.telemetry.positionMs / dur).clamp(0.0, 1.0) : 0.0;
                                  return CustomPaint(
                                    painter: _LiquidMiniSeekPainter(
                                      progress: ratio,
                                      phase: widget.telemetry.visPhase,
                                      energy: (widget.telemetry.peakL + widget.telemetry.peakR) * 0.5,
                                      primary: widget.isLoading ? Colors.white.withValues(alpha: 0.45) : cs.primary,
                                      secondary: widget.isLoading ? Colors.white.withValues(alpha: 0.25) : cs.secondary,
                                      isPlaying: widget.telemetry.isPlaying && !widget.isLoading,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.onExpand,
                            onHorizontalDragEnd: (d) {
                              final vx = d.primaryVelocity ?? 0;
                              if (vx < -200) {
                                HapticFeedback.selectionClick();
                                widget.onNext();
                              } else if (vx > 200) {
                                HapticFeedback.selectionClick();
                                widget.onPrev();
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(left: 10, right: 4),
                              child: Row(
                                children: [
                                  Opacity(
                                    opacity: hasArtOrigin ? miniOpacity : 0.0,
                                    child: SizedBox(
                                      width: miniArtSize,
                                      height: miniArtSize,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(miniTargetRadius),
                                        child: widget.albumArt != null
                                            ? Image.memory(widget.albumArt!, fit: BoxFit.cover, gaplessPlayback: true)
                                            : AnimatedMelopiiPlaceholder(size: miniArtSize, color: cs.primary),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(title, textAlign: TextAlign.left, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                                          Text(artist, textAlign: TextAlign.left, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.2, color: SwTheme.textSecondary)),
                                        ],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.skip_previous_rounded, size: 22, color: SwTheme.textPrimary),
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      widget.onPrev();
                                    },
                                  ),
                                  ListenableBuilder(
                                    listenable: widget.telemetry,
                                    builder: (_, __) => IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(widget.telemetry.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 26, color: cs.primary),
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        widget.onPlayPause();
                                      },
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.skip_next_rounded, size: 22, color: SwTheme.textPrimary),
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      widget.onNext();
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Tap-and-hold top edge to scrub/seek directly on the mini-player pill
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: 20,
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onLongPressStart: (d) {
                                HapticFeedback.mediumImpact();
                                final dur = widget.telemetry.durationMs;
                                if (dur > 0 && sheetWidth > 0) {
                                  final frac = (d.localPosition.dx / sheetWidth).clamp(0.0, 1.0);
                                  widget.onSeek((frac * dur).round());
                                }
                              },
                              onLongPressMoveUpdate: (d) {
                                final dur = widget.telemetry.durationMs;
                                if (dur > 0 && sheetWidth > 0) {
                                  final frac = (d.localPosition.dx / sheetWidth).clamp(0.0, 1.0);
                                  widget.onSeek((frac * dur).round());
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Full Player Chrome
                if (fullOpacity > 0.01)
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeInOutCubic,
                    opacity: fullOpacity * chromeVisFactor,
                    child: IgnorePointer(
                      ignoring: _fsChromeHidden,
                      child: Transform.translate(
                        offset: Offset(0, (1.0 - fullOpacity) * 14),
                        child: Stack(
                          children: [
                            // Top Bar: Collapse left, blank center reserved for morphing Vis Pill, Sleep + 3-Star Vis right
                            Positioned(
                              top: topPad + 6,
                              left: 14,
                              right: 14,
                              height: 44,
                              child: Row(
                                children: [
                                  JellySpringTap(
                                    onTap: widget.onCollapse,
                                    child: const Padding(
                                      padding: EdgeInsets.all(8),
                                      child: Icon(Icons.keyboard_arrow_down_rounded, size: 28),
                                    ),
                                  ),
                                  AnimatedBuilder(
                                    animation: _lyricsCtrl,
                                    builder: (_, __) {
                                      final lt = Curves.easeOutQuart.transform(_lyricsCtrl.value);
                                      if (lt <= 0.01) return const SizedBox.shrink();
                                      return Opacity(
                                        opacity: lt,
                                        child: Transform.translate(
                                          offset: Offset(-8 * (1 - lt), 0),
                                          child: Text(
                                            'Lyrics',
                                            style: TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.3,
                                              color: cs.primary,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  const Expanded(child: SizedBox()),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      JellySpringTap(
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          widget.onOpenSleepTimer();
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Icon(
                                            Icons.bedtime_rounded,
                                            size: 20,
                                            color: widget.sleepMinutesRemaining != null ? cs.primary : SwTheme.textSecondary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      GestureDetector(
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          _revealChromeFromFullScreen();
                                          widget.onCycleVisMode();
                                        },
                                        onLongPress: () {
                                          HapticFeedback.mediumImpact();
                                          _revealChromeFromFullScreen();
                                          widget.onCycleVis();
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: _ThreeStarVisIcon(
                                            activeStars: !widget.visEnabled
                                                ? 0
                                                : switch (widget.visMode) {
                                                    VisMode.overshadow => 1,
                                                    VisMode.withAlbumArt => 2,
                                                    VisMode.fullScreen => 3,
                                                  },
                                            glowColor: cs.primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // Compact Balanced Lower Section
                            Positioned(
                              top: fullArtTop + fullArtSize + 20,
                              left: 22,
                              right: 22,
                              bottom: bottomPad + 18,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                            // Title + Artist (fades out when lyrics transition moves title to top-center)
                                  AnimatedBuilder(
                                    animation: _lyricsCtrl,
                                    builder: (_, child) => Opacity(
                                      opacity: (1.0 - _lyricsCtrl.value * 2.2).clamp(0.0, 1.0),
                                      child: IgnorePointer(ignoring: _lyricsCtrl.value > 0.2, child: child),
                                    ),
                                    child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 13.5, color: SwTheme.textSecondary),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isDiskMode)
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _artCircleBtn(
                                              widget.rating > 0 ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                              widget.rating > 0,
                                              cs,
                                              () {
                                                HapticFeedback.selectionClick();
                                                widget.onToggleRating();
                                              },
                                            ),
                                            const SizedBox(width: 6),
                                            _artCircleBtn(
                                              _stageMode == _CenterStageMode.bento ? Icons.close_rounded : Icons.more_vert_rounded,
                                              _stageMode == _CenterStageMode.bento,
                                              cs,
                                              () {
                                                HapticFeedback.selectionClick();
                                                _setStage(_stageMode == _CenterStageMode.bento
                                                    ? _CenterStageMode.cover
                                                    : _CenterStageMode.bento);
                                              },
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                  ),

                                  // Containerless bold fluffy controls above Seekbar + Expanding Lyrics Nav
                                  Column(
                                    children: [
                                      Row(
                                        children: [
                                          JellySpringTap(
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              widget.onToggleMono();
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                              child: Icon(
                                                widget.monoEnabled ? Icons.hearing_rounded : Icons.surround_sound_rounded,
                                                size: 25,
                                                color: widget.monoEnabled ? cs.primary : Colors.white.withValues(alpha: 0.78),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          JellySpringTap(
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              widget.onOpenEq();
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                              child: ListenableBuilder(
                                                listenable: widget.telemetry,
                                                builder: (_, __) => _AnimatedEqIcon(
                                                  active: widget.eqEnabled && widget.telemetry.isPlaying,
                                                  phase: widget.telemetry.visPhase,
                                                  color: widget.eqEnabled ? cs.primary : SwTheme.textMuted,
                                                ),
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: AnimatedBuilder(
                                              animation: _lyricsCtrl,
                                              builder: (_, __) {
                                                final lt = Curves.easeOutQuart.transform(_lyricsCtrl.value);
                                                if (lt <= 0.02) return const SizedBox.shrink();
                                                return AnimatedOpacity(
                                                  duration: const Duration(milliseconds: 240),
                                                  opacity: _lyricsNavVisible ? lt : 0.0,
                                                  child: IgnorePointer(
                                                    ignoring: !_lyricsNavVisible || lt < 0.5,
                                                    child: Row(
                                                      mainAxisAlignment: MainAxisAlignment.center,
                                                      children: [
                                                        JellySpringTap(
                                                          onTap: () {
                                                            _showLyricsNavTemporarily();
                                                            _lyricsKey.currentState?.fetchOnline();
                                                          },
                                                          child: Padding(
                                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                            child: Icon(Icons.cloud_download_rounded, size: 23, color: cs.primary),
                                                          ),
                                                        ),
                                                        JellySpringTap(
                                                          onTap: () {
                                                            _showLyricsNavTemporarily();
                                                            _lyricsKey.currentState?.pickFileLyrics();
                                                          },
                                                          child: Padding(
                                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                            child: Icon(Icons.folder_open_rounded, size: 23, color: Colors.white.withValues(alpha: 0.85)),
                                                          ),
                                                        ),
                                                        JellySpringTap(
                                                          onTap: () {
                                                            _showLyricsNavTemporarily();
                                                            _lyricsKey.currentState?.openEditDialog();
                                                          },
                                                          child: Padding(
                                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                            child: Icon(Icons.edit_note_rounded, size: 25, color: Colors.white.withValues(alpha: 0.85)),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                          JellySpringTap(
                                            onTap: () => _setStage(
                                              _stageMode == _CenterStageMode.lyrics ? _CenterStageMode.cover : _CenterStageMode.lyrics,
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                              child: Icon(
                                                lyricsActive ? Icons.lyrics_rounded : Icons.lyrics_outlined,
                                                size: 25,
                                                color: lyricsActive ? cs.primary : SwTheme.textMuted,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          JellySpringTap(
                                            onTap: widget.onOpenTempo,
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                              child: Text(
                                                '${widget.tempo.toStringAsFixed(2)}x',
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: (widget.tempo - 1.0).abs() > 0.02 ? cs.primary : SwTheme.textMuted,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      ListenableBuilder(
                                        listenable: widget.telemetry,
                                        builder: (_, __) => Column(
                                          children: [
                                            WaveSeekbar(
                                              bars: widget.waveformBars,
                                              spectrum: widget.telemetry.spectrum,
                                              positionMs: widget.telemetry.positionMs,
                                              durationMs: widget.telemetry.durationMs,
                                              animPhase: widget.telemetry.visPhase,
                                              isPlaying: widget.telemetry.isPlaying,
                                              isLoading: widget.isLoading,
                                              style: widget.seekbarStyle,
                                              onSeek: (ms) {
                                                _revealChromeFromFullScreen();
                                                widget.onSeek(ms);
                                              },
                                            ),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text(
                                                  widget.isLoading ? 'Loading...' : _fmt(widget.telemetry.positionMs),
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w500,
                                                    color: widget.isLoading ? SwTheme.textMuted : SwTheme.textSecondary,
                                                  ),
                                                ),
                                                Text(_fmt(widget.telemetry.durationMs), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: SwTheme.textSecondary)),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),

                                  // Cute Bold Rounded Fluffy Literal Icons (customizable layout + optional -10s/+10s seek)
                                  Row(
                                    mainAxisAlignment: widget.playerControlStyle == 'minimal'
                                        ? MainAxisAlignment.spaceEvenly
                                        : MainAxisAlignment.spaceBetween,
                                    children: [
                                      if (widget.playerControlStyle != 'minimal')
                                        JellySpringTap(
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            widget.onToggleShuffle();
                                          },
                                          child: AnimatedScale(
                                            scale: widget.shuffle ? 1.12 : 1.0,
                                            duration: const Duration(milliseconds: 240),
                                            curve: Curves.easeOutBack,
                                            child: Padding(
                                              padding: const EdgeInsets.all(10),
                                              child: CustomPaint(
                                                size: const Size(27, 27),
                                                painter: _FluffyShufflePainter(
                                                  color: widget.shuffle ? cs.primary : SwTheme.textMuted,
                                                  active: widget.shuffle,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (widget.showSeekButtons || widget.playerControlStyle == 'studio')
                                        JellySpringTap(
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            widget.onSeekRelative?.call(-10000);
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Icon(
                                              Icons.replay_10_rounded,
                                              size: 28,
                                              color: Colors.white.withValues(alpha: 0.88),
                                            ),
                                          ),
                                        ),
                                      JellySpringTap(
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          setState(() => _prevNudge = -10.0);
                                          Future.delayed(const Duration(milliseconds: 120), () {
                                            if (mounted) setState(() => _prevNudge = 0.0);
                                          });
                                          widget.onPrev();
                                        },
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 260),
                                          curve: Curves.easeOutBack,
                                          transform: Matrix4.translationValues(_prevNudge, 0, 0),
                                          padding: const EdgeInsets.all(10),
                                          child: const CustomPaint(
                                            size: Size(38, 38),
                                            painter: _FluffySkipPainter(forward: false, color: Colors.white),
                                          ),
                                        ),
                                      ),
                                      JellySpringTap(
                                        onTap: () {
                                          HapticFeedback.lightImpact();
                                          _revealChromeFromFullScreen();
                                          widget.onPlayPause();
                                        },
                                        child: AnimatedScale(
                                          scale: widget.telemetry.isPlaying ? 1.06 : 1.0,
                                          duration: const Duration(milliseconds: 260),
                                          curve: Curves.easeOutBack,
                                          child: AnimatedBuilder(
                                            animation: _playPauseCtrl,
                                            builder: (_, __) => CustomPaint(
                                              size: const Size(60, 60),
                                              painter: _FluffyPlayPausePainter(
                                                t: _playPauseCtrl.value,
                                                color: widget.telemetry.isPlaying ? cs.primary : Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      JellySpringTap(
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          setState(() => _nextNudge = 10.0);
                                          Future.delayed(const Duration(milliseconds: 120), () {
                                            if (mounted) setState(() => _nextNudge = 0.0);
                                          });
                                          widget.onNext();
                                        },
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 260),
                                          curve: Curves.easeOutBack,
                                          transform: Matrix4.translationValues(_nextNudge, 0, 0),
                                          padding: const EdgeInsets.all(10),
                                          child: const CustomPaint(
                                            size: Size(38, 38),
                                            painter: _FluffySkipPainter(forward: true, color: Colors.white),
                                          ),
                                        ),
                                      ),
                                      if (widget.showSeekButtons || widget.playerControlStyle == 'studio')
                                        JellySpringTap(
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            widget.onSeekRelative?.call(10000);
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Icon(
                                              Icons.forward_10_rounded,
                                              size: 28,
                                              color: Colors.white.withValues(alpha: 0.88),
                                            ),
                                          ),
                                        ),
                                      if (widget.playerControlStyle != 'minimal')
                                        JellySpringTap(
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            widget.onToggleRepeat();
                                          },
                                          child: AnimatedScale(
                                            scale: widget.repeatMode > 0 ? 1.12 : 1.0,
                                            duration: const Duration(milliseconds: 240),
                                            curve: Curves.easeOutBack,
                                            child: Padding(
                                              padding: const EdgeInsets.all(10),
                                              child: CustomPaint(
                                                size: const Size(27, 27),
                                                painter: _FluffyRepeatPainter(
                                                  mode: widget.repeatMode,
                                                  color: widget.repeatMode > 0 ? cs.primary : SwTheme.textMuted,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Outer Disc-Mode Circular Visualizer wrapping the disc (Mode 2: withAlbumArt)
                if (isDiskMode && p > 0.75 && !_fsChromeHidden && _stageMode == _CenterStageMode.cover && !lyricsActive)
                  Positioned(
                    left: artLeft - 28,
                    top: artTop - 28,
                    width: artSize + 56,
                    height: artSize + 56,
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 260),
                        opacity: _visMenuOpen ? 0.25 : 0.95,
                        child: ListenableBuilder(
                          listenable: widget.telemetry,
                          builder: (_, __) => MilkVisualizerView(
                            spectrum: widget.telemetry.spectrum,
                            phase: widget.telemetry.visPhase,
                            preset: widget.visPreset,
                            primary: cs.primary,
                            secondary: cs.secondary,
                            enabled: widget.telemetry.isPlaying,
                            outerRingMode: true,
                          ),
                        ),
                      ),
                    ),
                  ),

                // 4. Shared Hero Stage:
                // - Cover underneath (blurs & fades when Bento Menu is open via overlay so Cover NEVER unmounts!)
                // - Upward morphed Lyrics (swipe down on header or overscroll top to close!)
                Positioned(
                  left: artLeft,
                  top: artTop,
                  width: artSize,
                  height: artSize,
                  child: Opacity(
                    opacity: 1.0,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 340),
                      opacity: _fsChromeHidden ? 0.0 : 1.0,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Base Cover Art (always stays in same tree slot so PageView/TrackArt never unmounts!)
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 260),
                          opacity: lyricsActive ? 0.0 : (_stageMode == _CenterStageMode.bento ? 0.25 : 1.0),
                          child: IgnorePointer(
                            ignoring: _stageMode != _CenterStageMode.cover,
                            child: _buildCoverStage(
                              p: p,
                              artRadius: artRadius,
                              fullArtSize: fullArtSize,
                              album: album,
                              isDiskMode: isDiskMode,
                              discT: discT,
                              cs: cs,
                            ),
                          ),
                        ),

                        // Non-destructive Animated Blur Overlay when Bento Menu is open
                        Positioned.fill(
                          child: IgnorePointer(
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              opacity: (_stageMode == _CenterStageMode.bento && p > 0.85) ? 1.0 : 0.0,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(artRadius),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                                  child: Container(color: Colors.black.withValues(alpha: 0.24)),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Bento Menu (pure smooth fade-in / fade-out, no zoom)
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          reverseDuration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: child,
                          ),
                          child: _stageMode == _CenterStageMode.bento && p > 0.85
                              ? _buildBentoMenu(cs, isDiskMode: isDiskMode, key: const ValueKey('stage_bento'))
                              : const SizedBox.shrink(),
                        ),

                        // Placeholder kept empty; Vis Pill itself moves down & expands from top nav
                        const SizedBox.shrink(),
                      ],
                    ),
                  ),
                  ),
                ),

                // Wide Fluid Lyrics Stage + Top-Center Transitioned Title (full width above seekbar)
                if (p > 0.8)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: fullArtTop + fullArtSize + 64,
                    child: AnimatedBuilder(
                      animation: _lyricsCtrl,
                      builder: (_, __) {
                        final lt = Curves.easeOutQuart.transform(_lyricsCtrl.value);
                        if (lt <= 0.01 || widget.currentTrack == null) return const SizedBox.shrink();
                        return Opacity(
                          opacity: lt,
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: _showLyricsNavTemporarily,
                            child: Stack(
                              children: [
                                // Top-Center Song Title & Artist with safety gap under Top Nav (tap+hold or swipe down to close)
                                Positioned(
                                  top: lerpDouble(fullArtTop + fullArtSize + 10, topPad + 54, lt)!,
                                  left: 20,
                                  right: 20,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onLongPressStart: (_) => HapticFeedback.selectionClick(),
                                    onVerticalDragEnd: (d) {
                                      if ((d.primaryVelocity ?? 0) > 120) {
                                        HapticFeedback.selectionClick();
                                        _setStage(_CenterStageMode.cover);
                                      }
                                    },
                                    child: Column(
                                      children: [
                                        Text(
                                          title,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          artist,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Wide, clean Lyrics body underneath title
                                Positioned(
                                  top: topPad + 114,
                                  left: 10,
                                  right: 10,
                                  bottom: 6,
                                  child: Transform.translate(
                                    offset: Offset(0, 22 * (1 - lt)),
                                    child: NotificationListener<ScrollNotification>(
                                      onNotification: (n) {
                                        if (n is OverscrollNotification && n.overscroll < -18) {
                                          HapticFeedback.selectionClick();
                                          _setStage(_CenterStageMode.cover);
                                        }
                                        return false;
                                      },
                                      child: LyricsSheet(
                                        key: _lyricsKey,
                                        track: widget.currentTrack!,
                                        telemetry: widget.telemetry,
                                        onSeek: widget.onSeek,
                                        inline: true,
                                        hideHeader: true,
                                        onCloseInline: () => _setStage(_CenterStageMode.cover),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                // Seamless Morphing Visualizer Pill (shrinks width when Lyrics text appears on top-left)
                if (widget.visEnabled && p > 0.82 && !_fsChromeHidden && _stageMode != _CenterStageMode.bento)
                  AnimatedPositioned(
                    duration: Duration(milliseconds: _visMenuOpen ? 360 : 280),
                    curve: _visMenuOpen ? Curves.easeOutQuart : Curves.easeInOutCubic,
                    top: _visMenuOpen ? topPad + 52 : topPad + 13,
                    left: _visMenuOpen ? fullArtLeft + fullArtSize * 0.04 : (lyricsActive ? 116 : 62),
                    right: _visMenuOpen ? (sheetWidth - (fullArtLeft + fullArtSize * 0.96)) : 98,
                    height: _visMenuOpen ? fullArtSize * 0.72 : 30,
                    child: _buildMorphingVisPill(cs),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
      },
    );
  }

  Widget _buildCoverStage({
    required double p,
    required double artRadius,
    required double fullArtSize,
    required String album,
    required bool isDiskMode,
    required double discT,
    required ColorScheme cs,
  }) {
    double angleFromCenter(Offset localPos) {
      final c = fullArtSize * 0.5;
      return math.atan2(localPos.dy - c, localPos.dx - c);
    }

    void endDjScratch() {
      if (_djEngaged) {
        SoundWebsEngine.instance.setTempo(widget.tempo);
      }
      _djTracking = false;
      _djEngaged = false;
      _djLastAngle = null;
      _djAccumAngle = 0.0;
      _djStartPos = null;
    }

    return Listener(
      onPointerDown: (e) {
        _coverPointers[e.pointer] = e.position;
        if (_coverPointers.length == 2) {
          endDjScratch();
          final pts = _coverPointers.values.toList();
          _initialPinchDist = (pts[0] - pts[1]).distance;
        } else if (isDiskMode && p > 0.85 && _coverPointers.length == 1) {
          final c = Offset(fullArtSize * 0.5, fullArtSize * 0.5);
          final distFromCenter = (e.localPosition - c).distance;
          // Mistouch guard: only track vinyl ring (avoid center spindle & outer edges)
          if (distFromCenter >= fullArtSize * 0.14 && distFromCenter <= fullArtSize * 0.49) {
            _djTracking = true;
            _djEngaged = false;
            _djAccumAngle = 0.0;
            _djStartPos = e.localPosition;
            _djLastAngle = angleFromCenter(e.localPosition);
            _djLastAudioMs = DateTime.now().millisecondsSinceEpoch;
          }
        }
      },
      onPointerMove: (e) {
        _coverPointers[e.pointer] = e.position;
        if (_coverPointers.length == 2 && _initialPinchDist != null && _initialPinchDist! > 20) {
          final pts = _coverPointers.values.toList();
          final dist = (pts[0] - pts[1]).distance;
          setState(() => _coverPinchScale = (dist / _initialPinchDist!).clamp(0.65, 1.15));
        } else if (_djTracking && isDiskMode && _coverPointers.length == 1 && _djLastAngle != null) {
          final cur = angleFromCenter(e.localPosition);
          final dAngle = math.atan2(math.sin(cur - _djLastAngle!), math.cos(cur - _djLastAngle!));
          _djLastAngle = cur;
          if (!_djEngaged) {
            _djAccumAngle += dAngle;
            final moved = _djStartPos != null ? (e.localPosition - _djStartPos!).distance : 0.0;
            // Require clear tangential rotation (> 0.10 rad and > 12px) before engaging DJ scratch
            if (_djAccumAngle.abs() > 0.10 && moved > 12.0) {
              _djEngaged = true;
              HapticFeedback.selectionClick();
            } else {
              return;
            }
          }
          if (dAngle.abs() > 0.002) {
            _discAngle.value += dAngle;
            final now = DateTime.now().millisecondsSinceEpoch;
            if (now - _djLastAudioMs >= 42) {
              _djLastAudioMs = now;
              if (dAngle > 0) {
                final boost = (1.0 + dAngle * 10.0).clamp(1.0, 2.0);
                SoundWebsEngine.instance.setTempo(boost);
                if (dAngle > 0.06 && widget.telemetry.durationMs > 0) {
                  final nextMs = (widget.telemetry.positionMs + (dAngle * 1400).round())
                      .clamp(0, widget.telemetry.durationMs);
                  SoundWebsEngine.instance.seekMs(nextMs);
                }
              } else {
                SoundWebsEngine.instance.setTempo(0.55);
                if (widget.telemetry.durationMs > 0) {
                  final backMs = (widget.telemetry.positionMs + (dAngle * 1900).round())
                      .clamp(0, widget.telemetry.durationMs);
                  SoundWebsEngine.instance.seekMs(backMs);
                }
              }
            }
          }
        }
      },
      onPointerUp: (e) {
        _coverPointers.remove(e.pointer);
        endDjScratch();
        if (_coverPointers.length < 2) {
          if (_coverPinchScale < 0.78 && p > 0.85) {
            HapticFeedback.selectionClick();
            widget.onZoomOutToFolder();
          }
          _initialPinchDist = null;
          if (_coverPinchScale != 1.0) setState(() => _coverPinchScale = 1.0);
        }
      },
      onPointerCancel: (e) {
        _coverPointers.remove(e.pointer);
        endDjScratch();
        _initialPinchDist = null;
        if (_coverPinchScale != 1.0) setState(() => _coverPinchScale = 1.0);
      },
      child: GestureDetector(
      onTap: () {
        if (p < 0.5) {
          widget.onExpand();
        } else if (_visMenuOpen) {
          setState(() => _visMenuOpen = false);
        }
      },
      onLongPress: p > 0.85
          ? () {
              HapticFeedback.mediumImpact();
              _setStage(_CenterStageMode.bento);
            }
          : null,
      onVerticalDragEnd: p > 0.85
          ? (d) {
              final vy = d.primaryVelocity ?? 0;
              if (vy < -180) {
                HapticFeedback.selectionClick();
                _setStage(_CenterStageMode.lyrics);
              } else if (vy > 140) {
                widget.onDragEnd(-vy);
              }
            }
          : null,
      child: AnimatedScale(
        scale: _coverPinchScale,
        duration: const Duration(milliseconds: 90),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(artRadius),
                color: Colors.transparent,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ValueListenableBuilder<double>(
                    valueListenable: _discAngle,
                    builder: (_, discAngleVal, child) {
                      final angle = lerpDouble(0.0, discAngleVal, discT)!;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Transform.rotate(angle: angle, child: child),
                          if (discT > 0.05 && album.isNotEmpty)
                            Transform.rotate(
                              angle: -angle,
                              child: Opacity(
                                opacity: discT,
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    painter: _CurvedDiscTextPainter(
                                      text: album.toUpperCase(),
                                      color: Colors.white.withValues(alpha: 0.84),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                    child: (p > 0.75 && widget.queue.isNotEmpty)
                        ? NotificationListener<UserScrollNotification>(
                            onNotification: (n) {
                              if (n.direction != ScrollDirection.idle) {
                                _isUserScrollingPage = true;
                              }
                              return false;
                            },
                            child: PageView.builder(
                              key: ValueKey('pv_${widget.queue.length}_${widget.queue.first['path']}'),
                              controller: _artPageCtrl,
                              physics: (p >= 0.98 && !isDiskMode)
                                  ? const BouncingScrollPhysics()
                                  : const NeverScrollableScrollPhysics(),
                              itemCount: widget.queue.length,
                              onPageChanged: (idx) {
                                if (_programmaticPageTarget != null) {
                                  if (idx == _programmaticPageTarget) {
                                    _programmaticPageTarget = null;
                                  }
                                  return;
                                }
                                if (!_isUserScrollingPage) return;
                                _isUserScrollingPage = false;
                                if (idx != widget.queueIndex && idx >= 0 && idx < widget.queue.length) {
                                  HapticFeedback.selectionClick();
                                  widget.onSelectQueueIndex(idx);
                                }
                              },
                              itemBuilder: (_, idx) {
                                final tItem = widget.queue[idx];
                                final pItem = tItem['path'] as String?;
                                final artKey = (tItem['artUrl'] as String?)?.isNotEmpty == true ? (tItem['artUrl'] as String) : pItem;
                                return AnimatedBuilder(
                                  animation: _artPageCtrl,
                                  builder: (_, child) {
                                    double page = widget.queueIndex.toDouble();
                                    if (_artPageCtrl.positions.length == 1 && _artPageCtrl.position.haveDimensions) {
                                      page = _artPageCtrl.page ?? page;
                                    }
                                    final diff = (page - idx).clamp(-1.0, 1.0);
                                    final dist = diff.abs();
                                    if (isDiskMode) {
                                      final m = Matrix4.identity()
                                        ..setEntry(3, 2, 0.0014)
                                        ..rotateY(diff * 0.65)
                                        ..translate(diff * 16.0, 0.0, -dist * 32.0);
                                      return Transform(
                                        alignment: Alignment.center,
                                        transform: m,
                                        child: Transform.scale(
                                          scale: lerpDouble(1.0, 0.84, dist)!,
                                          child: Opacity(opacity: lerpDouble(1.0, 0.45, dist)!, child: child),
                                        ),
                                      );
                                    }
                                    return Transform.scale(
                                      scale: lerpDouble(1.0, 0.90, dist)!,
                                      child: Opacity(opacity: lerpDouble(1.0, 0.65, dist)!, child: child),
                                    );
                                  },
                                  child: TrackArtThumbnail(
                                    key: ValueKey(artKey),
                                    path: artKey,
                                    size: fullArtSize,
                                    radius: 0,
                                    fallbackIcon: Icons.music_note_rounded,
                                  ),
                                );
                              },
                            ),
                          )
                        : TrackArtThumbnail(
                            key: ValueKey((widget.currentTrack?['artUrl'] as String?)?.isNotEmpty == true ? widget.currentTrack!['artUrl'] : widget.currentTrack?['path']),
                            path: (widget.currentTrack?['artUrl'] as String?)?.isNotEmpty == true
                                ? widget.currentTrack!['artUrl'] as String?
                                : widget.currentTrack?['path'] as String?,
                            size: fullArtSize,
                            radius: 0,
                            fallbackIcon: Icons.music_note_rounded,
                          ),
                  ),

                  if (discT > 0.02)
                    Positioned.fill(
                      child: Opacity(
                        opacity: discT,
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _DiskGroovePainter(accent: cs.primary),
                          ),
                        ),
                      ),
                    ),

                  if (p > 0.75 && widget.visEnabled && widget.visMode == VisMode.overshadow && !_fsChromeHidden)
                    IgnorePointer(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.34),
                        child: Opacity(
                          opacity: 0.75,
                          child: ListenableBuilder(
                            listenable: widget.telemetry,
                            builder: (_, __) => MilkVisualizerView(
                              spectrum: widget.telemetry.spectrum,
                              phase: widget.telemetry.visPhase,
                              preset: widget.visPreset,
                              primary: cs.primary,
                              secondary: cs.secondary,
                              enabled: widget.telemetry.isPlaying,
                            ),
                          ),
                        ),
                      ),
                    ),

                  if (widget.albumArtStyle == AlbumArtStyle.vinyl || discT > 0.02)
                    Center(
                      child: Opacity(
                        opacity: widget.albumArtStyle == AlbumArtStyle.vinyl ? 1.0 : discT,
                        child: Builder(builder: (_) {
                          final sp = lerpDouble(9.0, 46.0, Curves.easeInOutCubicEmphasized.transform(p))!;
                          return Container(
                            width: sp,
                            height: sp,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const RadialGradient(
                                center: Alignment(-0.25, -0.25),
                                colors: [Color(0xFF1A1A26), Color(0xFF06060A)],
                              ),
                              border: Border.all(
                                color: Color.lerp(Colors.white, cs.primary, 0.35)!.withValues(alpha: 0.40),
                                width: lerpDouble(1.0, 2.6, p)!,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  blurRadius: lerpDouble(3.0, 12.0, p)!,
                                ),
                              ],
                            ),
                            child: Center(
                              child: Container(
                                width: sp * 0.28,
                                height: sp * 0.28,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.16),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                ],
              ),
            ),

            if (p > 0.75 && _stageMode != _CenterStageMode.bento)
              AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: isDiskMode ? 0.0 : ((p - 0.75) / 0.25).clamp(0.0, 1.0),
                child: IgnorePointer(
                  ignoring: isDiskMode,
                  child: Stack(
                    children: [
                      if (album.isNotEmpty)
                        Positioned(
                          left: 12,
                          bottom: 12,
                          right: 108,
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.44),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                album,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _artCircleBtn(
                              widget.rating > 0 ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              widget.rating > 0,
                              cs,
                              () {
                                HapticFeedback.selectionClick();
                                widget.onToggleRating();
                              },
                            ),
                            const SizedBox(width: 8),
                            AnimatedRotation(
                              turns: _stageMode == _CenterStageMode.bento ? 0.25 : 0.0,
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              child: _artCircleBtn(
                                _stageMode == _CenterStageMode.bento ? Icons.close_rounded : Icons.more_vert_rounded,
                                _stageMode == _CenterStageMode.bento,
                                cs,
                                () {
                                  HapticFeedback.selectionClick();
                                  _setStage(_stageMode == _CenterStageMode.bento
                                      ? _CenterStageMode.cover
                                      : _CenterStageMode.bento);
                                },
                              ),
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
      ),
    );
  }

  Widget _buildBentoMenu(ColorScheme cs, {required bool isDiskMode, required Key key}) {
    final track = widget.currentTrack!;
    return GestureDetector(
      key: key,
      onTap: () => _setStage(_CenterStageMode.cover),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.all(14),
            color: const Color(0x9E141422),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _bentoTile(
                            icon: Icons.playlist_play_rounded,
                            label: 'Play Next',
                            sub: 'Cue right after current',
                            accent: cs.primary,
                            highlight: true,
                            onTap: () {
                              _setStage(_CenterStageMode.cover);
                              widget.onTrackAction(track, 'play_next');
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: _bentoTile(
                            icon: Icons.queue_music_rounded,
                            label: 'Add Queue',
                            accent: cs.secondary,
                            onTap: () {
                              _setStage(_CenterStageMode.cover);
                              widget.onTrackAction(track, 'add_queue');
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: _bentoTile(
                            icon: Icons.playlist_add_rounded,
                            label: '+ Playlist',
                            accent: const Color(0xFF8BE9FD),
                            onTap: () {
                              _setStage(_CenterStageMode.cover);
                              widget.onTrackAction(track, 'add_playlist');
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: _bentoTile(
                            icon: Icons.album_rounded,
                            label: 'Go to Album',
                            sub: track['album'] as String? ?? '',
                            accent: const Color(0xFFFFB86C),
                            onTap: () {
                              _setStage(_CenterStageMode.cover);
                              widget.onTrackAction(track, 'goto_album');
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _bentoTile(
                            icon: Icons.person_rounded,
                            label: 'Go to Artist',
                            sub: track['artist'] as String? ?? '',
                            accent: const Color(0xFF50FA7B),
                            onTap: () {
                              _setStage(_CenterStageMode.cover);
                              widget.onTrackAction(track, 'goto_artist');
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: _bentoTile(
                            icon: Icons.info_outline_rounded,
                            label: 'Track Info',
                            accent: const Color(0xFF8BE9FD),
                            onTap: () {
                              _setStage(_CenterStageMode.cover);
                              widget.onOpenAudioInfo();
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: _bentoTile(
                            icon: Icons.refresh_rounded,
                            label: 'Reload Art',
                            accent: const Color(0xFFFF79C6),
                            onTap: () {
                              _setStage(_CenterStageMode.cover);
                              widget.onTrackAction(track, 'reload_art');
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
                SizedBox(
                  height: 38,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Align(
                        alignment: isDiskMode ? Alignment.center : Alignment.centerLeft,
                        child: const Text(
                          'Track Actions',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                        ),
                      ),
                      if (!isDiskMode)
                        Align(
                          alignment: Alignment.centerRight,
                          child: AnimatedRotation(
                            turns: 0.25,
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOutCubic,
                            child: _artCircleBtn(
                              Icons.close_rounded,
                              true,
                              cs,
                              () => _setStage(_CenterStageMode.cover),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
        ],
      ),
    ),
  ),
  ),
  );
  }

  Widget _bentoTile({
    required IconData icon,
    required String label,
    String? sub,
    required Color accent,
    bool highlight = false,
    required VoidCallback onTap,
  }) {
    return JellySpringTap(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: highlight ? accent.withValues(alpha: 0.26) : Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, size: 27, color: accent, shadows: [Shadow(color: accent.withValues(alpha: 0.45), blurRadius: 10)]),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                if (sub != null && sub.isNotEmpty)
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: SwTheme.textSecondary)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMorphingVisPill(ColorScheme cs) {
    final autoActive = widget.visAutoMode != VisAutoMode.off;
    final pillBody = AnimatedContainer(
      duration: Duration(milliseconds: _visMenuOpen ? 340 : 250),
      curve: _visMenuOpen ? Curves.easeOutQuart : Curves.easeInOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_visMenuOpen ? 24 : 18),
        color: _visMenuOpen ? const Color(0xEA12121C) : Colors.white.withValues(alpha: 0.11),
        boxShadow: _visMenuOpen
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.48),
                  blurRadius: 26,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: Column(
            children: [
              // Pinned Pill Header (tap to open list, swipe left/right to switch visualizers!)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _visMenuOpen = !_visMenuOpen);
                },
                onHorizontalDragEnd: (d) {
                  if (widget.visPresets.isEmpty) return;
                  final vx = d.primaryVelocity ?? 0.0;
                  if (vx.abs() < 120) return;
                  HapticFeedback.selectionClick();
                  final len = widget.visPresets.length;
                  final nextIdx = vx < 0
                      ? (widget.visIndex + 1) % len
                      : (widget.visIndex - 1 + len) % len;
                  widget.onSelectVisPreset(nextIdx);
                },
                child: SizedBox(
                  height: _visMenuOpen ? 44 : 34,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: _visMenuOpen ? 16 : 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            switchInCurve: Curves.easeOutCubic,
                            child: Text(
                              widget.visPreset.name,
                              key: ValueKey(widget.visPreset.name),
                              textAlign: _visMenuOpen ? TextAlign.left : TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: _visMenuOpen ? 13.5 : 12.5,
                                fontWeight: FontWeight.w700,
                                color: _visMenuOpen ? cs.primary : Colors.white.withValues(alpha: 0.94),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Tooltip(
                          message: 'Auto-switch: ${widget.visAutoMode.label}',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onCycleVisAutoMode();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: autoActive ? cs.primary.withValues(alpha: 0.22) : Colors.transparent,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                widget.visAutoMode.icon,
                                size: 14,
                                color: autoActive ? cs.primary : SwTheme.textMuted,
                              ),
                            ),
                          ),
                        ),
                        if (_visMenuOpen) ...[
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: () => setState(() => _visMenuOpen = false),
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(Icons.close_rounded, size: 17, color: SwTheme.textSecondary),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (_visMenuOpen) ...[
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                    itemCount: widget.visPresets.length,
                    itemBuilder: (_, i) {
                      final item = widget.visPresets[i];
                      final selected = i == widget.visIndex;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onSelectVisPreset(i);
                          setState(() => _visMenuOpen = false);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: selected ? cs.primary.withValues(alpha: 0.18) : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item['name'] as String? ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                                        color: selected ? cs.primary : SwTheme.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      item['packName'] as String? ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 10.5, color: SwTheme.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              if (selected) Icon(Icons.check_rounded, size: 16, color: cs.primary),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(_visMenuOpen ? 24 : 18),
      child: _visMenuOpen
          ? BackdropFilter(filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20), child: pillBody)
          : pillBody,
    );
  }

  Widget _artCircleBtn(IconData icon, bool active, ColorScheme cs, VoidCallback onTap) {
    return JellySpringTap(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active ? cs.primary.withValues(alpha: 0.30) : Colors.black.withValues(alpha: 0.42),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 18, color: active ? cs.primary : Colors.white),
      ),
    );
  }
}

/// 3 Crisp Single Stars that animate/transform smoothly based on Visualizer Mode:
/// 0 = all gray, 1 = 1 star glowing, 2 = 2 stars glowing, 3 = all 3 stars glowing
class _ThreeStarVisIcon extends StatelessWidget {
  final int activeStars;
  final Color glowColor;
  const _ThreeStarVisIcon({required this.activeStars, required this.glowColor});

  @override
  Widget build(BuildContext context) {
    Widget star(int idx, double baseSize, Offset off) {
      final lit = idx < activeStars;
      return AnimatedPositioned(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        left: 14 + off.dx - baseSize / 2,
        top: 12 + off.dy - baseSize / 2,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutBack,
          scale: lit ? 1.18 : 0.85,
          child: Icon(
            Icons.star_rounded,
            size: baseSize,
            color: lit ? glowColor : Colors.white.withValues(alpha: 0.28),
          ),
        ),
      );
    }

    return SizedBox(
      width: 28,
      height: 24,
      child: Stack(
        children: [
          star(0, 11, const Offset(-7, 3)),
          star(1, 14, const Offset(0, -4)),
          star(2, 11, const Offset(7, 3)),
        ],
      ),
    );
  }
}

class _AnimatedEqIcon extends StatelessWidget {
  final bool active;
  final double phase;
  final Color color;
  const _AnimatedEqIcon({required this.active, required this.phase, required this.color});

  @override
  Widget build(BuildContext context) {
    double h(int idx) {
      if (!active) return idx == 1 ? 12.0 : 8.0;
      return 5.0 + ((math.sin(phase * 4.5 + idx * 1.9) + 1.0) * 0.5) * 9.0;
    }

    return SizedBox(
      width: 16,
      height: 15,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(3, (i) {
          return Container(
            width: 3.2,
            height: h(i),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          );
        }),
      ),
    );
  }
}

class _DiskGroovePainter extends CustomPainter {
  final Color accent;
  const _DiskGroovePainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) / 2;

    // Realistic diagonal vinyl light sheen
    final sheenPaint = Paint()
      ..shader = SweepGradient(
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.10),
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.08),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.18, 0.42, 0.68, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: maxR));
    canvas.drawCircle(center, maxR, sheenPaint);

    // Fine concentric vinyl micro-grooves
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..color = Colors.white.withValues(alpha: 0.075);
    for (final factor in [0.36, 0.44, 0.52, 0.60, 0.68, 0.76, 0.84, 0.91]) {
      canvas.drawCircle(center, maxR * factor, groovePaint);
    }

    // Inner center-label border ring
    canvas.drawCircle(
      center,
      maxR * 0.30,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = accent.withValues(alpha: 0.30),
    );

    // Outer beveled accent rim
    canvas.drawCircle(
      center,
      maxR - 1.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = accent.withValues(alpha: 0.50),
    );
  }

  @override
  bool shouldRepaint(covariant _DiskGroovePainter old) => old.accent != accent;
}

class _CurvedDiscTextPainter extends CustomPainter {
  final String text;
  final Color color;
  const _CurvedDiscTextPainter({required this.text, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final trimmed = text.length > 34 ? '${text.substring(0, 32)}..' : text;
    if (trimmed.isEmpty) return;

    final center = Offset(size.width * 0.5, size.height * 0.5);
    final minDim = math.min(size.width, size.height);
    final radius = minDim * 0.26;
    final isMini = minDim < 100.0;
    final style = TextStyle(
      fontSize: (minDim * 0.029).clamp(2.2, 9.2),
      fontWeight: FontWeight.w700,
      letterSpacing: isMini ? 0.35 : 1.4,
      color: color,
      shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 4, offset: Offset(0, 1))],
    );

    final painters = <TextPainter>[];
    double totalArcWidth = 0;
    for (int i = 0; i < trimmed.length; i++) {
      final tp = TextPainter(
        text: TextSpan(text: trimmed[i], style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      painters.add(tp);
      totalArcWidth += tp.width;
    }

    final totalAngle = (totalArcWidth / radius).clamp(0.0, math.pi * 1.15);
    // Draw along bottom arc centered at pi/2, reading left-to-right
    double angle = math.pi / 2 + totalAngle / 2;
    for (final tp in painters) {
      final charAngle = tp.width / radius;
      final midAngle = angle - charAngle / 2;
      final x = center.dx + radius * math.cos(midAngle);
      final y = center.dy + radius * math.sin(midAngle);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(midAngle - math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();

      angle -= charAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _CurvedDiscTextPainter old) =>
      old.text != text || old.color != color;
}

/// Cute, bold, rounded, fluffy literal Play <-> Pause glyph (no container)
class _FluffyPlayPausePainter extends CustomPainter {
  final double t; // 0 = Play, 1 = Pause
  final Color color;
  const _FluffyPlayPausePainter({required this.t, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final glow = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final outline = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    if (t < 0.5) {
      final k = 1.0 - t * 2.0;
      canvas.save();
      canvas.translate(w * 0.5, h * 0.5);
      canvas.scale(0.85 + 0.15 * k, 1.0);
      canvas.translate(-w * 0.5, -h * 0.5);
      final tri = Path()
        ..moveTo(w * 0.30, h * 0.22)
        ..lineTo(w * 0.78, h * 0.50)
        ..lineTo(w * 0.30, h * 0.78)
        ..close();
      canvas.drawPath(tri, glow);
      canvas.drawPath(tri, outline);
      canvas.drawPath(tri, fill);
      canvas.restore();
    } else {
      final k = (t - 0.5) * 2.0;
      final barW = lerpDouble(9.5, 11.5, k)!;
      final barH = h * lerpDouble(0.50, 0.58, k)!;
      final r = Radius.circular(barW * 0.5);
      final leftBar = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.35, h * 0.50), width: barW, height: barH),
        r,
      );
      final rightBar = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.65, h * 0.50), width: barW, height: barH),
        r,
      );
      canvas.drawRRect(leftBar, glow);
      canvas.drawRRect(rightBar, glow);
      canvas.drawRRect(leftBar, fill);
      canvas.drawRRect(rightBar, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _FluffyPlayPausePainter old) => old.t != t || old.color != color;
}

/// Cute, bold, rounded, fluffy literal Skip Next/Prev glyph (no container)
class _FluffySkipPainter extends CustomPainter {
  final bool forward;
  final Color color;
  const _FluffySkipPainter({required this.forward, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.save();
    if (!forward) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final tri = Path()
      ..moveTo(w * 0.22, h * 0.24)
      ..lineTo(w * 0.64, h * 0.50)
      ..lineTo(w * 0.22, h * 0.76)
      ..close();
    canvas.drawPath(tri, stroke);
    canvas.drawPath(tri, fill);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.78, h * 0.50), width: 6.2, height: h * 0.56),
        const Radius.circular(3.1),
      ),
      fill,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FluffySkipPainter old) => old.forward != forward || old.color != color;
}

/// Cute, bold, rounded, fluffy Shuffle glyph (no container)
class _FluffyShufflePainter extends CustomPainter {
  final Color color;
  final bool active;
  const _FluffyShufflePainter({required this.color, required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 3.2 : 2.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final p1 = Path()
      ..moveTo(w * 0.14, h * 0.30)
      ..cubicTo(w * 0.44, h * 0.30, w * 0.56, h * 0.70, w * 0.84, h * 0.70);
    final p2 = Path()
      ..moveTo(w * 0.14, h * 0.70)
      ..cubicTo(w * 0.44, h * 0.70, w * 0.56, h * 0.30, w * 0.84, h * 0.30);
    canvas.drawPath(p1, p);
    canvas.drawPath(p2, p);

    // Rounded arrowheads
    canvas.drawLine(Offset(w * 0.74, h * 0.20), Offset(w * 0.86, h * 0.30), p);
    canvas.drawLine(Offset(w * 0.74, h * 0.40), Offset(w * 0.86, h * 0.30), p);
    canvas.drawLine(Offset(w * 0.74, h * 0.60), Offset(w * 0.86, h * 0.70), p);
    canvas.drawLine(Offset(w * 0.74, h * 0.80), Offset(w * 0.86, h * 0.70), p);
  }

  @override
  bool shouldRepaint(covariant _FluffyShufflePainter old) => old.color != color || old.active != active;
}

/// Cute, bold, rounded, fluffy Repeat glyph (no container)
class _FluffyRepeatPainter extends CustomPainter {
  final int mode;
  final Color color;
  const _FluffyRepeatPainter({required this.mode, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = mode > 0 ? 3.2 : 2.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final top = Path()
      ..moveTo(w * 0.20, h * 0.48)
      ..quadraticBezierTo(w * 0.20, h * 0.26, w * 0.46, h * 0.26)
      ..lineTo(w * 0.80, h * 0.26);
    final bot = Path()
      ..moveTo(w * 0.80, h * 0.52)
      ..quadraticBezierTo(w * 0.80, h * 0.74, w * 0.54, h * 0.74)
      ..lineTo(w * 0.20, h * 0.74);
    canvas.drawPath(top, p);
    canvas.drawPath(bot, p);

    canvas.drawLine(Offset(w * 0.70, h * 0.16), Offset(w * 0.82, h * 0.26), p);
    canvas.drawLine(Offset(w * 0.70, h * 0.36), Offset(w * 0.82, h * 0.26), p);
    canvas.drawLine(Offset(w * 0.30, h * 0.64), Offset(w * 0.18, h * 0.74), p);
    canvas.drawLine(Offset(w * 0.30, h * 0.84), Offset(w * 0.18, h * 0.74), p);

    if (mode == 3) {
      final tp = TextPainter(
        text: TextSpan(
          text: '1',
          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(w * 0.5 - tp.width * 0.5, h * 0.5 - tp.height * 0.5));
    }
  }

  @override
  bool shouldRepaint(covariant _FluffyRepeatPainter old) => old.mode != mode || old.color != color;
}

class _LiquidMiniSeekPainter extends CustomPainter {
  final double progress;
  final double phase;
  final double energy;
  final Color primary;
  final Color secondary;
  final bool isPlaying;

  _LiquidMiniSeekPainter({
    required this.progress,
    required this.phase,
    required this.energy,
    required this.primary,
    required this.secondary,
    required this.isPlaying,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.002) return;
    final fillX = (size.width * progress).clamp(0.0, size.width);
    final amp = isPlaying ? (3.5 + energy.clamp(0.0, 1.0) * 6.5) : 1.5;
    final path = Path()..moveTo(0, 0);
    const segs = 12;
    for (int i = 0; i <= segs; i++) {
      final t = i / segs;
      final y = t * size.height;
      final wave = math.sin(t * math.pi * 2.5 - phase * 3.0) * amp;
      final x = (fillX + wave).clamp(0.0, size.width);
      path.lineTo(x, y);
    }
    path.lineTo(0, size.height);
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: [
            primary.withValues(alpha: 0.24 + energy * 0.10),
            secondary.withValues(alpha: 0.14),
          ],
        ).createShader(Rect.fromLTWH(0, 0, fillX + amp, size.height)),
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidMiniSeekPainter old) =>
      old.progress != progress ||
      old.phase != phase ||
      old.energy != energy ||
      old.primary != primary ||
      old.isPlaying != isPlaying;
}
