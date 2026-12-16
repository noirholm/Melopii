import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/presets.dart';
import '../engine/art_cache.dart';
import '../theme/soundwebs_theme.dart';
import '../widgets/morphing_player.dart';
import '../widgets/wave_seekbar.dart';
import 'library_tab.dart';

enum GlobalMediaFxMode { off, followMain, custom }

enum SmartEngineMode { auto, custom }

class SmartProfile {
  final String key;
  final String label;
  final List<double> bands;
  final double bass;
  final double treble;
  final double virtualize;

  const SmartProfile({
    required this.key,
    required this.label,
    required this.bands,
    this.bass = 50.0,
    this.treble = 50.0,
    this.virtualize = 20.0,
  });

  SmartProfile copyWith({
    List<double>? bands,
    double? bass,
    double? treble,
    double? virtualize,
  }) =>
      SmartProfile(
        key: key,
        label: label,
        bands: bands ?? List<double>.from(this.bands),
        bass: bass ?? this.bass,
        treble: treble ?? this.treble,
        virtualize: virtualize ?? this.virtualize,
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'label': label,
        'bands': bands,
        'bass': bass,
        'treble': treble,
        'virtualize': virtualize,
      };

  static SmartProfile fromJson(Map<String, dynamic> m, SmartProfile fallback) {
    final raw = (m['bands'] as List<dynamic>?)?.map((e) => (e as num).toDouble()).toList();
    return SmartProfile(
      key: m['key'] as String? ?? fallback.key,
      label: m['label'] as String? ?? fallback.label,
      bands: (raw != null && raw.length == 10) ? raw : List<double>.from(fallback.bands),
      bass: (m['bass'] as num?)?.toDouble() ?? fallback.bass,
      treble: (m['treble'] as num?)?.toDouble() ?? fallback.treble,
      virtualize: (m['virtualize'] as num?)?.toDouble() ?? fallback.virtualize,
    );
  }
}

final Map<String, SmartProfile> kDefaultSmartProfiles = {
  'src_music': const SmartProfile(key: 'src_music', label: 'Music', bands: [2.0, 1.5, 0.5, 0.0, 0.0, 0.5, 1.5, 2.5, 2.0, 1.5], bass: 54, treble: 56, virtualize: 25),
  'src_movie': const SmartProfile(key: 'src_movie', label: 'Movie / Video', bands: [4.5, 3.5, 1.5, -0.5, 1.0, 2.5, 3.0, 2.0, 1.5, 1.0], bass: 64, treble: 58, virtualize: 72),
  'src_game': const SmartProfile(key: 'src_game', label: 'Gaming', bands: [3.5, 2.5, 0.0, -1.0, 0.5, 2.0, 3.5, 4.5, 4.0, 2.5], bass: 58, treble: 66, virtualize: 82),
  'src_podcast': const SmartProfile(key: 'src_podcast', label: 'Podcast / Voice', bands: [-4.0, -3.0, -1.0, 1.5, 3.5, 4.5, 3.5, 1.5, 0.0, -1.5], bass: 38, treble: 58, virtualize: 10),
  'src_social': const SmartProfile(key: 'src_social', label: 'Social / Reels', bands: [1.5, 1.0, 0.5, 0.5, 1.5, 2.0, 2.0, 1.5, 1.0, 0.5], bass: 54, treble: 54, virtualize: 35),
  'src_calls': const SmartProfile(key: 'src_calls', label: 'Voice Call', bands: [-5.0, -3.5, 0.0, 2.5, 4.5, 5.0, 4.0, 2.0, 0.0, -2.0], bass: 35, treble: 60, virtualize: 0),
  'out_earphones': const SmartProfile(key: 'out_earphones', label: 'Earphones', bands: [2.5, 2.0, 0.5, -0.5, 0.0, 0.5, 1.5, 2.5, 2.0, 1.5], bass: 55, treble: 55, virtualize: 28),
  'out_headphones': const SmartProfile(key: 'out_headphones', label: 'Headphones', bands: [1.5, 1.0, 0.5, 0.0, 0.0, 0.5, 1.0, 1.5, 2.0, 2.0], bass: 52, treble: 54, virtualize: 45),
  'out_airbuds': const SmartProfile(key: 'out_airbuds', label: 'Airbuds / AirPods', bands: [4.0, 3.0, 1.0, -0.5, 0.5, 1.0, 2.0, 2.5, 2.5, 2.0], bass: 60, treble: 56, virtualize: 38),
  'out_speaker': const SmartProfile(key: 'out_speaker', label: 'External Speaker', bands: [3.0, 2.0, 1.0, 0.0, 0.5, 1.0, 2.0, 2.5, 2.0, 1.5], bass: 58, treble: 56, virtualize: 40),
  'out_device_speaker': const SmartProfile(key: 'out_device_speaker', label: 'Device Speaker', bands: [-3.0, 0.0, 2.5, 3.5, 3.0, 2.5, 3.0, 3.5, 2.5, 1.0], bass: 46, treble: 60, virtualize: 20),
  'out_earpiece': const SmartProfile(key: 'out_earpiece', label: 'Earpiece', bands: [-6.0, -4.0, 0.0, 3.0, 4.5, 5.0, 3.5, 1.5, -1.0, -3.0], bass: 30, treble: 58, virtualize: 0),
};

class SettingsTab extends StatefulWidget {
  final bool globalDsp;
  final GlobalMediaFxMode globalMediaFxMode;
  final bool callBooster;
  final bool ringtoneBooster;
  final List<double> customGlobalBands;
  final double customGlobalPreamp;
  final double customGlobalBass;
  final double customGlobalTreble;
  final double customGlobalBalance;
  final double customGlobalVirtualize;
  final double customGlobalReverbMix;
  final double customGlobalRotation3d;
  final double customGlobalPitch;
  final double customGlobalLoudness;
  final bool customGlobalBoost;
  final bool customGlobalOptimize;

  final bool smartEngineEnabled;
  final SmartEngineMode smartEngineMode;
  final String detectedSourceType;
  final String detectedSourceLabel;
  final String detectedOutputType;
  final String detectedOutputLabel;
  final String detectedDeviceId;
  final Map<String, SmartProfile> smartCustomProfiles;
  final int customAccentArgb;

  final String widgetStyle; // 'liquid', 'frost', 'material_you'
  final double widgetCornerRadius;
  final double widgetOpacity;
  final bool widgetShowArt;
  final bool widgetShowProgress;
  final bool widgetShowControls;
  final void Function({
    String? style,
    double? cornerRadius,
    double? opacity,
    bool? showArt,
    bool? showProgress,
    bool? showControls,
  })? onWidgetConfigChanged;

  final bool visEnabled;
  final double visOpacity;
  final bool launcherIconVisible;
  final bool dynamicColors;
  final bool openPlayerOnTap;
  final bool colorfulKnobs;
  final bool gaplessPlayback;
  final bool resumeOnHeadset;
  final bool resumeOnBluetooth;
  final bool strictMediaKeys;
  final bool keepScreenOn;
  final bool restorePosition;
  final bool monoEnabled;
  final int crossfadeMs;
  final double albumCornerRadius;
  final SeekbarStyle seekbarStyle;
  final AlbumArtStyle albumArtStyle;
  final VisMode visMode;
  final LibraryViewStyle libraryViewStyle;
  final bool ignoreShortTracks;
  final List<String> allFolders;
  final Set<String> excludedFolders;
  final String outputDevice;
  final int sampleRate;
  final String activeVisName;
  final int visPresetCount;
  final int libraryCount;
  final int? sleepMinutesRemaining;

