import 'package:flutter/material.dart';
import '../data/presets.dart';
import '../engine/player_state.dart';
import '../theme/soundwebs_theme.dart';
import '../widgets/eq_curve_painter.dart';
import '../widgets/rotary_knob.dart';

class EqTab extends StatelessWidget {
  final PlayerTelemetry telemetry;
  final bool masterEnabled;
  final String presetName;
  final double preamp;
  final List<double> bands;
  final bool toneEnabled;
  final double bass;
  final double treble;
  final double balance;
  final bool soundstageEnabled;
  final double stereoWidth;
  final bool limiterEnabled;
  final double limiterThreshold;
  final bool reverbEnabled;
  final double reverbRoom;
  final double reverbDamping;
  final double reverbMix;
  final double volumePercent;
  final double tempo;
  final bool monoEnabled;
  final bool globalDsp;
  final List<EqPreset> userPresets;
  final bool colorfulKnobs;

  final ValueChanged<bool> onMasterChanged;
  final ValueChanged<EqPreset> onPresetSelected;
  final VoidCallback onSavePreset;
  final ValueChanged<String> onDeleteUserPreset;
  final ValueChanged<double>? onTempoChanged;
  final ValueChanged<bool>? onMonoChanged;
  final ValueChanged<bool>? onGlobalDspChanged;
  final ValueChanged<double> onPreampChanged;
  final void Function(int band, double gain) onBandChanged;
  final ValueChanged<bool> onToneEnabledChanged;
  final ValueChanged<double> onBassChanged;
  final ValueChanged<double> onTrebleChanged;
  final ValueChanged<double> onBalanceChanged;
  final ValueChanged<bool> onSoundstageEnabledChanged;
  final ValueChanged<double> onStereoWidthChanged;
  final ValueChanged<bool> onLimiterEnabledChanged;
  final ValueChanged<double> onLimiterThresholdChanged;
  final ValueChanged<bool> onReverbEnabledChanged;
  final ValueChanged<double> onReverbRoomChanged;
  final ValueChanged<double> onReverbDampingChanged;
  final ValueChanged<double> onReverbMixChanged;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onOpenAutoEq;

