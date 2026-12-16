import 'package:flutter/material.dart';
import '../engine/art_cache.dart';
import '../theme/soundwebs_theme.dart';
import '../widgets/morphing_player.dart';
import '../widgets/wave_seekbar.dart';
import 'library_tab.dart';

class SettingsTab extends StatelessWidget {
  final bool globalDsp;
  final bool callRingBoost;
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

  final ValueChanged<bool> onGlobalDspChanged;
  final ValueChanged<bool> onCallRingBoostChanged;
  final ValueChanged<bool> onVisEnabledChanged;
  final ValueChanged<double> onVisOpacityChanged;
  final ValueChanged<bool> onLauncherIconChanged;
  final ValueChanged<bool> onDynamicColorsChanged;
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
  final VoidCallback onPickVisPreset;
  final VoidCallback onOpenSleepTimer;
  final VoidCallback onRescanLibrary;
  final VoidCallback onOpenEqTab;
  final VoidCallback onOpenAutoEq;
  final VoidCallback onResetDefaults;

  const SettingsTab({
    super.key,
    required this.globalDsp,
    required this.callRingBoost,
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
    required this.onGlobalDspChanged,
    required this.onCallRingBoostChanged,
    required this.onVisEnabledChanged,
    required this.onVisOpacityChanged,
    required this.onLauncherIconChanged,
    required this.onDynamicColorsChanged,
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
    required this.onPickVisPreset,
    required this.onOpenSleepTimer,
    required this.onRescanLibrary,
    required this.onOpenEqTab,
    required this.onOpenAutoEq,
    required this.onResetDefaults,
  });