  // Poweramp-style extra audio & playback settings
  final bool dvcEnabled;
  final bool replayGainEnabled;
  final bool fadeOnPlayPause;
  final int bufferSizeMs;
  final String resamplerQuality;

  final ValueChanged<bool> onGlobalDspChanged;
  final ValueChanged<GlobalMediaFxMode>? onGlobalMediaFxModeChanged;
  final ValueChanged<bool> onCallRingBoostChanged;
  final ValueChanged<bool>? onCallBoosterChanged;
  final ValueChanged<bool>? onRingtoneBoosterChanged;
  final void Function(int band, double gain)? onCustomGlobalBandChanged;
  final ValueChanged<double>? onCustomGlobalPreampChanged;
  final ValueChanged<double>? onCustomGlobalBassChanged;
  final ValueChanged<double>? onCustomGlobalTrebleChanged;
  final ValueChanged<double>? onCustomGlobalBalanceChanged;
  final ValueChanged<double>? onCustomGlobalVirtualizeChanged;
  final ValueChanged<double>? onCustomGlobalReverbMixChanged;
  final ValueChanged<double>? onCustomGlobalRotation3dChanged;
  final ValueChanged<double>? onCustomGlobalPitchChanged;
  final ValueChanged<double>? onCustomGlobalLoudnessChanged;
  final ValueChanged<bool>? onCustomGlobalBoostChanged;
  final ValueChanged<bool>? onCustomGlobalOptimizeChanged;

  final ValueChanged<bool>? onSmartEngineEnabledChanged;
  final ValueChanged<SmartEngineMode>? onSmartEngineModeChanged;
  final ValueChanged<SmartProfile>? onSmartCustomProfileChanged;
  final VoidCallback? onRefreshSmartContext;

  final ValueChanged<bool> onVisEnabledChanged;
  final ValueChanged<double> onVisOpacityChanged;
  final ValueChanged<bool> onLauncherIconChanged;
  final ValueChanged<bool> onDynamicColorsChanged;
  final ValueChanged<int>? onCustomAccentChanged;
  final ValueChanged<bool> onOpenPlayerOnTapChanged;
  final ValueChanged<bool> onColorfulKnobsChanged;
  final ValueChanged<bool> onGaplessChanged;
  final ValueChanged<bool> onResumeHeadsetChanged;
  final ValueChanged<bool> onResumeBluetoothChanged;
  final ValueChanged<bool> onStrictMediaKeysChanged;
  final ValueChanged<bool> onKeepScreenOnChanged;
  final ValueChanged<bool> onRestorePositionChanged;
  final ValueChanged<bool> onMonoChanged;
  final ValueChanged<int> onCrossfadeChanged;
  final ValueChanged<double> onAlbumCornerChanged;
  final ValueChanged<SeekbarStyle> onSeekbarStyleChanged;
  final ValueChanged<AlbumArtStyle> onAlbumArtStyleChanged;
  final ValueChanged<VisMode> onVisModeChanged;
  final ValueChanged<LibraryViewStyle> onLibraryViewStyleChanged;
  final ValueChanged<bool> onIgnoreShortTracksChanged;
  final ValueChanged<String> onToggleFolderExcluded;
  final ValueChanged<bool>? onDvcChanged;
  final ValueChanged<bool>? onReplayGainChanged;
  final ValueChanged<bool>? onFadeOnPlayPauseChanged;
  final ValueChanged<int>? onBufferSizeChanged;
  final ValueChanged<String>? onResamplerQualityChanged;
  final VoidCallback onPickVisPreset;
  final VoidCallback onOpenSleepTimer;
  final VoidCallback onRescanLibrary;
  final VoidCallback onOpenEqTab;
  final VoidCallback onOpenAutoEq;
  final VoidCallback onResetDefaults;

