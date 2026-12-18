import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/languages_regions.dart';
import '../data/presets.dart';
import '../engine/art_cache.dart';
import '../engine/melopii_ai.dart';
import '../engine/player_state.dart';
import '../theme/melopii_theme.dart';
import '../widgets/lyrics_sheet.dart';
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
  final String languageCode;
  final String regionCode;
  final String appIconVariant;
  final ValueChanged<String>? onLanguageChanged;
  final ValueChanged<String>? onRegionChanged;
  final ValueChanged<String>? onAppIconVariantChanged;
  final VoidCallback? onOpenAi;
  final double albumCornerRadius;
  final SeekbarStyle seekbarStyle;
  final AlbumArtStyle albumArtStyle;
  final bool showSeekButtons;
  final String playerControlStyle;
  final ValueChanged<bool>? onShowSeekButtonsChanged;
  final ValueChanged<String>? onPlayerControlStyleChanged;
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
  final MelopiiThemeStyle themeStyle;
  final ValueChanged<MelopiiThemeStyle>? onThemeStyleChanged;
  final PlayerTelemetry? telemetry;
  final ValueChanged<double>? onAlbumCornerRadiusChanged;
  final bool notificationsEnabled;
  final ValueChanged<bool>? onNotificationsEnabledChanged;
  final bool picksNotificationsEnabled;
  final ValueChanged<bool>? onPicksNotificationsChanged;
  final VoidCallback? onTriggerPickNotification;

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
    this.languageCode = 'en',
    this.regionCode = 'GLOBAL',
    this.appIconVariant = 'auto',
    this.onLanguageChanged,
    this.onRegionChanged,
    this.onAppIconVariantChanged,
    this.onOpenAi,
    required this.albumCornerRadius,
    this.seekbarStyle = SeekbarStyle.ecg,
    this.albumArtStyle = AlbumArtStyle.animeFrame,
    this.showSeekButtons = false,
    this.playerControlStyle = 'fluffy',
    this.onShowSeekButtonsChanged,
    this.onPlayerControlStyleChanged,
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
    this.themeStyle = MelopiiThemeStyle.piiPii,
    this.onThemeStyleChanged,
    this.telemetry,
    this.onAlbumCornerRadiusChanged,
    this.notificationsEnabled = true,
    this.onNotificationsEnabledChanged,
    this.picksNotificationsEnabled = true,
    this.onPicksNotificationsChanged,
    this.onTriggerPickNotification,
  });

  @override
  State<SettingsTab> createState() => SettingsTabState();
}

class SettingsTabState extends State<SettingsTab> {
  void openWidgetStudio() => _openWidgetStudioPage(context);