  const EqTab({
    super.key,
    required this.telemetry,
    required this.masterEnabled,
    required this.presetName,
    required this.preamp,
    required this.bands,
    required this.toneEnabled,
    required this.bass,
    required this.treble,
    required this.balance,
    required this.soundstageEnabled,
    required this.stereoWidth,
    required this.limiterEnabled,
    required this.limiterThreshold,
    required this.reverbEnabled,
    required this.reverbRoom,
    required this.reverbDamping,
    required this.reverbMix,
    required this.volumePercent,
    this.tempo = 1.0,
    this.monoEnabled = false,
    this.globalDsp = false,
    this.userPresets = const [],
    this.colorfulKnobs = true,
    required this.onMasterChanged,
    required this.onPresetSelected,
    required this.onSavePreset,
    required this.onDeleteUserPreset,
    this.onTempoChanged,
    this.onMonoChanged,
    this.onGlobalDspChanged,
    required this.onPreampChanged,
    required this.onBandChanged,
    required this.onToneEnabledChanged,
    required this.onBassChanged,
    required this.onTrebleChanged,
    required this.onBalanceChanged,
    required this.onSoundstageEnabledChanged,
    required this.onStereoWidthChanged,
    required this.onLimiterEnabledChanged,
    required this.onLimiterThresholdChanged,
    required this.onReverbEnabledChanged,
    required this.onReverbRoomChanged,
    required this.onReverbDampingChanged,
    required this.onReverbMixChanged,
    required this.onVolumeChanged,
    required this.onOpenAutoEq,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 170),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Equalizer',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4),
              ),
              Row(
                children: [
                  SubtleSpringTap(
                    onTap: () => _openAdvancedEq(context),
                    child: GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      radius: 18,
                      child: Row(
                        children: [
                          Icon(Icons.tune_rounded, size: 15, color: cs.primary),
                          const SizedBox(width: 5),
                          const Text('Adv', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SubtleSpringTap(
                    onTap: onOpenAutoEq,
                    child: GlassSurface(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      radius: 18,
                      child: Row(
                        children: [
                          Icon(Icons.headphones_rounded, size: 15, color: cs.primary),
                          const SizedBox(width: 5),
                          const Text('AutoEQ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Switch(
                    value: masterEnabled,
                    activeColor: cs.primary,
                    onChanged: onMasterChanged,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          GlassSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      presetName,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.primary),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () => onPresetSelected(const EqPreset('Flat', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0])),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: SwTheme.surfaceGlass,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Text('Reset', style: TextStyle(fontSize: 11.5, color: SwTheme.textSecondary)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: onSavePreset,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add_rounded, size: 14, color: cs.primary),
                                const SizedBox(width: 3),
                                Text('Save', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cs.primary)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ListenableBuilder(
                  listenable: telemetry,
                  builder: (_, __) => EqCurveView(
                    gains: bands,
                    peakL: telemetry.peakL,
                    peakR: telemetry.peakR,
                    enabled: masterEnabled,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: userPresets.length + kSoundWebsPresets.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final isUser = i < userPresets.length;
                      final p = isUser ? userPresets[i] : kSoundWebsPresets[i - userPresets.length];
                      final selected = p.name == presetName;
                      return GestureDetector(
                        onTap: () => onPresetSelected(p),
                        onLongPress: isUser ? () => onDeleteUserPreset(p.name) : null,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                          decoration: BoxDecoration(
                            color: selected ? cs.primary.withValues(alpha: 0.22) : SwTheme.surfaceGlass,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isUser) ...[
                                Icon(Icons.star_rounded, size: 12, color: selected ? cs.primary : SwTheme.textSecondary),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                p.name,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: selected ? cs.primary : SwTheme.textSecondary,
                                ),
                              ),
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
          const SizedBox(height: 14),

          GlassSurface(
            child: Column(
              children: [
                Row(
                  children: [
                    const Text('Preamp', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                    Expanded(
                      child: Slider(
                        min: -15,
                        max: 15,
                        value: preamp,
                        activeColor: cs.primary,
                        inactiveColor: Colors.white.withValues(alpha: 0.08),
                        onChanged: onPreampChanged,
                      ),
                    ),
                    SizedBox(
                      width: 56,
                      child: Text(
                        '${preamp >= 0 ? '+' : ''}${preamp.toStringAsFixed(1)} dB',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 175,
                  child: Row(
                    children: List.generate(10, (i) {
                      return Expanded(
                        child: Column(
                          children: [
                            Text(bands[i].toStringAsFixed(0), style: const TextStyle(fontSize: 10, color: SwTheme.textSecondary)),
                            Expanded(
                              child: RotatedBox(
                                quarterTurns: 3,
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 3,
                                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                  ),
                                  child: Slider(
                                    min: -15,
                                    max: 15,
                                    value: bands[i],
                                    activeColor: cs.primary,
                                    inactiveColor: Colors.white.withValues(alpha: 0.08),
                                    onChanged: (v) => onBandChanged(i, v),
                                  ),
                                ),
                              ),
                            ),
                            Text(kEqBandLabels[i], style: const TextStyle(fontSize: 10, color: SwTheme.textMuted)),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          GlassSurface(
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Tone', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    Switch(value: toneEnabled, activeColor: cs.primary, onChanged: onToneEnabledChanged),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    RotaryKnob(label: 'Bass', value: bass, min: 0, max: 100, defaultValue: 50, colorfulArcs: colorfulKnobs, valueLabel: (v) => '${v.round()}%', onChanged: onBassChanged),
                    RotaryKnob(label: 'Treble', value: treble, min: 0, max: 100, defaultValue: 50, colorfulArcs: colorfulKnobs, valueLabel: (v) => '${v.round()}%', onChanged: onTrebleChanged),
                    RotaryKnob(label: 'Balance', value: balance, min: -100, max: 100, defaultValue: 0, colorfulArcs: colorfulKnobs, valueLabel: (v) => v.abs() < 2 ? 'Center' : (v < 0 ? 'L${(-v).round()}' : 'R${v.round()}'), onChanged: onBalanceChanged),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          GlassSurface(
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Soundstage & Limiter', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    Switch(value: soundstageEnabled, activeColor: cs.primary, onChanged: onSoundstageEnabledChanged),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    RotaryKnob(label: 'Volume', value: volumePercent, min: 0, max: 100, defaultValue: 75, colorfulArcs: colorfulKnobs, valueLabel: (v) => '${v.round()}%', onChanged: onVolumeChanged),
                    RotaryKnob(label: 'Width', value: stereoWidth, min: 0, max: 1000, defaultValue: 500, colorfulArcs: colorfulKnobs, valueLabel: (v) => '${(v / 500).toStringAsFixed(1)}x', onChanged: onStereoWidthChanged),
                    RotaryKnob(label: 'Limiter', value: limiterThreshold, min: -12, max: 0, defaultValue: -1, colorfulArcs: colorfulKnobs, valueLabel: (v) => '${v.toStringAsFixed(1)} dB', onChanged: onLimiterThresholdChanged),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Soft Anti-Clipping Limiter', style: TextStyle(fontSize: 14)),
                  value: limiterEnabled,
                  activeColor: cs.primary,
                  onChanged: onLimiterEnabledChanged,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          GlassSurface(
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Reverb', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    Switch(value: reverbEnabled, activeColor: cs.primary, onChanged: onReverbEnabledChanged),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    RotaryKnob(label: 'Room', value: reverbRoom, min: 0, max: 100, defaultValue: 45, colorfulArcs: colorfulKnobs, valueLabel: (v) => '${v.round()}%', onChanged: onReverbRoomChanged),
                    RotaryKnob(label: 'Damping', value: reverbDamping, min: 0, max: 100, defaultValue: 40, colorfulArcs: colorfulKnobs, valueLabel: (v) => '${v.round()}%', onChanged: onReverbDampingChanged),
                    RotaryKnob(label: 'Mix', value: reverbMix, min: 0, max: 100, defaultValue: 22, colorfulArcs: colorfulKnobs, valueLabel: (v) => '${v.round()}%', onChanged: onReverbMixChanged),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openAdvancedEq(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          backgroundColor: SwTheme.canvas,
          appBar: AppBar(
            backgroundColor: SwTheme.canvas,
            elevation: 0,
            title: const Text('Advanced EQ & DSP', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
            children: [
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('LIVE SIGNAL TELEMETRY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                    const SizedBox(height: 10),
                    ListenableBuilder(
                      listenable: telemetry,
                      builder: (_, __) => Column(
                        children: [
                          _meterBar('L', telemetry.peakL, cs),
                          const SizedBox(height: 8),
                          _meterBar('R', telemetry.peakR, cs),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Sample Rate: ${(telemetry.sampleRate / 1000).toStringAsFixed(1)} kHz', style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                              Text(telemetry.isPlaying ? 'ACTIVE STREAM' : 'IDLE', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cs.primary)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              GlassSurface(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('System-Wide Global DSP'),
                      subtitle: const Text('Attach Android Equalizer, BassBoost & Virtualizer to external media', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                      value: globalDsp,
                      activeColor: cs.primary,
                      onChanged: (v) {
                        onGlobalDspChanged?.call(v);
                        Navigator.pop(ctx);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Soft Anti-Clipping Limiter'),
                      subtitle: Text('Threshold: ${limiterThreshold.toStringAsFixed(1)} dB', style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                      value: limiterEnabled,
                      activeColor: cs.primary,
                      onChanged: (v) {
                        onLimiterEnabledChanged(v);
                        Navigator.pop(ctx);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mono Downmix'),
                      subtitle: const Text('Sum Left + Right channels cleanly', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                      value: monoEnabled,
                      activeColor: cs.primary,
                      onChanged: (v) {
                        onMonoChanged?.call(v);
                        Navigator.pop(ctx);
                      },
                    ),
                    if (onTempoChanged != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Playback Tempo / Speed'),
                        subtitle: Slider(
                          min: 0.5,
                          max: 2.0,
                          divisions: 30,
                          value: tempo,
                          activeColor: cs.primary,
                          onChanged: onTempoChanged,
                        ),
                        trailing: Text('${tempo.toStringAsFixed(2)}x', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _meterBar(String ch, double level, ColorScheme cs) {
    final norm = level.clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(width: 18, child: Text(ch, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SwTheme.textSecondary))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: norm,
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation(norm > 0.88 ? const Color(0xFFFF5555) : cs.primary),
            ),
          ),
        ),
      ],
    );
  }
}