  const SettingsTab({
    super.key,
    required this.globalDsp,
    this.globalMediaFxMode = GlobalMediaFxMode.off,
    this.callBooster = false,
    this.ringtoneBooster = false,
    this.customGlobalBands = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.customGlobalPreamp = 0.0,
    this.customGlobalBass = 50.0,
    this.customGlobalTreble = 50.0,
    this.customGlobalBalance = 0.0,
    this.customGlobalVirtualize = 0.0,
    this.customGlobalReverbMix = 0.0,
    this.customGlobalRotation3d = 0.0,
    this.customGlobalPitch = 0.0,
    this.customGlobalLoudness = 0.0,
    this.customGlobalBoost = false,
    this.customGlobalOptimize = false,
    this.smartEngineEnabled = false,
    this.smartEngineMode = SmartEngineMode.auto,
    this.detectedSourceType = 'music',
    this.detectedSourceLabel = 'Music',
    this.detectedOutputType = 'device_speaker',
    this.detectedOutputLabel = 'Device Speaker',
    this.detectedDeviceId = 'out_device_speaker',
    this.smartCustomProfiles = const {},
    this.customAccentArgb = 0xFFC5C0FF,
    this.widgetStyle = 'frost',
    this.widgetCornerRadius = 26.0,
    this.widgetOpacity = 0.85,
    this.widgetShowArt = true,
    this.widgetShowProgress = true,
    this.widgetShowControls = true,
    this.onWidgetConfigChanged,
    required this.visEnabled,
    required this.visOpacity,
    required this.launcherIconVisible,
    required this.dynamicColors,
    required this.openPlayerOnTap,
    required this.colorfulKnobs,
    required this.gaplessPlayback,
    required this.resumeOnHeadset,
    required this.resumeOnBluetooth,
    required this.strictMediaKeys,
    required this.keepScreenOn,
    required this.restorePosition,
    required this.monoEnabled,
    required this.crossfadeMs,
    required this.albumCornerRadius,
    this.seekbarStyle = SeekbarStyle.ecg,
    this.albumArtStyle = AlbumArtStyle.animeFrame,
    this.visMode = VisMode.overshadow,
    this.libraryViewStyle = LibraryViewStyle.listArt,
    this.ignoreShortTracks = false,
    this.allFolders = const [],
    this.excludedFolders = const {},
    required this.outputDevice,
    required this.sampleRate,
    required this.activeVisName,
    required this.visPresetCount,
    required this.libraryCount,
    required this.sleepMinutesRemaining,
    this.dvcEnabled = true,
    this.replayGainEnabled = false,
    this.fadeOnPlayPause = true,
    this.bufferSizeMs = 40,
    this.resamplerQuality = 'SoX High',
    required this.onGlobalDspChanged,
    this.onGlobalMediaFxModeChanged,
    required this.onCallRingBoostChanged,
    this.onCallBoosterChanged,
    this.onRingtoneBoosterChanged,
    this.onCustomGlobalBandChanged,
    this.onCustomGlobalPreampChanged,
    this.onCustomGlobalBassChanged,
    this.onCustomGlobalTrebleChanged,
    this.onCustomGlobalBalanceChanged,
    this.onCustomGlobalVirtualizeChanged,
    this.onCustomGlobalReverbMixChanged,
    this.onCustomGlobalRotation3dChanged,
    this.onCustomGlobalPitchChanged,
    this.onCustomGlobalLoudnessChanged,
    this.onCustomGlobalBoostChanged,
    this.onCustomGlobalOptimizeChanged,
    this.onSmartEngineEnabledChanged,
    this.onSmartEngineModeChanged,
    this.onSmartCustomProfileChanged,
    this.onRefreshSmartContext,
    required this.onVisEnabledChanged,
    required this.onVisOpacityChanged,
    required this.onLauncherIconChanged,
    required this.onDynamicColorsChanged,
    this.onCustomAccentChanged,
    required this.onOpenPlayerOnTapChanged,
    required this.onColorfulKnobsChanged,
    required this.onGaplessChanged,
    required this.onResumeHeadsetChanged,
    required this.onResumeBluetoothChanged,
    required this.onStrictMediaKeysChanged,
    required this.onKeepScreenOnChanged,
    required this.onRestorePositionChanged,
    required this.onMonoChanged,
    required this.onCrossfadeChanged,
    required this.onAlbumCornerChanged,
    required this.onSeekbarStyleChanged,
    required this.onAlbumArtStyleChanged,
    required this.onVisModeChanged,
    required this.onLibraryViewStyleChanged,
    required this.onIgnoreShortTracksChanged,
    required this.onToggleFolderExcluded,
    this.onDvcChanged,
    this.onReplayGainChanged,
    this.onFadeOnPlayPauseChanged,
    this.onBufferSizeChanged,
    this.onResamplerQualityChanged,
    required this.onPickVisPreset,
    required this.onOpenSleepTimer,
    required this.onRescanLibrary,
    required this.onOpenEqTab,
    required this.onOpenAutoEq,
    required this.onResetDefaults,
  });

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  void _openChildPage(BuildContext context, String title, Widget Function(BuildContext ctx) bodyBuilder) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (_, __, ___) => _SettingsSubPage(title: title, bodyBuilder: bodyBuilder),
        transitionsBuilder: (_, anim, __, child) {
          final fade = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          final zoom = Tween<double>(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutQuart));
          return FadeTransition(
            opacity: fade,
            child: ScaleTransition(scale: zoom, child: child),
          );
        },
      ),
    );
  }

  /// Large fluffy cute icon with NO container box.
  Widget _fluffyIcon(IconData icon, Color color, {double size = 29}) {
    return Icon(
      icon,
      size: size,
      color: color,
      shadows: [Shadow(color: color.withValues(alpha: 0.32), blurRadius: 10)],
    );
  }

  Widget _catTile(
    BuildContext context, {
    required IconData icon,
    required Color tint,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SubtleSpringTap(
        scaleDown: 0.97,
        onTap: onTap,
        child: GlassSurface(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          radius: 22,
          child: Row(
            children: [
              _fluffyIcon(icon, tint),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, letterSpacing: -0.2)),
                    const SizedBox(height: 2),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: SwTheme.textMuted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 22, color: SwTheme.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _switchRow(IconData icon, Color tint, String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          _fluffyIcon(icon, tint, size: 26),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                Text(subtitle, style: const TextStyle(fontSize: 11.5, color: SwTheme.textMuted)),
              ],
            ),
          ),
          Switch(value: value, activeThumbColor: tint, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _actionRow(IconData icon, Color tint, String title, String subtitle, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            _fluffyIcon(icon, tint, size: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                  Text(subtitle, style: const TextStyle(fontSize: 11.5, color: SwTheme.textMuted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 20, color: SwTheme.textMuted),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fxModeLabel = switch (widget.globalMediaFxMode) {
      GlobalMediaFxMode.off => 'Off',
      GlobalMediaFxMode.followMain => 'Follow Main EQ',
      GlobalMediaFxMode.custom => 'Custom Deck',
    };

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 175),
        children: [
          Row(
            children: [
              const Text('Settings', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${widget.sampleRate ~/ 1000} kHz • ${widget.outputDevice}',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 1. Device FX (Call Booster, Ringtone Booster, 3-Mode Global Media FX)
          _catTile(
            context,
            icon: Icons.speaker_group_rounded,
            tint: const Color(0xFF7CE8FF),
            title: 'Device FX',
            subtitle: 'Call & Ringtone Boost • All Media: $fxModeLabel',
            onTap: () => _openDeviceFxPage(context),
          ),

          // 2. Smart Source Engine (Dolby Atmos-like Source + Output Auto/Custom)
          _catTile(
            context,
            icon: Icons.auto_awesome_rounded,
            tint: const Color(0xFFFFB5E8),
            title: 'Smart Source Engine',
            subtitle: widget.smartEngineEnabled
                ? '${widget.smartEngineMode == SmartEngineMode.auto ? "Auto" : "Custom"} • ${widget.detectedSourceLabel} → ${widget.detectedOutputLabel}'
                : 'Adaptive source & output audio intelligence',
            onTap: () => _openSmartSourcePage(context),
          ),

          // 3. Audio & Output (Poweramp Audio Engine)
          _catTile(
            context,
            icon: Icons.graphic_eq_rounded,
            tint: cs.primary,
            title: 'Audio & Output',
            subtitle: 'Oboe Float • ${widget.bufferSizeMs}ms • ${widget.resamplerQuality} • Crossfade ${widget.crossfadeMs}ms',
            onTap: () => _openChildPage(
              context,
              'Audio & Output',
              (ctx) => StatefulBuilder(
                builder: (ctx, setLocal) => ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                  children: [
                    GlassSurface(
                      child: Column(
                        children: [
                          _actionRow(Icons.equalizer_rounded, cs.primary, 'Open Equalizer & Decks', '10-Band ISO, Reverb, Virtualizer, 3D', () {
                            Navigator.pop(ctx);
                            widget.onOpenEqTab();
                          }),
                          _actionRow(Icons.headphones_rounded, const Color(0xFFA0E7E5), 'AutoEQ Headphone Profiles', 'Match your headphone frequency target', () {
                            Navigator.pop(ctx);
                            widget.onOpenAutoEq();
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassSurface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('PLAYBACK & DSP ENGINE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                          const SizedBox(height: 6),
                          _switchRow(Icons.bolt_rounded, const Color(0xFFFFD166), 'Direct Volume Control (DVC)', 'High headroom with reduced distortion', widget.dvcEnabled, (v) {
                            widget.onDvcChanged?.call(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.layers_rounded, const Color(0xFF95E1D3), 'Gapless Playback', 'Zero-gap transition between album tracks', widget.gaplessPlayback, (v) {
                            widget.onGaplessChanged(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.waves_rounded, const Color(0xFFB5B9FF), 'Fade on Play / Pause / Seek', 'Smooth micro-ramps prevent clicks', widget.fadeOnPlayPause, (v) {
                            widget.onFadeOnPlayPauseChanged?.call(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.bar_chart_rounded, const Color(0xFFF38181), 'ReplayGain Normalization', 'Consistent volume across tracks', widget.replayGainEnabled, (v) {
                            widget.onReplayGainChanged?.call(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.hearing_rounded, const Color(0xFFA8D8EA), 'Mono Downmix', 'Sum stereo channels to mono', widget.monoEnabled, (v) {
                            widget.onMonoChanged(v);
                            setLocal(() {});
                          }),
                          const SizedBox(height: 8),
                          Text('Crossfade: ${widget.crossfadeMs} ms', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          Slider(
                            min: 0,
                            max: 6000,
                            divisions: 24,
                            value: widget.crossfadeMs.toDouble(),
                            activeColor: cs.primary,
                            onChanged: (v) {
                              widget.onCrossfadeChanged(v.round());
                              setLocal(() {});
                            },
                          ),
                          const SizedBox(height: 4),
                          Text('Audio Buffer: ${widget.bufferSizeMs} ms', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          Slider(
                            min: 10,
                            max: 120,
                            divisions: 11,
                            value: widget.bufferSizeMs.toDouble(),
                            activeColor: cs.secondary,
                            onChanged: (v) {
                              widget.onBufferSizeChanged?.call(v.round());
                              setLocal(() {});
                            },
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Text('Resampler', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                              const Spacer(),
                              Wrap(
                                spacing: 6,
                                children: ['Linear', 'SoX High', 'SoX Ultra'].map((q) {
                                  final sel = widget.resamplerQuality == q;
                                  return GestureDetector(
                                    onTap: () {
                                      widget.onResamplerQualityChanged?.call(q);
                                      setLocal(() {});
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: sel ? cs.primary.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.06),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Text(q, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: sel ? cs.primary : SwTheme.textSecondary)),
                                    ),
                                  );
                                }).toList(),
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

          // 4. Look & Feel
          _catTile(
            context,
            icon: Icons.palette_rounded,
            tint: const Color(0xFFFFA6C9),
            title: 'Look & Feel',
            subtitle: 'Adaptive colors • Seekbar • Album art • Theme',
            onTap: () => _openChildPage(
              context,
              'Look & Feel',
              (ctx) => StatefulBuilder(
                builder: (ctx, setLocal) => ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                  children: [
                    GlassSurface(
                      child: Column(
                        children: [
                          _switchRow(Icons.color_lens_rounded, const Color(0xFFFFA6C9), 'Dynamic Album Art Colors', 'Adapt theme to current cover', widget.dynamicColors, (v) {
                            widget.onDynamicColorsChanged(v);
                            setLocal(() {});
                          }),
                          if (!widget.dynamicColors) ...[
                            const SizedBox(height: 8),
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Custom Accent Color', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: SwTheme.textSecondary)),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                0xFFC5C0FF,
                                0xFFFFB5E8,
                                0xFF7CE8FF,
                                0xFF88D8B0,
                                0xFFFFD166,
                                0xFFFF8A80,
                                0xFFB39DDB,
                                0xFF1DB954,
                              ].map((argb) {
                                final sel = widget.customAccentArgb == argb;
                                return GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    widget.onCustomAccentChanged?.call(argb);
                                    setLocal(() {});
                                  },
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(argb),
                                      border: sel ? Border.all(color: Colors.white, width: 2.5) : null,
                                      boxShadow: sel ? [BoxShadow(color: Color(argb).withValues(alpha: 0.6), blurRadius: 10)] : null,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 6),
                          ],
                          _switchRow(Icons.dialpad_rounded, const Color(0xFFB5B9FF), 'Colorful Rotary Knobs', 'Vibrant gradient knob arcs', widget.colorfulKnobs, (v) {
                            widget.onColorfulKnobsChanged(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.light_mode_rounded, const Color(0xFFFFD166), 'Keep Screen On', 'Prevent sleep while in player', widget.keepScreenOn, (v) {
                            widget.onKeepScreenOnChanged(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.apps_rounded, const Color(0xFF88D8B0), 'Show Launcher Icon', 'Keep Melopii visible in app drawer', widget.launcherIconVisible, (v) {
                            widget.onLauncherIconChanged(v);
                            setLocal(() {});
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassSurface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('SEEKBAR STYLE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: SeekbarStyle.values.map((s) {
                              final sel = widget.seekbarStyle == s;
                              return GestureDetector(
                                onTap: () {
                                  widget.onSeekbarStyleChanged(s);
                                  setLocal(() {});
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: sel ? cs.primary.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    switch (s) {
                                      SeekbarStyle.ecg => 'Soundwave',
                                      SeekbarStyle.prism => 'Center Beam',
                                      SeekbarStyle.snake => 'Snake',
                                      SeekbarStyle.wave => 'Bars',
                                      SeekbarStyle.pill => 'Pill',
                                      SeekbarStyle.normal => 'Minimal',
                                    },
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: sel ? cs.primary : SwTheme.textSecondary),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 14),
                          Text('ALBUM ART STYLE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: AlbumArtStyle.values.map((s) {
                              final sel = widget.albumArtStyle == s;
                              return GestureDetector(
                                onTap: () {
                                  widget.onAlbumArtStyleChanged(s);
                                  setLocal(() {});
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: sel ? cs.primary.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    switch (s) {
                                      AlbumArtStyle.rounded => 'Rounded',
                                      AlbumArtStyle.vinyl => 'Vinyl Disc',
                                      AlbumArtStyle.animeFrame => 'Anime Frame',
                                      AlbumArtStyle.circle => 'Circle',
                                      AlbumArtStyle.sharp => 'Sharp',
                                    },
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: sel ? cs.primary : SwTheme.textSecondary),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4b. Home Widgets Studio (Liquid Glass, Frost Glass, Material You • 4x1, 4x2, 2x2)
          _catTile(
            context,
            icon: Icons.widgets_rounded,
            tint: const Color(0xFF9BF6FF),
            title: 'Home Widgets',
            subtitle: 'Liquid Glass • Frost Glass • Material You (4x1, 4x2, 2x2)',
            onTap: () => _openWidgetStudioPage(context),
          ),

          // 5. Visualizers
          _catTile(
            context,
            icon: Icons.auto_fix_high_rounded,
            tint: const Color(0xFFB39DDB),
            title: 'Visualizers',
            subtitle: '${widget.visEnabled ? widget.activeVisName : "Off"} • ${widget.visPresetCount} presets',
            onTap: () => _openChildPage(
              context,
              'Visualizers',
              (ctx) => StatefulBuilder(
                builder: (ctx, setLocal) => ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                  children: [
                    GlassSurface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _switchRow(Icons.blur_on_rounded, const Color(0xFFB39DDB), 'Enable Reactive Visualizer', 'Live FFT & beat-driven Milk shaders', widget.visEnabled, (v) {
                            widget.onVisEnabledChanged(v);
                            setLocal(() {});
                          }),
                          _actionRow(Icons.style_rounded, cs.primary, 'Active Preset', widget.activeVisName, () {
                            Navigator.pop(ctx);
                            widget.onPickVisPreset();
                          }),
                          const SizedBox(height: 8),
                          Text('Opacity: ${(widget.visOpacity * 100).round()}%', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          Slider(
                            min: 0.15,
                            max: 1.0,
                            value: widget.visOpacity,
                            activeColor: cs.primary,
                            onChanged: (v) {
                              widget.onVisOpacityChanged(v);
                              setLocal(() {});
                            },
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            children: VisMode.values.map((m) {
                              final sel = widget.visMode == m;
                              return GestureDetector(
                                onTap: () {
                                  widget.onVisModeChanged(m);
                                  setLocal(() {});
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: sel ? cs.primary.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    switch (m) {
                                      VisMode.withAlbumArt => 'With Album Art',
                                      VisMode.overshadow => 'Overshadow',
                                      VisMode.fullScreen => 'Full Screen',
                                    },
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: sel ? cs.primary : SwTheme.textSecondary),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 6. Library & Folders
          _catTile(
            context,
            icon: Icons.library_music_rounded,
            tint: const Color(0xFF80CBC4),
            title: 'Library & Scanner',
            subtitle: '${widget.libraryCount} tracks • ${widget.allFolders.length} folders',
            onTap: () => _openChildPage(
              context,
              'Library & Scanner',
              (ctx) => StatefulBuilder(
                builder: (ctx, setLocal) => ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                  children: [
                    GlassSurface(
                      child: Column(
                        children: [
                          _actionRow(Icons.refresh_rounded, const Color(0xFF80CBC4), 'Rescan Audio Library', 'Scan MediaStore for new tracks', () {
                            widget.onRescanLibrary();
                            Navigator.pop(ctx);
                          }),
                          _switchRow(Icons.timer_off_rounded, const Color(0xFFFFB74D), 'Ignore Short Tracks (<30s)', 'Hide notification tones and clips', widget.ignoreShortTracks, (v) {
                            widget.onIgnoreShortTracksChanged(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.open_in_full_rounded, cs.primary, 'Tap Track Opens Player', 'Expand player when tapping a song', widget.openPlayerOnTap, (v) {
                            widget.onOpenPlayerOnTapChanged(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.history_rounded, const Color(0xFFB5B9FF), 'Restore Last Position', 'Resume track timestamp on launch', widget.restorePosition, (v) {
                            widget.onRestorePositionChanged(v);
                            setLocal(() {});
                          }),
                          _actionRow(Icons.cleaning_services_rounded, const Color(0xFFF48FB1), 'Clear Album Art Cache', 'Free cached cover thumbnails', () {
                            AlbumArtCache.instance.clear();
                            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Album art cache cleared')));
                          }),
                        ],
                      ),
                    ),
                    if (widget.allFolders.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      GlassSurface(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('INCLUDED FOLDERS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                            const SizedBox(height: 6),
                            for (final f in widget.allFolders)
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                activeColor: cs.primary,
                                title: Text(f.split('/').last, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                                subtitle: Text(f, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: SwTheme.textMuted)),
                                value: !widget.excludedFolders.contains(f),
                                onChanged: (_) {
                                  widget.onToggleFolderExcluded(f);
                                  setLocal(() {});
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // 7. Headset / Bluetooth
          _catTile(
            context,
            icon: Icons.bluetooth_audio_rounded,
            tint: const Color(0xFF90CAF9),
            title: 'Headset / Bluetooth',
            subtitle: 'Auto-resume & hardware media keys',
            onTap: () => _openChildPage(
              context,
              'Headset / Bluetooth',
              (ctx) => StatefulBuilder(
                builder: (ctx, setLocal) => ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                  children: [
                    GlassSurface(
                      child: Column(
                        children: [
                          _switchRow(Icons.headset_rounded, const Color(0xFF90CAF9), 'Resume on Wired Headset', 'Start playback when earphones plug in', widget.resumeOnHeadset, (v) {
                            widget.onResumeHeadsetChanged(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.bluetooth_connected_rounded, const Color(0xFF80CBC4), 'Resume on Bluetooth', 'Auto-resume when A2DP/BLE connects', widget.resumeOnBluetooth, (v) {
                            widget.onResumeBluetoothChanged(v);
                            setLocal(() {});
                          }),
                          _switchRow(Icons.gamepad_rounded, const Color(0xFFFFD166), 'Strict Media Button Priority', 'Keep headset double/triple tap focus', widget.strictMediaKeys, (v) {
                            widget.onStrictMediaKeysChanged(v);
                            setLocal(() {});
                          }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 8. Timer, Reset & About
          _catTile(
            context,
            icon: Icons.bedtime_rounded,
            tint: const Color(0xFFFFD54F),
            title: 'Sleep Timer & About',
            subtitle: widget.sleepMinutesRemaining != null ? '${widget.sleepMinutesRemaining} min remaining' : 'Melopii v5.1 • Reset defaults',
            onTap: () => _openChildPage(
              context,
              'Sleep Timer & About',
              (ctx) => ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                children: [
                  GlassSurface(
                    child: Column(
                      children: [
                        _actionRow(
                          Icons.bedtime_rounded,
                          const Color(0xFFFFD54F),
                          'Sleep Timer',
                          widget.sleepMinutesRemaining != null ? '${widget.sleepMinutesRemaining} min remaining' : 'Fade out & pause automatically',
                          () {
                            Navigator.pop(ctx);
                            widget.onOpenSleepTimer();
                          },
                        ),
                        _actionRow(Icons.restore_rounded, const Color(0xFFFF8A80), 'Reset All Settings', 'Restore factory EQ, FX & UI defaults', () {
                          widget.onResetDefaults();
                          Navigator.pop(ctx);
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const GlassSurface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Melopii Audio Engine', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        SizedBox(height: 4),
                        Text('Version 5.1 • Noirholm', style: TextStyle(fontSize: 12.5, color: SwTheme.textSecondary)),
                        SizedBox(height: 6),
                        Text(
                          'Powered by Rust Symphonia multi-codec decoder, 64-bit Biquad DSP, Oboe low-latency audio output, and Smart Source Engine.',
                          style: TextStyle(fontSize: 12, color: SwTheme.textMuted),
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
    );
  }

  void _openWidgetStudioPage(BuildContext context) {
    String previewRatio = '4x2';
    _openChildPage(
      context,
      'Home Widgets Studio',
      (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cs = Theme.of(ctx).colorScheme;
          final wStyle = widget.widgetStyle;
          final wRad = widget.widgetCornerRadius;
          final wOp = widget.widgetOpacity;

          BoxDecoration previewDeco() {
            if (wStyle == 'liquid') {
              return BoxDecoration(
                borderRadius: BorderRadius.circular(wRad),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.30 * wOp),
                    cs.primary.withValues(alpha: 0.22 * wOp),
                    cs.secondary.withValues(alpha: 0.24 * wOp),
                  ],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1.4),
                boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.22), blurRadius: 20)],
              );
            } else if (wStyle == 'material_you') {
              return BoxDecoration(
                borderRadius: BorderRadius.circular(wRad),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(cs.primary.withValues(alpha: 0.35), const Color(0xFF1A1A26)).withValues(alpha: wOp),
                    Color.alphaBlend(cs.secondary.withValues(alpha: 0.25), const Color(0xFF12121A)).withValues(alpha: wOp),
                  ],
                ),
                border: Border.all(color: cs.primary.withValues(alpha: 0.35), width: 1.0),
              );
            }
            return BoxDecoration(
              borderRadius: BorderRadius.circular(wRad),
              color: const Color(0xFF151520).withValues(alpha: (0.82 * wOp).clamp(0.25, 0.98)),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 1.0),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 48),
            children: [
              // Live Interactive Widget Preview
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('LIVE WIDGET PREVIEW', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                        const Spacer(),
                        for (final r in ['4x1', '4x2', '2x2'])
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: GestureDetector(
                              onTap: () => setLocal(() => previewRatio = r),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: previewRatio == r ? cs.primary.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(r, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: previewRatio == r ? cs.primary : SwTheme.textSecondary)),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutQuart,
                        width: previewRatio == '2x2' ? 165 : double.infinity,
                        height: previewRatio == '4x1' ? 74 : (previewRatio == '2x2' ? 165 : 138),
                        padding: const EdgeInsets.all(14),
                        decoration: previewDeco(),
                        child: previewRatio == '2x2'
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (widget.widgetShowArt)
                                    Container(
                                      width: 54,
                                      height: 54,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        gradient: LinearGradient(colors: [cs.primary, cs.secondary]),
                                      ),
                                      child: const Icon(Icons.music_note_rounded, color: Colors.white, size: 28),
                                    ),
                                  const SizedBox(height: 6),
                                  const Text('Melopii Track', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                  if (widget.widgetShowControls)
                                    const Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.skip_previous_rounded, size: 22),
                                        SizedBox(width: 8),
                                        Icon(Icons.pause_rounded, size: 26),
                                        SizedBox(width: 8),
                                        Icon(Icons.skip_next_rounded, size: 22),
                                      ],
                                    ),
                                ],
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    children: [
                                      if (widget.widgetShowArt) ...[
                                        Container(
                                          width: previewRatio == '4x1' ? 44 : 66,
                                          height: previewRatio == '4x1' ? 44 : 66,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(14),
                                            gradient: LinearGradient(colors: [cs.primary, cs.secondary]),
                                          ),
                                          child: const Icon(Icons.music_note_rounded, color: Colors.white, size: 26),
                                        ),
                                        const SizedBox(width: 12),
                                      ],
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('Midnight City', maxLines: 1, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                                            Text('Melopii Audio', maxLines: 1, style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                                          ],
                                        ),
                                      ),
                                      if (widget.widgetShowControls)
                                        Row(
                                          children: [
                                            if (previewRatio == '4x2') const Icon(Icons.skip_previous_rounded, size: 24),
                                            const SizedBox(width: 6),
                                            const Icon(Icons.pause_rounded, size: 28),
                                            const SizedBox(width: 6),
                                            const Icon(Icons.skip_next_rounded, size: 24),
                                          ],
                                        ),
                                    ],
                                  ),
                                  if (previewRatio == '4x2' && widget.widgetShowProgress) ...[
                                    const SizedBox(height: 12),
                                    LinearProgressIndicator(
                                      value: 0.45,
                                      minHeight: 3,
                                      borderRadius: BorderRadius.circular(3),
                                      color: cs.primary,
                                      backgroundColor: Colors.white.withValues(alpha: 0.14),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('WIDGET STYLE VARIANT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final (id, label) in [
                          ('liquid', 'Liquid Glass'),
                          ('frost', 'Frost Glass'),
                          ('material_you', 'Material You'),
                        ])
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.onWidgetConfigChanged?.call(style: id);
                                setLocal(() {});
                              },
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: wStyle == id ? cs.primary.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: wStyle == id ? cs.primary : SwTheme.textSecondary),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text('Corner Radius: ${wRad.round()} dp', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    Slider(
                      min: 8,
                      max: 34,
                      value: wRad,
                      activeColor: cs.primary,
                      onChanged: (v) {
                        widget.onWidgetConfigChanged?.call(cornerRadius: v);
                        setLocal(() {});
                      },
                    ),
                    Text('Glass Opacity: ${(wOp * 100).round()}%', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    Slider(
                      min: 0.3,
                      max: 1.0,
                      value: wOp,
                      activeColor: cs.secondary,
                      onChanged: (v) {
                        widget.onWidgetConfigChanged?.call(opacity: v);
                        setLocal(() {});
                      },
                    ),
                    _switchRow(Icons.image_rounded, const Color(0xFFFFB5E8), 'Show Album Art', 'Display rounded track cover on widget', widget.widgetShowArt, (v) {
                      widget.onWidgetConfigChanged?.call(showArt: v);
                      setLocal(() {});
                    }),
                    _switchRow(Icons.linear_scale_rounded, const Color(0xFF7CE8FF), 'Show Progress Bar', 'Show playback progress on 4x2 widget', widget.widgetShowProgress, (v) {
                      widget.onWidgetConfigChanged?.call(showProgress: v);
                      setLocal(() {});
                    }),
                    _switchRow(Icons.play_circle_filled_rounded, const Color(0xFF88D8B0), 'Show Controls', 'Display prev/play/next buttons', widget.widgetShowControls, (v) {
                      widget.onWidgetConfigChanged?.call(showControls: v);
                      setLocal(() {});
                    }),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openDeviceFxPage(BuildContext context) {
    _openChildPage(
      context,
      'Device FX',
      (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cs = Theme.of(ctx).colorScheme;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 48),
            children: [
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('COMMUNICATION & RINGTONE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    const SizedBox(height: 6),
                    _switchRow(
                      Icons.phone_in_talk_rounded,
                      const Color(0xFF7CE8FF),
                      'Call Booster',
                      'Boost in-call earpiece/speaker clarity & volume',
                      widget.callBooster,
                      (v) {
                        widget.onCallBoosterChanged?.call(v);
                        widget.onCallRingBoostChanged(v || widget.ringtoneBooster);
                        setLocal(() {});
                      },
                    ),
                    _switchRow(
                      Icons.notifications_active_rounded,
                      const Color(0xFFFFD166),
                      'Boost Ringtone',
                      'Maximize ringtone stream when not in silent/vibrate',
                      widget.ringtoneBooster,
                      (v) {
                        widget.onRingtoneBoosterChanged?.call(v);
                        widget.onCallRingBoostChanged(v || widget.callBooster);
                        setLocal(() {});
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('APPLY FX TO ALL MEDIA', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    const SizedBox(height: 4),
                    const Text(
                      'Applies DSP to YouTube, Spotify, Games, Reels & all device apps',
                      style: TextStyle(fontSize: 11.5, color: SwTheme.textMuted),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          for (final (mode, label) in [
                            (GlobalMediaFxMode.off, 'Off'),
                            (GlobalMediaFxMode.followMain, 'Follow Main EQ'),
                            (GlobalMediaFxMode.custom, 'Custom'),
                          ])
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  widget.onGlobalMediaFxModeChanged?.call(mode);
                                  widget.onGlobalDspChanged(mode != GlobalMediaFxMode.off);
                                  setLocal(() {});
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  decoration: BoxDecoration(
                                    color: widget.globalMediaFxMode == mode ? cs.primary.withValues(alpha: 0.24) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    label,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: widget.globalMediaFxMode == mode ? cs.primary : SwTheme.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Puffy Vertical & Horizontal Sliders Deck (revealed when Custom is selected)
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutQuart,
                child: widget.globalMediaFxMode == GlobalMediaFxMode.custom
                    ? Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: GlassSurface(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('CUSTOM GLOBAL SLIDERS DECK', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                              const SizedBox(height: 10),
                              // Vertical Puffy 10-Band EQ Sliders
                              SizedBox(
                                height: 155,
                                child: Row(
                                  children: List.generate(10, (i) {
                                    final val = widget.customGlobalBands[i];
                                    return Expanded(
                                      child: Column(
                                        children: [
                                          Text(val.toStringAsFixed(0), style: const TextStyle(fontSize: 10, color: SwTheme.textSecondary)),
                                          Expanded(
                                            child: RotatedBox(
                                              quarterTurns: 3,
                                              child: SliderTheme(
                                                data: SliderTheme.of(ctx).copyWith(
                                                  trackHeight: 7,
                                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                                                ),
                                                child: Slider(
                                                  min: -15,
                                                  max: 15,
                                                  value: val,
                                                  activeColor: cs.primary,
                                                  inactiveColor: Colors.white.withValues(alpha: 0.08),
                                                  onChanged: (v) {
                                                    widget.onCustomGlobalBandChanged?.call(i, v);
                                                    setLocal(() {});
                                                  },
                                                ),
                                              ),
                                            ),
                                          ),
                                          Text(kEqBandLabels[i], style: const TextStyle(fontSize: 9.5, color: SwTheme.textMuted)),
                                        ],
                                      ),
                                    );
                                  }),
                                ),
                              ),
                              const SizedBox(height: 12),
                              _puffyHSlider(ctx, 'Preamp', '${widget.customGlobalPreamp.toStringAsFixed(1)} dB', widget.customGlobalPreamp, -15, 15, cs.primary, (v) {
                                widget.onCustomGlobalPreampChanged?.call(v);
                                setLocal(() {});
                              }),
                              _puffyHSlider(ctx, 'Bass', '${widget.customGlobalBass.round()}%', widget.customGlobalBass, 0, 100, const Color(0xFF7CE8FF), (v) {
                                widget.onCustomGlobalBassChanged?.call(v);
                                setLocal(() {});
                              }),
                              _puffyHSlider(ctx, 'Treble', '${widget.customGlobalTreble.round()}%', widget.customGlobalTreble, 0, 100, const Color(0xFFFFB5E8), (v) {
                                widget.onCustomGlobalTrebleChanged?.call(v);
                                setLocal(() {});
                              }),
                              _puffyHSlider(ctx, 'Balance', widget.customGlobalBalance.round().toString(), widget.customGlobalBalance, -100, 100, const Color(0xFFB5B9FF), (v) {
                                widget.onCustomGlobalBalanceChanged?.call(v);
                                setLocal(() {});
                              }),
                              _puffyHSlider(ctx, 'Virtualize', '${widget.customGlobalVirtualize.round()}%', widget.customGlobalVirtualize, 0, 100, const Color(0xFFA0E7E5), (v) {
                                widget.onCustomGlobalVirtualizeChanged?.call(v);
                                setLocal(() {});
                              }),
                              _puffyHSlider(ctx, 'Reverb Mix', '${widget.customGlobalReverbMix.round()}%', widget.customGlobalReverbMix, 0, 100, const Color(0xFFB39DDB), (v) {
                                widget.onCustomGlobalReverbMixChanged?.call(v);
                                setLocal(() {});
                              }),
                              _puffyHSlider(ctx, '3D Rotate', '${widget.customGlobalRotation3d.round()}%', widget.customGlobalRotation3d, 0, 100, const Color(0xFFFFD166), (v) {
                                widget.onCustomGlobalRotation3dChanged?.call(v);
                                setLocal(() {});
                              }),
                              _puffyHSlider(ctx, 'Pitch', '${widget.customGlobalPitch.toStringAsFixed(1)} st', widget.customGlobalPitch, -12, 12, const Color(0xFF88D8B0), (v) {
                                widget.onCustomGlobalPitchChanged?.call(v);
                                setLocal(() {});
                              }),
                              _puffyHSlider(ctx, 'Loudness', '${widget.customGlobalLoudness.round()}%', widget.customGlobalLoudness, 0, 100, const Color(0xFFF38181), (v) {
                                widget.onCustomGlobalLoudnessChanged?.call(v);
                                setLocal(() {});
                              }),
                              const SizedBox(height: 6),
                              _switchRow(Icons.flash_on_rounded, const Color(0xFFFFD166), 'Sound Boost', 'Extra clean loudness without clipping', widget.customGlobalBoost, (v) {
                                widget.onCustomGlobalBoostChanged?.call(v);
                                setLocal(() {});
                              }),
                              _switchRow(Icons.auto_fix_normal_rounded, const Color(0xFF80CBC4), 'Sound Optimize', 'Clarity & anti-mud polish', widget.customGlobalOptimize, (v) {
                                widget.onCustomGlobalOptimizeChanged?.call(v);
                                setLocal(() {});
                              }),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _puffyHSlider(
    BuildContext ctx,
    String label,
    String valueText,
    double value,
    double min,
    double max,
    Color color,
    ValueChanged<double> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(width: 78, child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(ctx).copyWith(
                trackHeight: 7,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              ),
              child: Slider(
                min: min,
                max: max,
                value: value.clamp(min, max),
                activeColor: color,
                inactiveColor: Colors.white.withValues(alpha: 0.08),
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 56,
            child: Text(valueText, textAlign: TextAlign.right, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
          ),
        ],
      ),
    );
  }

  void _openSmartSourcePage(BuildContext context) {
    String selectedProfileKey = 'src_${widget.detectedSourceType}';
    _openChildPage(
      context,
      'Smart Source Engine',
      (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cs = Theme.of(ctx).colorScheme;
          final activeProfile = widget.smartCustomProfiles[selectedProfileKey] ??
              kDefaultSmartProfiles[selectedProfileKey] ??
              kDefaultSmartProfiles['src_music']!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 48),
            children: [
              // Live Detection Banner
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _fluffyIcon(Icons.spatial_audio_off_rounded, const Color(0xFFFFB5E8), size: 30),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Live Audio Context', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                              Text(
                                'Source: ${widget.detectedSourceLabel}  •  Output: ${widget.detectedOutputLabel}',
                                style: TextStyle(fontSize: 12, color: cs.primary, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.refresh_rounded, color: cs.primary),
                          onPressed: () {
                            widget.onRefreshSmartContext?.call();
                            setLocal(() {});
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _switchRow(
                      Icons.auto_awesome_rounded,
                      const Color(0xFFFFB5E8),
                      'Enable Smart Source Engine',
                      'Automatically adapt EQ & spatial FX per source & output',
                      widget.smartEngineEnabled,
                      (v) {
                        widget.onSmartEngineEnabledChanged?.call(v);
                        setLocal(() {});
                      },
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          for (final (mode, label) in [
                            (SmartEngineMode.auto, 'Auto (Intelligent)'),
                            (SmartEngineMode.custom, 'Custom Per-Source'),
                          ])
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  widget.onSmartEngineModeChanged?.call(mode);
                                  setLocal(() {});
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  decoration: BoxDecoration(
                                    color: widget.smartEngineMode == mode ? cs.primary.withValues(alpha: 0.24) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    label,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: widget.smartEngineMode == mode ? cs.primary : SwTheme.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (widget.smartEngineMode == SmartEngineMode.auto)
                GlassSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('AUTO ENGINE ACTIVE CURVES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                      const SizedBox(height: 8),
                      Text(
                        'Melopii automatically blends the detected source profile (${widget.detectedSourceLabel}) with your output device compensation (${widget.detectedOutputLabel}) in real time.',
                        style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _badgeChip(Icons.music_note_rounded, 'Music', widget.detectedSourceType == 'music', cs),
                          _badgeChip(Icons.movie_rounded, 'Movie', widget.detectedSourceType == 'movie', cs),
                          _badgeChip(Icons.sports_esports_rounded, 'Game', widget.detectedSourceType == 'game', cs),
                          _badgeChip(Icons.podcasts_rounded, 'Podcast', widget.detectedSourceType == 'podcast', cs),
                          _badgeChip(Icons.call_rounded, 'Calls', widget.detectedSourceType == 'calls', cs),
                        ],
                      ),
                      const Divider(height: 22),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _badgeChip(Icons.earbuds_rounded, 'Airbuds / AirPods', widget.detectedOutputType == 'airbuds', cs),
                          _badgeChip(Icons.headset_rounded, 'Earphones', widget.detectedOutputType == 'earphones', cs),
                          _badgeChip(Icons.headphones_rounded, 'Headphones', widget.detectedOutputType == 'headphones', cs),
                          _badgeChip(Icons.speaker_rounded, 'Speaker', widget.detectedOutputType == 'speaker', cs),
                          _badgeChip(Icons.phone_android_rounded, 'Device Speaker', widget.detectedOutputType == 'device_speaker', cs),
                          _badgeChip(Icons.hearing_rounded, 'Earpiece', widget.detectedOutputType == 'earpiece', cs),
                        ],
                      ),
                    ],
                  ),
                )
              else
                GlassSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('SELECT SOURCE, OUTPUT OR APP TARGET', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (!kDefaultSmartProfiles.containsKey(widget.detectedDeviceId))
                            SmartProfile(
                              key: widget.detectedDeviceId,
                              label: 'This Device (${widget.detectedOutputLabel})',
                              bands: const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
                            ),
                          ...widget.smartCustomProfiles.values.where((p) => p.key.startsWith('app_')),
                          ...kDefaultSmartProfiles.values,
                        ].map((p) {
                          final sel = selectedProfileKey == p.key;
                          return GestureDetector(
                            onTap: () => setLocal(() => selectedProfileKey = p.key),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: sel ? cs.primary.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                p.key.startsWith('app_') ? 'App: ${p.label}' : p.label,
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: sel ? cs.primary : SwTheme.textSecondary),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      SubtleSpringTap(
                        onTap: () async {
                          const ch = MethodChannel('com.xpider.audiowebs/system');
                          final raw = await ch.invokeMethod<List<dynamic>>('getInstalledMediaApps');
                          if (!ctx.mounted || raw == null) return;
                          final apps = raw.map((e) => Map<String, String>.from(e as Map)).toList();
                          final picked = await showDialog<Map<String, String>>(
                            context: ctx,
                            builder: (dCtx) => AlertDialog(
                              backgroundColor: const Color(0xFF171722),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                              title: const Text('Add Custom App Target', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
                              content: SizedBox(
                                width: double.maxFinite,
                                height: 340,
                                child: ListView.builder(
                                  itemCount: apps.length,
                                  itemBuilder: (_, idx) {
                                    final a = apps[idx];
                                    return ListTile(
                                      dense: true,
                                      title: Text(a['label'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                                      subtitle: Text(a['package'] ?? '', style: const TextStyle(fontSize: 11, color: SwTheme.textMuted)),
                                      onTap: () => Navigator.pop(dCtx, a),
                                    );
                                  },
                                ),
                              ),
                            ),
                          );
                          if (picked != null) {
                            final key = 'app_${picked['package']}';
                            final prof = widget.smartCustomProfiles[key] ??
                                SmartProfile(key: key, label: picked['label'] ?? 'App', bands: const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
                            widget.onSmartCustomProfileChanged?.call(prof);
                            setLocal(() => selectedProfileKey = key);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.add_circle_outline_rounded, size: 16, color: cs.primary),
                              const SizedBox(width: 6),
                              Text('Add App Target', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text('Editing: ${activeProfile.label}', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: cs.primary)),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 145,
                        child: Row(
                          children: List.generate(10, (i) {
                            final v = activeProfile.bands[i];
                            return Expanded(
                              child: Column(
                                children: [
                                  Text(v.toStringAsFixed(0), style: const TextStyle(fontSize: 9.5, color: SwTheme.textSecondary)),
                                  Expanded(
                                    child: RotatedBox(
                                      quarterTurns: 3,
                                      child: SliderTheme(
                                        data: SliderTheme.of(ctx).copyWith(
                                          trackHeight: 6,
                                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                        ),
                                        child: Slider(
                                          min: -15,
                                          max: 15,
                                          value: v,
                                          activeColor: cs.primary,
                                          inactiveColor: Colors.white.withValues(alpha: 0.08),
                                          onChanged: (nv) {
                                            final nextBands = List<double>.from(activeProfile.bands)..[i] = nv;
                                            widget.onSmartCustomProfileChanged?.call(activeProfile.copyWith(bands: nextBands));
                                            setLocal(() {});
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                  Text(kEqBandLabels[i], style: const TextStyle(fontSize: 9, color: SwTheme.textMuted)),
                                ],
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _puffyHSlider(ctx, 'Bass', '${activeProfile.bass.round()}%', activeProfile.bass, 0, 100, const Color(0xFF7CE8FF), (v) {
                        widget.onSmartCustomProfileChanged?.call(activeProfile.copyWith(bass: v));
                        setLocal(() {});
                      }),
                      _puffyHSlider(ctx, 'Treble', '${activeProfile.treble.round()}%', activeProfile.treble, 0, 100, const Color(0xFFFFB5E8), (v) {
                        widget.onSmartCustomProfileChanged?.call(activeProfile.copyWith(treble: v));
                        setLocal(() {});
                      }),
                      _puffyHSlider(ctx, 'Virtualize', '${activeProfile.virtualize.round()}%', activeProfile.virtualize, 0, 100, const Color(0xFFA0E7E5), (v) {
                        widget.onSmartCustomProfileChanged?.call(activeProfile.copyWith(virtualize: v));
                        setLocal(() {});
                      }),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _badgeChip(IconData icon, String label, bool active, ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active ? cs.primary.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: active ? Border.all(color: cs.primary.withValues(alpha: 0.6)) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: active ? cs.primary : SwTheme.textMuted),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: active ? cs.primary : SwTheme.textSecondary)),
        ],
      ),
    );
  }
}

class _SettingsSubPage extends StatelessWidget {
  final String title;
  final Widget Function(BuildContext ctx) bodyBuilder;

  const _SettingsSubPage({required this.title, required this.bodyBuilder});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: SwTheme.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: cs.primary, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.5),
            radius: 1.2,
            colors: [cs.primary.withValues(alpha: 0.10), SwTheme.canvas],
          ),
        ),
        child: bodyBuilder(context),
      ),
    );
  }
}