  void _openChildPage(BuildContext context, String title, Widget Function(BuildContext ctx) bodyBuilder) {
    HapticFeedback.selectionClick();
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => _SettingsSubPage(title: title, bodyBuilder: bodyBuilder),
      ),
    );
  }

  Widget _sectionLabel(String text, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.15,
            color: cs.primary.withValues(alpha: 0.90),
          ),
        ),
      ),
    );
  }

  /// Large fluffy cute icon with NO container box.
  Widget _fluffyIcon(IconData icon, Color color, {double size = 32}) {
    return Icon(
      icon,
      size: size,
      color: color,
      shadows: [Shadow(color: color.withValues(alpha: 0.34), blurRadius: 10)],
    );
  }

  static const Color _readableSubColor = Color(0xFFC4C2D6);

  Widget _catTile(
    BuildContext context, {
    required IconData icon,
    required Color tint,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SubtleSpringTap(
        scaleDown: 0.97,
        onTap: onTap,
        child: GlassSurface(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          radius: 24,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _fluffyIcon(icon, tint, size: 36),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.2, height: 1.24, color: _readableSubColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded, size: 24, color: _readableSubColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _switchRow(IconData icon, Color tint, String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _fluffyIcon(icon, tint, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.0, height: 1.22, color: _readableSubColor)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(value: value, activeThumbColor: tint, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _actionRow(IconData icon, Color tint, String title, String subtitle, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _fluffyIcon(icon, tint, size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.0, height: 1.22, color: _readableSubColor)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, size: 22, color: _readableSubColor),
          ],
        ),
      ),
    );
  }

  Widget _fluffyCapsule({
    required String label,
    required bool selected,
    required ColorScheme cs,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? cs.primary.withValues(alpha: 0.26) : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(22),
          boxShadow: selected
              ? [BoxShadow(color: cs.primary.withValues(alpha: 0.24), blurRadius: 12)]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: selected ? cs.primary : _readableSubColor),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? cs.primary : SwTheme.textPrimary,
              ),
            ),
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
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 185),
        children: [
          Row(
            children: [
              Text(
                MelopiiL10n.label(widget.languageCode, 'settings'),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  shadows: [Shadow(color: cs.primary.withValues(alpha: 0.25), blurRadius: 14)],
                ),
              ),
              const Spacer(),
              Text(
                widget.outputDevice,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: cs.primary,
                  shadows: [Shadow(color: cs.primary.withValues(alpha: 0.28), blurRadius: 10)],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 0. Melopii Hybrid AI Agent Config & History
          _catTile(
            context,
            icon: Icons.pets_rounded,
            tint: const Color(0xFFFF8FAB),
            title: 'Pii-Pii AI Agent',
            subtitle: 'Offline DJ, Groq Fallback, Chat History, Sound Search',
            onTap: () => _openAiSettingsPage(context),
          ),

          // 2. Smart Audio (Dolby Atmos-like Source + Output Auto/Custom)
          _catTile(
            context,
            icon: Icons.surround_sound_rounded,
            tint: const Color(0xFFFFB5E8),
            title: 'Smart Audio',
            subtitle: widget.smartEngineEnabled
                ? '${widget.smartEngineMode == SmartEngineMode.auto ? "Auto" : "Custom"}, ${widget.detectedSourceLabel} to ${widget.detectedOutputLabel}'
                : 'Adaptive source & output audio intelligence',
            onTap: () => _openSmartSourcePage(context),
          ),

          // 1. Device FX (Call Booster, Ringtone Booster, 3-Mode Global Media FX)
          _catTile(
            context,
            icon: Icons.speaker_group_rounded,
            tint: const Color(0xFF7CE8FF),
            title: 'Device FX',
            subtitle: 'Call & Ringtone Boost, All Media: $fxModeLabel',
            onTap: () => _openDeviceFxPage(context),
          ),

          // 3. Audio & Output (Poweramp Audio Engine)
          _catTile(
            context,
            icon: Icons.graphic_eq_rounded,
            tint: cs.primary,
            title: 'Audio & Output',
            subtitle: 'Oboe Float, ${widget.bufferSizeMs}ms, ${widget.resamplerQuality}, Crossfade ${widget.crossfadeMs}ms',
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
                                runSpacing: 6,
                                children: ['Linear', 'SoX High', 'SoX Ultra'].map((q) {
                                  return _fluffyCapsule(
                                    label: q,
                                    selected: widget.resamplerQuality == q,
                                    cs: cs,
                                    onTap: () {
                                      widget.onResamplerQualityChanged?.call(q);
                                      setLocal(() {});
                                    },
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

          // 4. Look & Feel (Grid Selector Redesign)
          _catTile(
            context,
            icon: Icons.palette_rounded,
            tint: const Color(0xFFFFA6C9),
            title: 'Look & Feel',
            subtitle: 'Noir & Accent Colors, Seekbar, Album Art, App Icon',
            onTap: () => _openLookAndFeelPage(context),
          ),

          // 4b. Home Widgets Studio (Liquid Glass, Frost Glass, Material You • 4x1, 4x2, 2x2)
          _catTile(
            context,
            icon: Icons.widgets_rounded,
            tint: const Color(0xFF9BF6FF),
            title: 'Home Widgets',
            subtitle: 'Liquid Glass, Frost Glass, Material You (4x1, 4x2, 2x2)',
            onTap: () => _openWidgetStudioPage(context),
          ),

          // 5. Visualizers
          _catTile(
            context,
            icon: Icons.blur_on_rounded,
            tint: const Color(0xFFB39DDB),
            title: 'Visualizers',
            subtitle: '${widget.visEnabled ? widget.activeVisName : "Off"}, ${widget.visPresetCount} presets',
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
                            runSpacing: 8,
                            children: VisMode.values.map((m) {
                              return _fluffyCapsule(
                                label: switch (m) {
                                  VisMode.withAlbumArt => 'With Album Art',
                                  VisMode.overshadow => 'Overshadow',
                                  VisMode.fullScreen => 'Full Screen',
                                },
                                selected: widget.visMode == m,
                                cs: cs,
                                onTap: () {
                                  widget.onVisModeChanged(m);
                                  setLocal(() {});
                                },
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
            subtitle: '${widget.libraryCount} tracks, ${widget.allFolders.length} folders',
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
            subtitle: 'Audio routing, auto-resume & hardware button configs',
            onTap: () {
              String singleTap = 'Play / Pause';
              String doubleTap = 'Next Track';
              String tripleTap = 'Previous Track';
              String longPress = 'Pii-Pii AI';
              bool pauseOnDisconnect = true;
              bool btAbsVol = true;

              void syncHeadsetCfg() {
                const MethodChannel('com.nholm.melopii/system').invokeMethod('setHeadsetButtonConfig', {
                  'singleTap': singleTap,
                  'doubleTap': doubleTap,
                  'tripleTap': tripleTap,
                  'longPress': longPress,
                  'pauseOnDisconnect': pauseOnDisconnect,
                  'btAbsVol': btAbsVol,
                });
              }

              _openChildPage(
                context,
                'Headset / Bluetooth',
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
                              Text('HEADSET & BLUETOOTH AUDIO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                              const SizedBox(height: 6),
                              _switchRow(Icons.headset_rounded, const Color(0xFF90CAF9), 'Resume on Wired Headset', 'Start playback when earphones plug in', widget.resumeOnHeadset, (v) {
                                widget.onResumeHeadsetChanged(v);
                                setLocal(() {});
                              }),
                              _switchRow(Icons.bluetooth_connected_rounded, const Color(0xFF80CBC4), 'Resume on Bluetooth', 'Auto-resume when A2DP/BLE connects', widget.resumeOnBluetooth, (v) {
                                widget.onResumeBluetoothChanged(v);
                                setLocal(() {});
                              }),
                              _switchRow(Icons.volume_off_rounded, const Color(0xFFFF8FAB), 'Pause on Disconnect', 'Stop audio immediately when headset unplugs', pauseOnDisconnect, (v) {
                                setLocal(() => pauseOnDisconnect = v);
                                syncHeadsetCfg();
                              }),
                              _switchRow(Icons.bluetooth_searching_rounded, const Color(0xFFB39DDB), 'Bluetooth Absolute Volume', 'Sync hardware volume steps with EQ Volume knob', btAbsVol, (v) {
                                setLocal(() => btAbsVol = v);
                                syncHeadsetCfg();
                              }),
                              _switchRow(Icons.gamepad_rounded, const Color(0xFFFFD166), 'Strict Media Button Priority', 'Keep headset double/triple tap focus', widget.strictMediaKeys, (v) {
                                widget.onStrictMediaKeysChanged(v);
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
                              Text('BUTTON CONTROLS & CONFIGS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                              const SizedBox(height: 10),
                              const Text('Single Tap', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final opt in ['Play / Pause', 'Next Track', 'Mute'])
                                    _fluffyCapsule(
                                      label: opt,
                                      selected: singleTap == opt,
                                      cs: cs,
                                      onTap: () {
                                        setLocal(() => singleTap = opt);
                                        syncHeadsetCfg();
                                      },
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const Text('Double Tap', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final opt in ['Next Track', 'Skip +10s', 'Seek +30s', 'Like Track'])
                                    _fluffyCapsule(
                                      label: opt,
                                      selected: doubleTap == opt,
                                      cs: cs,
                                      onTap: () {
                                        setLocal(() => doubleTap = opt);
                                        syncHeadsetCfg();
                                      },
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const Text('Triple Tap', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final opt in ['Previous Track', 'Skip -10s', 'Shuffle Queue'])
                                    _fluffyCapsule(
                                      label: opt,
                                      selected: tripleTap == opt,
                                      cs: cs,
                                      onTap: () {
                                        setLocal(() => tripleTap = opt);
                                        syncHeadsetCfg();
                                      },
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const Text('Long Press', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final opt in ['Pii-Pii AI', 'Toggle EQ', 'System Assistant'])
                                    _fluffyCapsule(
                                      label: opt,
                                      selected: longPress == opt,
                                      cs: cs,
                                      onTap: () {
                                        setLocal(() => longPress = opt);
                                        syncHeadsetCfg();
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              );
            },
          ),

          _sectionLabel('SYSTEM & ABOUT', cs),

          // 7b. Language & Region (105+ Languages + Auto-Detected Online Region)
          _catTile(
            context,
            icon: Icons.language_rounded,
            tint: const Color(0xFF72EFDD),
            title: 'Language & Region',
            subtitle: '${kMelopiiLanguages.firstWhere((l) => l.code == widget.languageCode, orElse: () => kMelopiiLanguages.first).nativeName}, ${kMelopiiRegions.firstWhere((r) => r.code == widget.regionCode, orElse: () => kMelopiiRegions.last).name}',
            onTap: () => _openLanguageRegionPage(context),
          ),

          // 7c. Permissions, Notifications & Background
          _catTile(
            context,
            icon: Icons.notifications_active_rounded,
            tint: const Color(0xFF80ED99),
            title: 'Notifications & Background',
            subtitle: 'Playback notification, Daily picks, Battery, Permissions',
            onTap: () => _openPermissionsPage(context),
          ),

          // 8. Timer, Reset & About
          _catTile(
            context,
            icon: Icons.bedtime_rounded,
            tint: const Color(0xFFFFD54F),
            title: 'Sleep Timer & About',
            subtitle: widget.sleepMinutesRemaining != null ? '${widget.sleepMinutesRemaining} min remaining' : 'v0.2.10-beta-nholm, Reset defaults',
            onTap: () => _openChildPage(
              context,
              'Sleep Timer & About',
              (ctx) {
                final cs = Theme.of(ctx).colorScheme;
                Widget infoLine(String label, String value) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 118,
                          child: Text(
                            label,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: SwTheme.textMuted),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            value,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: cs.onSurface, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 48),
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.bedtime_rounded, color: cs.primary),
                      title: const Text('Sleep Timer', style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        widget.sleepMinutesRemaining != null ? '${widget.sleepMinutesRemaining} min remaining' : 'Fade out & pause automatically',
                        style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        widget.onOpenSleepTimer();
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.restore_rounded, color: cs.onSurfaceVariant),
                      title: const Text('Reset All Settings', style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: const Text('Restore factory EQ, FX & UI defaults', style: TextStyle(fontSize: 12.5, color: SwTheme.textSecondary)),
                      onTap: () {
                        widget.onResetDefaults();
                        Navigator.pop(ctx);
                      },
                    ),
                    const Divider(height: 32, color: Colors.white12),
                    Row(
                      children: [
                        Image.asset(
                          'assets/ic_tile_melopii.png',
                          width: 42,
                          height: 42,
                          color: cs.onSurface,
                          colorBlendMode: BlendMode.srcIn,
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Melopii',
                              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: cs.onSurface),
                            ),
                            Text(
                              'v0.2.10-beta-nholm',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.primary),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'PROJECT DETAILS',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: cs.primary),
                    ),
                    const SizedBox(height: 8),
                    infoLine('Project', 'Melopii — Part of Project Xpider'),
                    infoLine('Ecosystem', 'Project Xpider Open Mobile & Audio Suite'),
                    infoLine('Audio Core', 'Rust Symphonia Decoder + Oboe 40ms Low-Latency Output'),
                    infoLine('DSP Engine', '64-bit Biquad Parametric EQ, 3D Spatial & Smart Source'),
                    infoLine('Online Engine', 'Multi-Source Hybrid Streamer & Local MediaStore Sync'),
                    const Divider(height: 30, color: Colors.white12),
                    Text(
                      'DEVELOPER',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: cs.primary),
                    ),
                    const SizedBox(height: 8),
                    infoLine('Maintainer', 'Noirholm (@noirholm)'),
                    infoLine('Repository', 'github.com/noirholm/Melopii'),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        InkWell(
                          onTap: () => const MethodChannel('com.nholm.melopii/system').invokeMethod('openUrl', {'url': 'https://t.me/noirholm'}),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.telegram, size: 22, color: cs.onSurface),
                                const SizedBox(width: 8),
                                Text('Telegram', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: cs.onSurface)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 24),
                        InkWell(
                          onTap: () => const MethodChannel('com.nholm.melopii/system').invokeMethod('openUrl', {'url': 'https://github.com/noirholm'}),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CustomPaint(
                                  size: const Size(20, 20),
                                  painter: _GitHubMarkPainter(color: cs.onSurface),
                                ),
                                const SizedBox(width: 8),
                                Text('GitHub', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: cs.onSurface)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _openWidgetStudioPage(BuildContext context) {
    String previewRatio = '4x2';
    String artStyle = 'rounded'; // 'rounded', 'disc', 'circle', 'square'
    String artPosition = 'left'; // 'left', 'right'
    String artSize = 'medium'; // 'small', 'medium', 'large'
    String controlStyle = 'fluffy'; // 'fluffy', 'studio', 'minimal'
    String controlSize = 'medium'; // 'small', 'medium', 'large'
    bool showPrevNext = true;
    String titleSize = 'medium'; // 'small', 'medium', 'large'
    String titleStyle = 'bold'; // 'bold', 'rounded', 'soft'
    bool showArtist = true;
    bool showAlbum = false;
    String seekbarStyle = 'wave'; // 'wave', 'pill', 'line', 'bars'
    String seekbarSize = 'medium'; // 'thin', 'medium', 'thick'

    _openChildPage(
      context,
      'Home Widgets Studio',
      (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cs = Theme.of(ctx).colorScheme;
          final wStyle = widget.widgetStyle;
          final wRad = widget.widgetCornerRadius;
          final wOp = widget.widgetOpacity;

          // HyperOS-grade Liquid Glass, Satin Frost Glass & Material You
          BoxDecoration previewDeco() {
            if (wStyle == 'liquid') {
              return BoxDecoration(
                borderRadius: BorderRadius.circular(wRad),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: (0.34 * wOp).clamp(0.10, 0.50)),
                    cs.primary.withValues(alpha: (0.24 * wOp).clamp(0.08, 0.42)),
                    cs.secondary.withValues(alpha: (0.20 * wOp).clamp(0.06, 0.36)),
                    Colors.white.withValues(alpha: (0.14 * wOp).clamp(0.04, 0.28)),
                  ],
                  stops: const [0.0, 0.36, 0.72, 1.0],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.56),
                  width: 1.35,
                ),
                boxShadow: [
                  BoxShadow(color: cs.primary.withValues(alpha: 0.26), blurRadius: 24, offset: const Offset(0, 8)),
                  BoxShadow(color: Colors.white.withValues(alpha: 0.14), blurRadius: 10, spreadRadius: -2),
                ],
              );
            } else if (wStyle == 'material_you') {
              return BoxDecoration(
                borderRadius: BorderRadius.circular(wRad),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(cs.primary.withValues(alpha: 0.42), const Color(0xFF1D1B2A)).withValues(alpha: wOp),
                    Color.alphaBlend(cs.secondary.withValues(alpha: 0.30), const Color(0xFF12121B)).withValues(alpha: wOp),
                  ],
                ),
                border: Border.all(color: cs.primary.withValues(alpha: 0.42), width: 1.1),
                boxShadow: [
                  BoxShadow(color: cs.primary.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6)),
                ],
              );
            }
            return BoxDecoration(
              borderRadius: BorderRadius.circular(wRad),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFF202030).withValues(alpha: (0.86 * wOp).clamp(0.28, 0.96)),
                  const Color(0xFF141420).withValues(alpha: (0.90 * wOp).clamp(0.32, 0.98)),
                ],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.20), width: 1.0),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.32), blurRadius: 18, offset: const Offset(0, 6)),
              ],
            );
          }

          final artDim = switch (artSize) {
            'small' => previewRatio == '4x1' ? 38.0 : 52.0,
            'large' => previewRatio == '4x1' ? 50.0 : 76.0,
            _ => previewRatio == '4x1' ? 44.0 : 64.0,
          };
          final artRad = switch (artStyle) {
            'disc' || 'circle' => artDim / 2,
            'square' => 6.0,
            _ => 16.0,
          };
          final ctrlScale = switch (controlSize) {
            'small' => 0.85,
            'large' => 1.16,
            _ => 1.0,
          };
          final tSize = switch (titleSize) {
            'small' => 13.0,
            'large' => 17.0,
            _ => 15.0,
          };
          final tWeight = switch (titleStyle) {
            'soft' => FontWeight.w600,
            'rounded' => FontWeight.w800,
            _ => FontWeight.w700,
          };
          final barH = switch (seekbarSize) {
            'thin' => 2.5,
            'thick' => 6.0,
            _ => 4.0,
          };

          Widget artWidget() {
            return Container(
              width: artDim,
              height: artDim,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(artRad),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [cs.primary, cs.secondary],
                ),
                boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.30), blurRadius: 12)],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(artStyle == 'disc' ? Icons.album_rounded : Icons.music_note_rounded, color: Colors.white, size: artDim * 0.48),
                  if (artStyle == 'disc')
                    Container(
                      width: artDim * 0.22,
                      height: artDim * 0.22,
                      decoration: const BoxDecoration(color: Color(0xFF141420), shape: BoxShape.circle),
                    ),
                ],
              ),
            );
          }

          Widget controlsWidget() {
            final playBtnSize = 28.0 * ctrlScale;
            final skipSize = 22.0 * ctrlScale;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showPrevNext && (previewRatio == '4x2' || previewRatio == '2x2' || controlStyle == 'studio'))
                  Icon(Icons.skip_previous_rounded, size: skipSize, color: Colors.white),
                if (controlStyle == 'studio') ...[
                  const SizedBox(width: 4),
                  Icon(Icons.replay_10_rounded, size: skipSize * 0.9, color: _readableSubColor),
                ],
                SizedBox(width: 6 * ctrlScale),
                Container(
                  padding: EdgeInsets.all(controlStyle == 'fluffy' ? 6 : 2),
                  decoration: controlStyle == 'fluffy'
                      ? BoxDecoration(color: cs.primary.withValues(alpha: 0.24), shape: BoxShape.circle)
                      : null,
                  child: Icon(Icons.pause_rounded, size: playBtnSize, color: controlStyle == 'minimal' ? Colors.white : cs.primary),
                ),
                SizedBox(width: 6 * ctrlScale),
                if (controlStyle == 'studio') ...[
                  Icon(Icons.forward_10_rounded, size: skipSize * 0.9, color: _readableSubColor),
                  const SizedBox(width: 4),
                ],
                if (showPrevNext)
                  Icon(Icons.skip_next_rounded, size: skipSize, color: Colors.white),
              ],
            );
          }

          Widget seekbarWidget() {
            if (seekbarStyle == 'bars' || seekbarStyle == 'wave') {
              return Row(
                children: List.generate(22, (i) {
                  final active = i < 11;
                  final h = seekbarStyle == 'bars' ? (4.0 + (i % 4) * 2.5) : (barH + (i % 3) * 1.8);
                  return Expanded(
                    child: Container(
                      height: h,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: active ? cs.primary : Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  );
                }),
              );
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(seekbarStyle == 'pill' ? 12 : 3),
              child: LinearProgressIndicator(
                value: 0.48,
                minHeight: barH,
                color: cs.primary,
                backgroundColor: Colors.white.withValues(alpha: 0.16),
              ),
            );
          }

          void syncWidgetNative() {
            const MethodChannel('com.nholm.melopii/system').invokeMethod('updateWidgets', {
              'style': wStyle,
              'cornerRadius': wRad,
              'opacity': wOp,
              'showArt': widget.widgetShowArt,
              'showProgress': widget.widgetShowProgress,
              'showControls': widget.widgetShowControls,
              'accentArgb': cs.primary.toARGB32(),
              'artStyle': artStyle,
              'titleSize': titleSize,
              'showArtist': showArtist,
              'showPrevNext': showPrevNext,
            });
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 48),
            children: [
              // Live Interactive Preview (Main-Player Aesthetic)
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
                            child: _fluffyCapsule(
                              label: r,
                              selected: previewRatio == r,
                              cs: cs,
                              onTap: () => setLocal(() => previewRatio = r),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(wRad),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: wStyle == 'liquid' ? 24 : 14, sigmaY: wStyle == 'liquid' ? 24 : 14),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutQuart,
                            width: previewRatio == '2x2' ? 185 : double.infinity,
                            height: previewRatio == '4x1' ? 78 : (previewRatio == '2x2' ? 185 : 148),
                            padding: const EdgeInsets.all(14),
                            decoration: previewDeco(),
                            child: previewRatio == '2x2'
                                ? Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (widget.widgetShowArt) artWidget(),
                                      const SizedBox(height: 8),
                                      Text('Midnight City', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: tSize, fontWeight: tWeight)),
                                      if (showArtist)
                                        const Text('Melopii Audio', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: _readableSubColor)),
                                      if (showAlbum)
                                        Text('Project Xpider OST', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: cs.primary)),
                                      const SizedBox(height: 6),
                                      if (widget.widgetShowControls) controlsWidget(),
                                    ],
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Row(
                                        children: [
                                          if (widget.widgetShowArt && artPosition == 'left') ...[
                                            artWidget(),
                                            const SizedBox(width: 12),
                                          ],
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text('Midnight City', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: tSize, fontWeight: tWeight)),
                                                if (showArtist)
                                                  const Text('Melopii Audio', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: _readableSubColor)),
                                                if (showAlbum && previewRatio == '4x2')
                                                  Text('Project Xpider OST', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: cs.primary)),
                                              ],
                                            ),
                                          ),
                                          if (widget.widgetShowControls) controlsWidget(),
                                          if (widget.widgetShowArt && artPosition == 'right') ...[
                                            const SizedBox(width: 12),
                                            artWidget(),
                                          ],
                                        ],
                                      ),
                                      if (previewRatio == '4x2' && widget.widgetShowProgress) ...[
                                        const SizedBox(height: 12),
                                        seekbarWidget(),
                                      ],
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 1. Glass & Material Style
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('GLASS & SURFACE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (id, label, ic) in [
                          ('liquid', 'Liquid Glass', Icons.water_drop_rounded),
                          ('frost', 'Frost Glass', Icons.ac_unit_rounded),
                          ('material_you', 'Material You', Icons.palette_rounded),
                        ])
                          _fluffyCapsule(
                            label: label,
                            icon: ic,
                            selected: wStyle == id,
                            cs: cs,
                            onTap: () {
                              widget.onWidgetConfigChanged?.call(style: id);
                              syncWidgetNative();
                              setLocal(() {});
                            },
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
                        syncWidgetNative();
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
                        syncWidgetNative();
                        setLocal(() {});
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. Album Art Customization
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ALBUM ART', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    _switchRow(Icons.image_rounded, const Color(0xFFFFB5E8), 'Show Album Art', 'Display track cover inside widget', widget.widgetShowArt, (v) {
                      widget.onWidgetConfigChanged?.call(showArt: v);
                      syncWidgetNative();
                      setLocal(() {});
                    }),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (k, l) in [('rounded', 'Rounded'), ('disc', 'Vinyl Disc'), ('circle', 'Circle'), ('square', 'Square')])
                          _fluffyCapsule(
                            label: l,
                            selected: artStyle == k,
                            cs: cs,
                            onTap: () {
                              setLocal(() => artStyle = k);
                              syncWidgetNative();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (k, l) in [('left', 'Art Left'), ('right', 'Art Right')])
                          _fluffyCapsule(label: l, selected: artPosition == k, cs: cs, onTap: () => setLocal(() => artPosition = k)),
                        for (final (k, l) in [('small', 'Small Art'), ('medium', 'Medium Art'), ('large', 'Large Art')])
                          _fluffyCapsule(label: l, selected: artSize == k, cs: cs, onTap: () => setLocal(() => artSize = k)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. Title & Metadata Display
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TITLE & METADATA', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (k, l) in [('small', 'Small Text'), ('medium', 'Medium Text'), ('large', 'Large Text')])
                          _fluffyCapsule(
                            label: l,
                            selected: titleSize == k,
                            cs: cs,
                            onTap: () {
                              setLocal(() => titleSize = k);
                              syncWidgetNative();
                            },
                          ),
                        for (final (k, l) in [('bold', 'Bold'), ('rounded', 'Fluffy'), ('soft', 'Soft')])
                          _fluffyCapsule(label: l, selected: titleStyle == k, cs: cs, onTap: () => setLocal(() => titleStyle = k)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _switchRow(Icons.person_rounded, const Color(0xFF90CAF9), 'Show Artist Name', 'Display performer under track title', showArtist, (v) {
                      setLocal(() => showArtist = v);
                      syncWidgetNative();
                    }),
                    _switchRow(Icons.album_rounded, const Color(0xFFB39DDB), 'Show Album Name', 'Display album title on 4x2 & 2x2 widgets', showAlbum, (v) {
                      setLocal(() => showAlbum = v);
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 4. Player Controls & Seekbar
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CONTROLS & SEEKBAR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    _switchRow(Icons.play_circle_filled_rounded, const Color(0xFF88D8B0), 'Show Controls', 'Display playback action buttons', widget.widgetShowControls, (v) {
                      widget.onWidgetConfigChanged?.call(showControls: v);
                      syncWidgetNative();
                      setLocal(() {});
                    }),
                    _switchRow(Icons.skip_next_rounded, const Color(0xFFFFD166), 'Show Prev / Next Buttons', 'Include track skip controls beside play/pause', showPrevNext, (v) {
                      setLocal(() => showPrevNext = v);
                      syncWidgetNative();
                    }),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (k, l) in [('fluffy', 'Fluffy'), ('studio', 'Studio'), ('minimal', 'Minimal')])
                          _fluffyCapsule(label: l, selected: controlStyle == k, cs: cs, onTap: () => setLocal(() => controlStyle = k)),
                        for (final (k, l) in [('small', 'Compact'), ('medium', 'Regular'), ('large', 'Large')])
                          _fluffyCapsule(label: l, selected: controlSize == k, cs: cs, onTap: () => setLocal(() => controlSize = k)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _switchRow(Icons.linear_scale_rounded, const Color(0xFF7CE8FF), 'Show Seekbar', 'Display playback progress inside widget', widget.widgetShowProgress, (v) {
                      widget.onWidgetConfigChanged?.call(showProgress: v);
                      syncWidgetNative();
                      setLocal(() {});
                    }),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (k, l) in [('wave', 'Soundwave'), ('pill', 'Pill'), ('line', 'Line'), ('bars', 'Bars')])
                          _fluffyCapsule(label: l, selected: seekbarStyle == k, cs: cs, onTap: () => setLocal(() => seekbarStyle = k)),
                        for (final (k, l) in [('thin', 'Thin'), ('medium', 'Medium'), ('thick', 'Thick')])
                          _fluffyCapsule(label: l, selected: seekbarSize == k, cs: cs, onTap: () => setLocal(() => seekbarSize = k)),
                      ],
                    ),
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
      'Smart Audio',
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
                                'Source: ${widget.detectedSourceLabel}, Output: ${widget.detectedOutputLabel}',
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
                      Icons.surround_sound_rounded,
                      const Color(0xFFFFB5E8),
                      'Enable Smart Audio',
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
                          const ch = MethodChannel('com.nholm.melopii/system');
                          final raw = await ch.invokeMethod<List<dynamic>>('getInstalledMediaApps');
                          if (!ctx.mounted || raw == null) return;
                          final apps = raw.map((e) => Map<String, String>.from(e as Map)).toList();
                          final picked = await showIosSpringDialog<Map<String, String>>(
                            context: ctx,
                            builder: (dCtx) => Dialog(
                              backgroundColor: Colors.transparent,
                              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(28),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                                  child: Container(
                                    padding: const EdgeInsets.all(20),
                                    color: const Color(0xD8151520),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            _fluffyIcon(Icons.apps_rounded, cs.primary, size: 30),
                                            const SizedBox(width: 12),
                                            const Expanded(
                                              child: Text(
                                                'Add App Target',
                                                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        SizedBox(
                                          width: double.maxFinite,
                                          height: 340,
                                          child: ListView.builder(
                                            itemCount: apps.length,
                                            itemBuilder: (_, idx) {
                                              final a = apps[idx];
                                              return SubtleSpringTap(
                                                onTap: () => Navigator.pop(dCtx, a),
                                                child: Container(
                                                  margin: const EdgeInsets.only(bottom: 6),
                                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white.withValues(alpha: 0.06),
                                                    borderRadius: BorderRadius.circular(16),
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(a['label'] ?? '', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                                                      Text(a['package'] ?? '', style: const TextStyle(fontSize: 11.5, color: SwTheme.textMuted)),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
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

  void _openLanguageRegionPage(BuildContext context) {
    final searchCtrl = TextEditingController();
    String q = '';
    bool regionExpanded = false;
    String curLang = widget.languageCode;
    String curReg = widget.regionCode;
    _openChildPage(
      context,
      'Language & Region',
      (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cs = Theme.of(ctx).colorScheme;
          final curRegion = kMelopiiRegions.firstWhere(
            (r) => r.code == curReg,
            orElse: () => kMelopiiRegions.last,
          );
          final filteredLangs = q.isEmpty
              ? kMelopiiLanguages
              : kMelopiiLanguages.where((l) {
                  final ql = q.toLowerCase();
                  return l.nativeName.toLowerCase().contains(ql) ||
                      l.englishName.toLowerCase().contains(ql) ||
                      l.code.toLowerCase().contains(ql);
                }).toList();

          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GlassSurface(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setLocal(() => regionExpanded = !regionExpanded);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              _fluffyIcon(Icons.public_rounded, cs.primary, size: 28),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Online Feed Region', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                    Text('${curRegion.name}, ${curRegion.badge}', style: const TextStyle(fontSize: 11.2, color: _readableSubColor)),
                                  ],
                                ),
                              ),
                              Icon(
                                regionExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                                color: cs.primary,
                                size: 24,
                              ),
                            ],
                          ),
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        child: regionExpanded
                            ? Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text('CHOOSE REGION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                                        const Spacer(),
                                        _fluffyCapsule(
                                          label: 'Auto Detect',
                                          icon: Icons.my_location_rounded,
                                          selected: false,
                                          cs: cs,
                                          onTap: () {
                                            final autoCode = resolveAutoRegion(WidgetsBinding.instance.platformDispatcher.locale.countryCode);
                                            curReg = autoCode;
                                            widget.onRegionChanged?.call(autoCode);
                                            setLocal(() => regionExpanded = false);
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(maxHeight: 220),
                                      child: ListView.builder(
                                        shrinkWrap: true,
                                        itemCount: kMelopiiRegions.length,
                                        itemBuilder: (_, ri) {
                                          final r = kMelopiiRegions[ri];
                                          final sel = curReg == r.code;
                                          return InkWell(
                                            borderRadius: BorderRadius.circular(14),
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              curReg = r.code;
                                              widget.onRegionChanged?.call(r.code);
                                              setLocal(() => regionExpanded = false);
                                            },
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                              decoration: BoxDecoration(
                                                color: sel ? cs.primary.withValues(alpha: 0.20) : Colors.transparent,
                                                borderRadius: BorderRadius.circular(14),
                                              ),
                                              child: Row(
                                                children: [
                                                  Expanded(child: Text('${r.name} (${r.code})', style: TextStyle(fontSize: 13.5, fontWeight: sel ? FontWeight.w700 : FontWeight.w500))),
                                                  if (sel) Icon(Icons.check_circle_rounded, color: cs.primary, size: 18),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: GlassSurface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('APP LANGUAGE (${kMelopiiLanguages.length} LANGUAGES)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                        const SizedBox(height: 10),
                        TextField(
                          controller: searchCtrl,
                          onChanged: (v) => setLocal(() => q = v.trim()),
                          decoration: InputDecoration(
                            hintText: 'Search Bengali, Japanese, Korean, Hindi, French...',
                            hintStyle: const TextStyle(fontSize: 13, color: _readableSubColor),
                            prefixIcon: Icon(Icons.search_rounded, size: 20, color: cs.primary),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.08),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
                            contentPadding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: ListView.builder(
                            cacheExtent: 260,
                            itemCount: filteredLangs.length,
                            itemBuilder: (_, i) {
                              final lang = filteredLangs[i];
                              final sel = curLang == lang.code;
                              return ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                tileColor: sel ? cs.primary.withValues(alpha: 0.16) : null,
                                title: Text(lang.nativeName, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: sel ? cs.primary : SwTheme.adaptiveText(ctx))),
                                subtitle: Text('${lang.englishName} (${lang.code})', style: const TextStyle(fontSize: 12, color: _readableSubColor)),
                                trailing: sel ? Icon(Icons.check_circle_rounded, color: cs.primary, size: 20) : null,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  curLang = lang.code;
                                  widget.onLanguageChanged?.call(lang.code);
                                  setLocal(() {});
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openAiSettingsPage(BuildContext context) {
    _openChildPage(
      context,
      'Pii-Pii AI Agent',
      (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cs = Theme.of(ctx).colorScheme;
          final ai = MelopiiAiEngine.instance;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
            children: [
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('AI PROVIDER MODE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _fluffyCapsule(
                          label: 'Hybrid (Offline + Groq)',
                          selected: ai.mode == AiProviderMode.offline,
                          cs: cs,
                          onTap: () {
                            ai.mode = AiProviderMode.offline;
                            setLocal(() {});
                          },
                        ),
                        _fluffyCapsule(
                          label: 'Groq Cloud',
                          selected: ai.mode == AiProviderMode.groq,
                          cs: cs,
                          onTap: () {
                            ai.mode = AiProviderMode.groq;
                            setLocal(() {});
                          },
                        ),
                        _fluffyCapsule(
                          label: 'Gemini API',
                          selected: ai.mode == AiProviderMode.gemini,
                          cs: cs,
                          onTap: () {
                            ai.mode = AiProviderMode.gemini;
                            setLocal(() {});
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Saved messages: ${ai.chatLog.length}',
                      style: const TextStyle(fontSize: 12, color: _readableSubColor),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: SubtleSpringTap(
                            onTap: () {
                              ai.clearHistory();
                              setLocal(() {});
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(content: Text('AI chat history cleared')),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Center(
                                child: Text('Clear Chat History', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                              ),
                            ),
                          ),
                        ),
                        if (widget.onOpenAi != null) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: SubtleSpringTap(
                              onTap: () {
                                Navigator.pop(ctx);
                                widget.onOpenAi!();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Center(
                                  child: Text('Open AI Chat ♪', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: cs.primary)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openLookAndFeelPage(BuildContext context) {
    int activeCard = 0; // 0: Theme, 1: Seekbar, 2: Album Art, 3: Player Controls, 4: Lyrics, 5: App Icon
    MelopiiThemeStyle curTheme = widget.themeStyle;
    int curAccent = widget.customAccentArgb;
    bool curDyn = widget.dynamicColors;
    SeekbarStyle curSeek = widget.seekbarStyle;
    AlbumArtStyle curArt = widget.albumArtStyle;
    double curArtRad = widget.albumCornerRadius;
    String curCtrlStyle = widget.playerControlStyle;
    bool curShowSeek = widget.showSeekButtons;
    String curIcon = widget.appIconVariant;
    LyricsStyle curLyrics = LyricsPrefs.style;
    double curLyricsScale = LyricsPrefs.fontScale;
    bool curLyricsAuto = LyricsPrefs.autoScroll;
    bool curLyricsGlow = LyricsPrefs.glowActive;

    _openChildPage(
      context,
      'Look & Feel',
      (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cs = Theme.of(ctx).colorScheme;
          const cards = [
            (0, 'Theme', Icons.color_lens_rounded, Color(0xFFFFA6C9)),
            (1, 'Seekbar', Icons.waves_rounded, Color(0xFF7CE8FF)),
            (2, 'Album Art', Icons.album_rounded, Color(0xFFC5C0FF)),
            (3, 'Controls', Icons.tune_rounded, Color(0xFF72EFDD)),
            (4, 'Lyrics', Icons.lyrics_rounded, Color(0xFFFFB5E8)),
            (5, 'App Icon', Icons.apps_rounded, Color(0xFF80ED99)),
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
            children: [
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.35,
                ),
                itemCount: cards.length,
                itemBuilder: (_, i) {
                  final (id, label, icon, tint) = cards[i];
                  final sel = activeCard == id;
                  return SubtleSpringTap(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setLocal(() => activeCard = id);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: sel ? tint.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        children: [
                          _fluffyIcon(icon, tint, size: 25),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: sel ? cs.primary : SwTheme.adaptiveSubText(ctx),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              if (activeCard == 0)
                GlassSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('UI THEME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                      const SizedBox(height: 10),
                      for (final tOpt in const [
                        (MelopiiThemeStyle.piiPii, 'Pii-Pii Theme', 'Cute frosted violet glass (Default)', Icons.pets_rounded, Color(0xFFC5C0FF)),
                        (MelopiiThemeStyle.noir, 'Noir', 'Full monochrome sleek dark aesthetic', Icons.contrast_rounded, Color(0xFFE4E4EE)),
                        (MelopiiThemeStyle.materialYou, 'Material You', 'Classic OneUI-inspired neutral cards', Icons.palette_outlined, Color(0xFF8CD1E6)),
                        (MelopiiThemeStyle.hollowLight, 'Hollow Light', 'Angelic bright minimal light UI', Icons.light_mode_rounded, Color(0xFFFFB5E8)),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SubtleSpringTap(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              curTheme = tOpt.$1;
                              widget.onThemeStyleChanged?.call(tOpt.$1);
                              setLocal(() {});
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: curTheme == tOpt.$1 ? cs.primary.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Row(
                                children: [
                                  _fluffyIcon(tOpt.$4, tOpt.$5, size: 26),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(tOpt.$2, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                                        Text(tOpt.$3, style: const TextStyle(fontSize: 11, color: _readableSubColor)),
                                      ],
                                    ),
                                  ),
                                  if (curTheme == tOpt.$1) Icon(Icons.check_circle_rounded, color: cs.primary, size: 20),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      _switchRow(Icons.color_lens_rounded, const Color(0xFFFFA6C9), 'Dynamic Album Art Colors', 'Adapt accent to current cover', curDyn, (v) {
                        curDyn = v;
                        widget.onDynamicColorsChanged(v);
                        setLocal(() {});
                      }),
                      if (!curDyn) ...[
                        const SizedBox(height: 8),
                        Text('ACCENT COLOR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            (0xFFC5C0FF, 'Lavender'),
                            (0xFFFFB5E8, 'Sakura'),
                            (0xFF7CE8FF, 'Sky'),
                            (0xFF88D8B0, 'Mint'),
                            (0xFFFFD166, 'Amber'),
                            (0xFFFF8A80, 'Coral'),
                            (0xFF1DB954, 'Emerald'),
                          ].map((entry) {
                            final argb = entry.$1;
                            final sel = curAccent == argb;
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                curAccent = argb;
                                widget.onCustomAccentChanged?.call(argb);
                                setLocal(() {});
                              },
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(argb),
                                      boxShadow: sel ? [BoxShadow(color: Color(argb).withValues(alpha: 0.65), blurRadius: 12)] : null,
                                    ),
                                    child: sel ? const Icon(Icons.check_rounded, size: 18, color: Colors.black87) : null,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(entry.$2, style: const TextStyle(fontSize: 10, color: _readableSubColor)),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              if (activeCard == 1)
                GlassSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('SEEKBAR STYLES (LIVE PREVIEW)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                      const SizedBox(height: 10),
                      for (final sOpt in const [
                        (SeekbarStyle.ecg, 'Soundwave'),
                        (SeekbarStyle.prism, 'Center Beam'),
                        (SeekbarStyle.snake, 'Snake'),
                        (SeekbarStyle.wave, 'Bars'),
                        (SeekbarStyle.pill, 'Pill'),
                        (SeekbarStyle.normal, 'Minimal'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: SubtleSpringTap(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              curSeek = sOpt.$1;
                              widget.onSeekbarStyleChanged(sOpt.$1);
                              setLocal(() {});
                            },
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                              decoration: BoxDecoration(
                                color: curSeek == sOpt.$1 ? cs.primary.withValues(alpha: 0.20) : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(sOpt.$2, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: curSeek == sOpt.$1 ? cs.primary : null)),
                                      const Spacer(),
                                      if (curSeek == sOpt.$1) Icon(Icons.check_circle_rounded, color: cs.primary, size: 18),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  IgnorePointer(
                                    child: SizedBox(
                                      height: 36,
                                      child: widget.telemetry != null
                                          ? ListenableBuilder(
                                              listenable: widget.telemetry!,
                                              builder: (_, __) => WaveSeekbar(
                                                bars: const [0.3, 0.5, 0.8, 0.6, 0.9, 0.7, 0.4, 0.85, 0.65, 0.5, 0.75, 0.95, 0.55, 0.45, 0.7, 0.6],
                                                spectrum: widget.telemetry!.spectrum,
                                                positionMs: widget.telemetry!.durationMs > 0 ? widget.telemetry!.positionMs : 48000,
                                                durationMs: widget.telemetry!.durationMs > 0 ? widget.telemetry!.durationMs : 100000,
                                                animPhase: widget.telemetry!.visPhase,
                                                isPlaying: widget.telemetry!.isPlaying,
                                                style: sOpt.$1,
                                                onSeek: (_) {},
                                              ),
                                            )
                                          : WaveSeekbar(
                                              bars: const [0.3, 0.5, 0.8, 0.6, 0.9, 0.7, 0.4, 0.85, 0.65, 0.5, 0.75, 0.95, 0.55, 0.45, 0.7, 0.6],
                                              positionMs: 48000,
                                              durationMs: 100000,
                                              isPlaying: true,
                                              style: sOpt.$1,
                                              onSeek: (_) {},
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (activeCard == 2)
                GlassSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ALBUM ART STYLES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                      const SizedBox(height: 10),
                      for (final aOpt in const [
                        (AlbumArtStyle.rounded, 'Rounded', 'Soft modern rounded corners', 14.0),
                        (AlbumArtStyle.vinyl, 'Vinyl Disc', 'Spinning disc with spindle', 22.0),
                        (AlbumArtStyle.animeFrame, 'Anime Frame', 'Stylized framed cover card', 16.0),
                        (AlbumArtStyle.circle, 'Circle', 'Pure circular cover', 22.0),
                        (AlbumArtStyle.sharp, 'Sharp', 'Crisp minimal 4dp corners', 4.0),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SubtleSpringTap(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              curArt = aOpt.$1;
                              widget.onAlbumArtStyleChanged(aOpt.$1);
                              setLocal(() {});
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: curArt == aOpt.$1 ? cs.primary.withValues(alpha: 0.20) : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(aOpt.$4),
                                      gradient: LinearGradient(colors: [cs.primary, cs.secondary]),
                                    ),
                                    child: Icon(aOpt.$1 == AlbumArtStyle.vinyl ? Icons.album_rounded : Icons.music_note_rounded, color: Colors.black87, size: 22),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(aOpt.$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                        Text(aOpt.$3, style: const TextStyle(fontSize: 11, color: _readableSubColor)),
                                      ],
                                    ),
                                  ),
                                  if (curArt == aOpt.$1) Icon(Icons.check_circle_rounded, color: cs.primary, size: 19),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Text('Corner Radius', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text('${curArtRad.round()} dp', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary)),
                        ],
                      ),
                      Slider(
                        value: curArtRad.clamp(8.0, 40.0),
                        min: 8,
                        max: 40,
                        onChanged: (v) {
                          curArtRad = v;
                          widget.onAlbumCornerRadiusChanged?.call(v);
                          setLocal(() {});
                        },
                      ),
                    ],
                  ),
                ),
              if (activeCard == 3)
                GlassSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('PLAYER CONTROLS LAYOUT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                      const SizedBox(height: 10),
                      for (final opt in const [
                        ('fluffy', 'Fluffy', 'Large rounded tactile icons'),
                        ('studio', 'Studio (-10s/+10s)', 'Adds 10s jump buttons beside prev/next'),
                        ('minimal', 'Minimal', 'Clean compact transport controls'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SubtleSpringTap(
                            onTap: () {
                              curCtrlStyle = opt.$1;
                              widget.onPlayerControlStyleChanged?.call(opt.$1);
                              setLocal(() {});
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              decoration: BoxDecoration(
                                color: curCtrlStyle == opt.$1 ? cs.primary.withValues(alpha: 0.20) : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(opt.$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                        Text(opt.$3, style: const TextStyle(fontSize: 11, color: _readableSubColor)),
                                      ],
                                    ),
                                  ),
                                  if (curCtrlStyle == opt.$1) Icon(Icons.check_circle_rounded, color: cs.primary, size: 19),
                                ],
                              ),
                            ),
                          ),
                        ),
                      _switchRow(
                        Icons.replay_10_rounded,
                        const Color(0xFF72EFDD),
                        'Show -10s / +10s Seek Buttons',
                        'Quick jump buttons beside prev/next controls',
                        curShowSeek,
                        (v) {
                          curShowSeek = v;
                          widget.onShowSeekButtonsChanged?.call(v);
                          setLocal(() {});
                        },
                      ),
                      _switchRow(Icons.dialpad_rounded, const Color(0xFFB5B9FF), 'Colorful Rotary Knobs', 'Vibrant gradient knob arcs', widget.colorfulKnobs, (v) {
                        widget.onColorfulKnobsChanged(v);
                        setLocal(() {});
                      }),
                      _switchRow(Icons.light_mode_rounded, const Color(0xFFFFD166), 'Keep Screen On', 'Prevent sleep while in player', widget.keepScreenOn, (v) {
                        widget.onKeepScreenOnChanged(v);
                        setLocal(() {});
                      }),
                    ],
                  ),
                ),
              if (activeCard == 4)
                GlassSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('LYRICS STYLES (PREVIEW)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                      const SizedBox(height: 10),
                      for (final lOpt in const [
                        (LyricsStyle.classic, 'Classic Left', 'Clean left-aligned synced lyrics'),
                        (LyricsStyle.karaokeGlow, 'Karaoke Glow', 'Centered with bright active aura'),
                        (LyricsStyle.typewriterPill, 'Frosted Pill', 'Highlighted pill around active line'),
                        (LyricsStyle.minimalCenter, 'Minimal Center', 'Soft dimmed inactive lines'),
                        (LyricsStyle.neonWave, 'Neon Secondary', 'Dual-tone secondary accent highlight'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SubtleSpringTap(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              curLyrics = lOpt.$1;
                              LyricsPrefs.style = lOpt.$1;
                              setLocal(() {});
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              decoration: BoxDecoration(
                                color: curLyrics == lOpt.$1 ? cs.primary.withValues(alpha: 0.20) : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(lOpt.$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                        Text(lOpt.$3, style: const TextStyle(fontSize: 11, color: _readableSubColor)),
                                      ],
                                    ),
                                  ),
                                  if (curLyrics == lOpt.$1) Icon(Icons.check_circle_rounded, color: cs.primary, size: 19),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Text('Lyrics Font Size', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text('${(curLyricsScale * 100).round()}%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary)),
                        ],
                      ),
                      Slider(
                        value: curLyricsScale.clamp(0.75, 1.45),
                        min: 0.75,
                        max: 1.45,
                        onChanged: (v) {
                          curLyricsScale = v;
                          LyricsPrefs.fontScale = v;
                          setLocal(() {});
                        },
                      ),
                      _switchRow(Icons.vertical_align_center_rounded, const Color(0xFF7CE8FF), 'Auto-Scroll Lyrics', 'Keep active line centered automatically', curLyricsAuto, (v) {
                        curLyricsAuto = v;
                        LyricsPrefs.autoScroll = v;
                        setLocal(() {});
                      }),
                      _switchRow(Icons.blur_on_rounded, const Color(0xFFFFB5E8), 'Active Line Glow', 'Soft highlight glow on active line', curLyricsGlow, (v) {
                        curLyricsGlow = v;
                        LyricsPrefs.glowActive = v;
                        setLocal(() {});
                      }),
                    ],
                  ),
                ),
              if (activeCard == 5)
                GlassSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('APP ICON', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                          const Spacer(),
                          _fluffyCapsule(
                            label: 'Auto (Theme)',
                            icon: Icons.palette_rounded,
                            selected: curIcon == 'auto',
                            cs: cs,
                            onTap: () {
                              curIcon = 'auto';
                              widget.onAppIconVariantChanged?.call('auto');
                              setLocal(() {});
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      for (final rowItems in const [
                        [('violet', 'Violet'), ('light', 'Frost'), ('dark', 'Obsidian'), ('pink', 'Sakura')],
                        [('blue', 'Cobalt'), ('mint', 'Mint'), ('amber', 'Amber'), ('crimson', 'Ruby')],
                      ]) ...[
                        Row(
                          children: [
                            for (int idx = 0; idx < rowItems.length; idx++) ...[
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    curIcon = rowItems[idx].$1;
                                    widget.onAppIconVariantChanged?.call(rowItems[idx].$1);
                                    setLocal(() {});
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: curIcon == rowItems[idx].$1 ? cs.primary.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.05),
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        AspectRatio(
                                          aspectRatio: 1.0,
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(14),
                                            child: Image.asset('assets/icons/${rowItems[idx].$1}.png', cacheWidth: 160, cacheHeight: 160, fit: BoxFit.cover),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          rowItems[idx].$2,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: curIcon == rowItems[idx].$1 ? FontWeight.w700 : FontWeight.w500,
                                            color: curIcon == rowItems[idx].$1 ? cs.primary : SwTheme.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (idx < rowItems.length - 1) const SizedBox(width: 8),
                            ],
                          ],
                        ),
                        if (rowItems.first.$1 == 'violet') const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  void _openPermissionsPage(BuildContext context) {
    const ch = MethodChannel('com.nholm.melopii/system');
    Map<String, dynamic>? status;
    bool loading = false;

    Future<void> refresh(StateSetter setLocal) async {
      if (loading) return;
      loading = true;
      try {
        final res = await ch.invokeMethod<Map<dynamic, dynamic>>('getPermissionsStatus');
        status = res?.map((k, v) => MapEntry(k.toString(), v));
      } catch (_) {}
      loading = false;
      setLocal(() {});
    }

    _openChildPage(
      context,
      'Permissions & Background',
      (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          if (status == null && !loading) {
            Future.microtask(() => refresh(setLocal));
          }
          final cs = Theme.of(ctx).colorScheme;
          final audio = status?['audio'] == true;
          final notif = status?['notifications'] == true;
          final bt = status?['bluetooth'] == true;
          final batt = status?['batteryUnrestricted'] == true;
          final usage = status?['usageAccess'] == true;
          final sdk = status?['sdkInt'] ?? 0;

          Widget permRow(IconData icon, Color tint, String title, String desc, bool ok, VoidCallback onTap) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  _fluffyIcon(icon, tint, size: 28),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        Text(desc, style: const TextStyle(fontSize: 12, color: SwTheme.textMuted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SubtleSpringTap(
                    onTap: onTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: ok ? const Color(0xFF80ED99).withValues(alpha: 0.18) : cs.primary.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        ok ? 'Granted' : 'Allow',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ok ? const Color(0xFF80ED99) : cs.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
            children: [
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MELOPII NOTIFICATIONS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    const SizedBox(height: 6),
                    _switchRow(
                      Icons.music_note_rounded,
                      const Color(0xFF7CE8FF),
                      'Now Playing Notification',
                      'Show playback controls & album art in status bar',
                      widget.notificationsEnabled,
                      (v) {
                        widget.onNotificationsEnabledChanged?.call(v);
                        setLocal(() {});
                      },
                    ),
                    _switchRow(
                      Icons.auto_awesome_rounded,
                      const Color(0xFFFF8FAB),
                      'Daily Mix & Liked Picks',
                      'Push recommendations from liked songs & playlists',
                      widget.picksNotificationsEnabled,
                      (v) {
                        widget.onPicksNotificationsChanged?.call(v);
                        setLocal(() {});
                      },
                    ),
                    if (widget.onTriggerPickNotification != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: _fluffyCapsule(
                          label: 'Send Mix Pick Now ♪',
                          icon: Icons.notifications_active_rounded,
                          selected: true,
                          cs: cs,
                          onTap: () {
                            widget.onTriggerPickNotification!();
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('Daily Mix notification sent ♪')),
                            );
                          },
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
                    Row(
                      children: [
                        Text('RUNTIME & BACKGROUND', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                        const Spacer(),
                        if (sdk > 0)
                          Text('Android API $sdk', style: const TextStyle(fontSize: 11, color: SwTheme.textMuted, fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    permRow(
                      Icons.library_music_rounded,
                      const Color(0xFFFF8FAB),
                      'Music & Media Access',
                      'Scan local audio & cover art (Android 13–17)',
                      audio,
                      () async {
                        await ch.invokeMethod('requestRuntimePermissions');
                        await Future.delayed(const Duration(milliseconds: 500));
                        refresh(setLocal);
                      },
                    ),
                    permRow(
                      Icons.notifications_active_rounded,
                      const Color(0xFF72EFDD),
                      'Media Notifications',
                      'Keep playback controls & lockscreen active',
                      notif,
                      () async {
                        await ch.invokeMethod('requestRuntimePermissions');
                        await Future.delayed(const Duration(milliseconds: 500));
                        refresh(setLocal);
                      },
                    ),
                    permRow(
                      Icons.bluetooth_connected_rounded,
                      const Color(0xFF90CAF9),
                      'Bluetooth Devices',
                      'Detect AirPods, earbuds & BT auto-profiles',
                      bt,
                      () async {
                        await ch.invokeMethod('requestRuntimePermissions');
                        await Future.delayed(const Duration(milliseconds: 500));
                        refresh(setLocal);
                      },
                    ),
                    permRow(
                      Icons.battery_saver_rounded,
                      const Color(0xFF80ED99),
                      'Unrestricted Battery',
                      'Prevent OS sleep & enable instant widget wake',
                      batt,
                      () async {
                        await ch.invokeMethod('openBatteryOptimizationSettings');
                        await Future.delayed(const Duration(milliseconds: 800));
                        refresh(setLocal);
                      },
                    ),
                    permRow(
                      Icons.query_stats_rounded,
                      const Color(0xFFC77DFF),
                      'App Usage Access',
                      'Auto-detect foreground apps for Smart Source EQ',
                      usage,
                      () async {
                        await ch.invokeMethod('openUsageAccessSettings');
                        await Future.delayed(const Duration(milliseconds: 800));
                        refresh(setLocal);
                      },
                    ),
                    const SizedBox(height: 10),
                    _actionRow(
                      Icons.settings_applications_rounded,
                      cs.primary,
                      'System App Info & Autostart',
                      'Open Android App Settings for MIUI/HyperOS autostart',
                      () => ch.invokeMethod('openAppSettings'),
                    ),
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
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final fg = SwTheme.adaptiveText(context);
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg.withValues(alpha: 0.86),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: cs.primary, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          title,
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: fg),
        ),
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.5),
            radius: 1.2,
            colors: [cs.primary.withValues(alpha: 0.08), bg],
          ),
        ),
        child: bodyBuilder(context),
      ),
    );
  }
}

class _GitHubMarkPainter extends CustomPainter {
  final Color color;
  const _GitHubMarkPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final p = Path()
      ..moveTo(12 * s, 2 * s)
      ..cubicTo(6.48 * s, 2 * s, 2 * s, 6.48 * s, 2 * s, 12 * s)
      ..cubicTo(2 * s, 16.42 * s, 4.87 * s, 20.17 * s, 8.84 * s, 21.5 * s)
      ..cubicTo(9.34 * s, 21.58 * s, 9.52 * s, 21.28 * s, 9.52 * s, 21.02 * s)
      ..lineTo(9.52 * s, 19.32 * s)
      ..cubicTo(6.73 * s, 19.92 * s, 6.14 * s, 17.98 * s, 6.14 * s, 17.98 * s)
      ..cubicTo(5.68 * s, 16.82 * s, 5.03 * s, 16.51 * s, 5.03 * s, 16.51 * s)
      ..cubicTo(4.12 * s, 15.89 * s, 5.10 * s, 15.90 * s, 5.10 * s, 15.90 * s)
      ..cubicTo(6.10 * s, 15.97 * s, 6.63 * s, 16.93 * s, 6.63 * s, 16.93 * s)
      ..cubicTo(7.52 * s, 18.46 * s, 8.97 * s, 18.02 * s, 9.54 * s, 17.76 * s)
      ..cubicTo(9.63 * s, 17.11 * s, 9.89 * s, 16.67 * s, 10.18 * s, 16.42 * s)
      ..cubicTo(7.95 * s, 16.17 * s, 5.62 * s, 15.31 * s, 5.62 * s, 11.47 * s)
      ..cubicTo(5.62 * s, 10.38 * s, 6.01 * s, 9.48 * s, 6.65 * s, 8.78 * s)
      ..cubicTo(6.55 * s, 8.53 * s, 6.20 * s, 7.50 * s, 6.75 * s, 6.12 * s)
      ..cubicTo(6.75 * s, 6.12 * s, 7.59 * s, 5.85 * s, 9.50 * s, 7.14 * s)
      ..cubicTo(10.30 * s, 6.92 * s, 11.15 * s, 6.81 * s, 12.0 * s, 6.81 * s)
      ..cubicTo(12.85 * s, 6.81 * s, 13.70 * s, 6.92 * s, 14.50 * s, 7.14 * s)
      ..cubicTo(16.41 * s, 5.85 * s, 17.25 * s, 6.12 * s, 17.25 * s, 6.12 * s)
      ..cubicTo(17.80 * s, 7.50 * s, 17.45 * s, 8.53 * s, 17.35 * s, 8.78 * s)
      ..cubicTo(17.99 * s, 9.48 * s, 18.38 * s, 10.38 * s, 18.38 * s, 11.47 * s)
      ..cubicTo(18.38 * s, 15.32 * s, 16.04 * s, 16.16 * s, 13.81 * s, 16.41 * s)
      ..cubicTo(14.17 * s, 16.72 * s, 14.50 * s, 17.33 * s, 14.50 * s, 18.26 * s)
      ..lineTo(14.50 * s, 21.02 * s)
      ..cubicTo(14.50 * s, 21.28 * s, 14.68 * s, 21.59 * s, 15.18 * s, 21.50 * s)
      ..cubicTo(19.14 * s, 20.17 * s, 22.0 * s, 16.42 * s, 22.0 * s, 12.0 * s)
      ..cubicTo(22.0 * s, 6.48 * s, 17.52 * s, 2.0 * s, 12.0 * s, 2.0 * s)
      ..close();
    canvas.drawPath(p, Paint()..color = color..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(covariant _GitHubMarkPainter oldDelegate) => oldDelegate.color != color;
}