  void _openSubPage(BuildContext context, String title, List<Widget> children) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, __, ___) => Scaffold(
          backgroundColor: SwTheme.canvas,
          appBar: AppBar(
            backgroundColor: SwTheme.canvas,
            elevation: 0,
            title: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: children,
          ),
        ),
        transitionsBuilder: (_, anim, __, child) {
          final c = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: c,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0.05, 0), end: Offset.zero).animate(c),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 145),
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 12),
            child: Text(
              'Settings',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4),
            ),
          ),

          // Full Poweramp-style categorized settings hierarchy
          GlassSurface(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                _catTile(
                  context,
                  icon: Icons.palette_outlined,
                  color: const Color(0xFFBD93F9),
                  title: 'Look and Feel',
                  subtitle: 'Theme, colorful knob arcs, cover corners, player UI',
                  onTap: () => _openSubPage(context, 'Look and Feel', [
                    GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Dynamic Material You'),
                            subtitle: const Text('Extract adaptive colors from active album art', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: dynamicColors,
                            activeColor: cs.primary,
                            onChanged: onDynamicColorsChanged,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Colorful Knob Arcs'),
                            subtitle: const Text('Multi-stop spectrum sweep on rotary DSP knobs', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: colorfulKnobs,
                            activeColor: cs.primary,
                            onChanged: onColorfulKnobsChanged,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Expand Player on Track Tap'),
                            subtitle: const Text('Morph directly into full player when tapping a song', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: openPlayerOnTap,
                            activeColor: cs.primary,
                            onChanged: onOpenPlayerOnTapChanged,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Keep Screen On'),
                            subtitle: const Text('Prevent screen timeout while player is open', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: keepScreenOn,
                            activeColor: cs.primary,
                            onChanged: onKeepScreenOnChanged,
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Seekbar Style'),
                            subtitle: Text(_seekLabel(seekbarStyle), style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _pickSeekbarStyle(context),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Album Art Style'),
                            subtitle: Text(_artLabel(albumArtStyle), style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _pickAlbumArtStyle(context),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Album Art Corner Radius'),
                            subtitle: Slider(
                              min: 4,
                              max: 36,
                              value: albumCornerRadius,
                              activeColor: cs.primary,
                              onChanged: onAlbumCornerChanged,
                            ),
                            trailing: Text('${albumCornerRadius.round()} dp', style: TextStyle(color: cs.primary, fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
                _catTile(
                  context,
                  icon: Icons.surround_sound_outlined,
                  color: const Color(0xFF8BE9FD),
                  title: 'Audio',
                  subtitle: '$outputDevice · ${(sampleRate / 1000).toStringAsFixed(1)} kHz · Gapless',
                  onTap: () => _openSubPage(context, 'Audio', [
                    GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('System-Wide Global DSP'),
                            subtitle: const Text('Apply EQ, Bass & Virtualizer to external media apps', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: globalDsp,
                            activeColor: cs.primary,
                            onChanged: onGlobalDspChanged,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Gapless Playback'),
                            subtitle: const Text('Zero-gap transition between consecutive queue tracks', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: gaplessPlayback,
                            activeColor: cs.primary,
                            onChanged: onGaplessChanged,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Mono Downmix'),
                            subtitle: const Text('Combine L+R channels in Rust DSP stage', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: monoEnabled,
                            activeColor: cs.primary,
                            onChanged: onMonoChanged,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Call & Ring Boost'),
                            subtitle: const Text('Boosts voice & ring clarity while respecting Silent/Vibrate', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: callRingBoost,
                            activeColor: cs.primary,
                            onChanged: onCallRingBoostChanged,
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Crossfade Duration'),
                            subtitle: Slider(
                              min: 0,
                              max: 5000,
                              divisions: 10,
                              value: crossfadeMs.toDouble(),
                              activeColor: cs.primary,
                              onChanged: (v) => onCrossfadeChanged(v.round()),
                            ),
                            trailing: Text(crossfadeMs == 0 ? 'Off' : '${(crossfadeMs / 1000).toStringAsFixed(1)}s', style: TextStyle(color: cs.primary, fontSize: 12)),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Active Output Route'),
                            subtitle: Text('$outputDevice · ${(sampleRate / 1000).toStringAsFixed(1)} kHz Oboe Float32', style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: const Icon(Icons.headphones_rounded, color: SwTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
                _catTile(
                  context,
                  icon: Icons.auto_awesome_outlined,
                  color: const Color(0xFF50FA7B),
                  title: 'Visualization',
                  subtitle: visEnabled ? '$activeVisName ($visPresetCount presets)' : 'Disabled',
                  onTap: () => _openSubPage(context, 'Visualization', [
                    GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Enable Spectrum & Milk Visualizer'),
                            subtitle: const Text('48-bin DFT spectrum behind album art', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: visEnabled,
                            activeColor: cs.primary,
                            onChanged: onVisEnabledChanged,
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Visualizer Display Mode'),
                            subtitle: Text(_visModeLabel(visMode), style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _pickVisMode(context),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Visualizer Preset'),
                            subtitle: Text('$activeVisName ($visPresetCount external .milk presets)', style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: onPickVisPreset,
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Visualizer Intensity / Opacity'),
                            subtitle: Slider(
                              min: 0.2,
                              max: 1.0,
                              value: visOpacity,
                              activeColor: cs.primary,
                              onChanged: onVisOpacityChanged,
                            ),
                            trailing: Text('${(visOpacity * 100).round()}%', style: TextStyle(color: cs.primary, fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
                _catTile(
                  context,
                  icon: Icons.album_outlined,
                  color: const Color(0xFFFFB86C),
                  title: 'Album Art',
                  subtitle: 'Embedded cover extraction, corners (${albumCornerRadius.round()} dp)',
                  onTap: () => _openSubPage(context, 'Album Art', [
                    GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Embedded Cover Extraction'),
                            subtitle: const Text('Reads high-res cover art directly from audio tags', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            trailing: Icon(Icons.check_circle_rounded, color: cs.primary),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Seekbar Style'),
                            subtitle: Text(_seekLabel(seekbarStyle), style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _pickSeekbarStyle(context),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Album Art Style'),
                            subtitle: Text(_artLabel(albumArtStyle), style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _pickAlbumArtStyle(context),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Album Art Corner Radius'),
                            subtitle: Slider(
                              min: 4,
                              max: 36,
                              value: albumCornerRadius,
                              activeColor: cs.primary,
                              onChanged: onAlbumCornerChanged,
                            ),
                            trailing: Text('${albumCornerRadius.round()} dp', style: TextStyle(color: cs.primary, fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
                _catTile(
                  context,
                  icon: Icons.library_music_outlined,
                  color: const Color(0xFFFF79C6),
                  title: 'Library',
                  subtitle: '$libraryCount tracks indexed · MediaStore scanner',
                  onTap: () => _openSubPage(context, 'Library', [
                    GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Rescan Audio Library'),
                            subtitle: Text('$libraryCount tracks currently indexed', style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: Icon(Icons.refresh_rounded, color: cs.primary),
                            onTap: onRescanLibrary,
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Library View Style'),
                            subtitle: Text(_libViewLabel(libraryViewStyle), style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _pickLibraryViewStyle(context),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Music Folders Filter'),
                            subtitle: Text('${allFolders.length - excludedFolders.length} of ${allFolders.length} folders active', style: TextStyle(fontSize: 12, color: cs.primary)),
                            trailing: const Icon(Icons.folder_open_rounded),
                            onTap: () => _pickFolders(context),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Ignore Short Tracks (< 10s)'),
                            subtitle: const Text('Hide ringtones, voice notes & short clips', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: ignoreShortTracks,
                            activeColor: cs.primary,
                            onChanged: onIgnoreShortTracksChanged,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Restore Last Track & Position'),
                            subtitle: const Text('Remember track progress across sessions', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: restorePosition,
                            activeColor: cs.primary,
                            onChanged: onRestorePositionChanged,
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
                _catTile(
                  context,
                  icon: Icons.equalizer_rounded,
                  color: const Color(0xFFFF5555),
                  title: 'Equalizer',
                  subtitle: '10-band ISO EQ, AutoEQ (17,700+ presets), Limiter, Reverb',
                  onTap: () => _openSubPage(context, 'Equalizer', [
                    GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Open Master Equalizer'),
                            subtitle: const Text('10-band parametric EQ, Tone, Soundstage & Reverb', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () {
                              Navigator.pop(context);
                              onOpenEqTab();
                            },
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('AutoEQ Headphone Database'),
                            subtitle: const Text('Search 17,700+ calibrated headphone profiles', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            trailing: const Icon(Icons.headphones_rounded),
                            onTap: () {
                              Navigator.pop(context);
                              onOpenAutoEq();
                            },
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
                _catTile(
                  context,
                  icon: Icons.bluetooth_audio_rounded,
                  color: const Color(0xFF6272A4),
                  title: 'Headset / Bluetooth',
                  subtitle: 'Resume on connect, strict media button handling',
                  onTap: () => _openSubPage(context, 'Headset / Bluetooth', [
                    GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Resume on Wired Headset'),
                            subtitle: const Text('Automatically resume playback when 3.5mm/USB DAC connects', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: resumeOnHeadset,
                            activeColor: cs.primary,
                            onChanged: onResumeHeadsetChanged,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Resume on Bluetooth'),
                            subtitle: const Text('Automatically resume when A2DP/LE Audio device connects', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: resumeOnBluetooth,
                            activeColor: cs.primary,
                            onChanged: onResumeBluetoothChanged,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Strict Resume / Pause / Stop'),
                            subtitle: const Text('Filter duplicate rapid headset/headunit media key events', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: strictMediaKeys,
                            activeColor: cs.primary,
                            onChanged: onStrictMediaKeysChanged,
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
                _catTile(
                  context,
                  icon: Icons.tune_rounded,
                  color: const Color(0xFFF1FA8C),
                  title: 'Misc',
                  subtitle: 'Sleep timer, launcher icon, reset defaults',
                  onTap: () => _openSubPage(context, 'Misc', [
                    GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Sleep Timer'),
                            subtitle: Text(
                              sleepMinutesRemaining != null ? 'Stopping in $sleepMinutesRemaining min' : 'Off',
                              style: TextStyle(fontSize: 12, color: cs.primary),
                            ),
                            trailing: const Icon(Icons.bedtime_rounded),
                            onTap: onOpenSleepTimer,
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Show Launcher Icon'),
                            subtitle: const Text('Keep SoundWebs accessible via Quick Settings tile when hidden', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            value: launcherIconVisible,
                            activeColor: cs.primary,
                            onChanged: onLauncherIconChanged,
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Reset All Settings & DSP', style: TextStyle(color: Color(0xFFFF6B6B))),
                            subtitle: const Text('Restore flat EQ, default knobs and UI preferences', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            trailing: const Icon(Icons.restore_rounded, color: Color(0xFFFF6B6B)),
                            onTap: () {
                              onResetDefaults();
                              Navigator.pop(context);
                            },
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
                _catTile(
                  context,
                  icon: Icons.info_outline_rounded,
                  color: cs.primary,
                  title: 'About Melopii',
                  subtitle: 'Engine v5.0 · Rust DSP + Symphonia + Oboe · Nholm',
                  showDivider: false,
                  onTap: () => _openSubPage(context, 'About Melopii', [
                    GlassSurface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Melopii', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: cs.primary)),
                          const SizedBox(height: 4),
                          const Text('Project Xpider · Crafted by Nholm', style: TextStyle(fontSize: 13.5, color: SwTheme.textSecondary)),
                          const SizedBox(height: 16),
                          _infoRow('Audio Engine', 'Rust DSP (libsoundwebs_engine.so)'),
                          _infoRow('Decoder Pipeline', 'Symphonia (FLAC, MP3, AAC, OGG, WAV, ALAC)'),
                          _infoRow('Audio Output', 'Oboe Low-Latency Float32 Stereo'),
                          _infoRow('Equalizer', '10-Band ISO Peaking + AutoEQ Database'),
                          _infoRow('Visualizer', '48-Bin DFT + External .milk Preset Engine'),
                          _infoRow('Active Route', '$outputDevice (${(sampleRate / 1000).toStringAsFixed(1)} kHz)'),
                        ],
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _catTile(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool showDivider = true,
  }) {
    return SubtleSpringTap(
      scaleDown: 0.985,
      onTap: onTap,
      child: Column(
        children: [
          ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0.08)],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: color.withValues(alpha: 0.30), width: 0.7),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            title: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
            trailing: const Icon(Icons.chevron_right_rounded, color: SwTheme.textMuted),
          ),
          if (showDivider)
            Divider(height: 1, indent: 70, endIndent: 16, color: Colors.white.withValues(alpha: 0.05)),
        ],
      ),
    );
  }

  String _seekLabel(SeekbarStyle s) => switch (s) {
        SeekbarStyle.ecg => 'Soundwave (Default)',
        SeekbarStyle.prism => 'Prism Center-Transform',
        SeekbarStyle.snake => 'Google Snake Squiggle',
        SeekbarStyle.wave => 'WaveSeekbar',
        SeekbarStyle.pill => 'Glow Pill',
        SeekbarStyle.normal => 'Classic Line',
      };

  String _libViewLabel(LibraryViewStyle s) => switch (s) {
        LibraryViewStyle.listArt => 'List with Album Art',
        LibraryViewStyle.listBasic => 'Basic List (No Art)',
        LibraryViewStyle.grid => '2-Column Cover Grid',
      };

  void _pickLibraryViewStyle(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: LibraryViewStyle.values.map((s) {
            return ListTile(
              leading: Icon(Icons.view_agenda_rounded, color: s == libraryViewStyle ? cs.primary : SwTheme.textSecondary),
              title: Text(_libViewLabel(s)),
              trailing: s == libraryViewStyle ? Icon(Icons.check_rounded, color: cs.primary) : null,
              onTap: () {
                onLibraryViewStyleChanged(s);
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _pickFolders(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.65,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Music Folders Filter', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.builder(
                    itemCount: allFolders.length,
                    itemBuilder: (_, i) {
                      final f = allFolders[i];
                      final enabled = !excludedFolders.contains(f);
                      return CheckboxListTile(
                        value: enabled,
                        activeColor: cs.primary,
                        title: Text(f.split('/').last, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(f, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: SwTheme.textSecondary)),
                        onChanged: (_) {
                          onToggleFolderExcluded(f);
                          setSheet(() {});
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _artLabel(AlbumArtStyle s) => switch (s) {
        AlbumArtStyle.animeFrame => 'Anime Luminous Frame',
        AlbumArtStyle.rounded => 'Rounded Card',
        AlbumArtStyle.vinyl => 'Vinyl Disc',
        AlbumArtStyle.circle => 'Circular Cover',
        AlbumArtStyle.sharp => 'Sharp Minimal',
      };

  String _visModeLabel(VisMode m) => switch (m) {
        VisMode.overshadow => 'Overshadow (65% over darkened cover)',
        VisMode.withAlbumArt => 'With Album Art (Rotating Disk)',
        VisMode.fullScreen => 'Full Screen (Auto-hide UI)',
      };

  void _pickVisMode(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: VisMode.values.map((m) {
            return ListTile(
              leading: Icon(Icons.auto_awesome_mosaic_rounded, color: m == visMode ? cs.primary : SwTheme.textSecondary),
              title: Text(_visModeLabel(m)),
              trailing: m == visMode ? Icon(Icons.check_rounded, color: cs.primary) : null,
              onTap: () {
                onVisModeChanged(m);
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _pickSeekbarStyle(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: SeekbarStyle.values.map((s) {
            return ListTile(
              leading: Icon(Icons.linear_scale_rounded, color: s == seekbarStyle ? cs.primary : SwTheme.textSecondary),
              title: Text(_seekLabel(s)),
              trailing: s == seekbarStyle ? Icon(Icons.check_rounded, color: cs.primary) : null,
              onTap: () {
                onSeekbarStyleChanged(s);
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _pickAlbumArtStyle(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: AlbumArtStyle.values.map((s) {
            return ListTile(
              leading: Icon(Icons.album_rounded, color: s == albumArtStyle ? cs.primary : SwTheme.textSecondary),
              title: Text(_artLabel(s)),
              trailing: s == albumArtStyle ? Icon(Icons.check_rounded, color: cs.primary) : null,
              onTap: () {
                onAlbumArtStyleChanged(s);
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _infoRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 128, child: Text(k, style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
}
