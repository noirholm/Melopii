import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/presets.dart';
import '../engine/player_state.dart';
import '../theme/melopii_theme.dart';
import '../widgets/eq_curve_painter.dart';
import '../widgets/rotary_knob.dart';
import '../widgets/sw_menu.dart';

class EqTab extends StatefulWidget {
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
  final double virtualization;
  final bool limiterEnabled;
  final double limiterThreshold;
  final bool reverbEnabled;
  final double reverbRoom;
  final double reverbDamping;
  final double reverbPreDelay;
  final double reverbWidth;
  final double reverbEchoDecay;
  final double reverbMix;
  final double rotation3d;
  final double pitchSemitones;
  final double loudness;
  final bool soundBoost;
  final bool soundOptimize;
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
  final ValueChanged<double>? onVirtualizationChanged;
  final ValueChanged<bool> onLimiterEnabledChanged;
  final ValueChanged<double> onLimiterThresholdChanged;
  final ValueChanged<bool> onReverbEnabledChanged;
  final ValueChanged<double> onReverbRoomChanged;
  final ValueChanged<double> onReverbDampingChanged;
  final ValueChanged<double>? onReverbPreDelayChanged;
  final ValueChanged<double>? onReverbWidthChanged;
  final ValueChanged<double>? onReverbEchoDecayChanged;
  final ValueChanged<double> onReverbMixChanged;
  final ValueChanged<double>? onRotation3dChanged;
  final ValueChanged<double>? onPitchChanged;
  final ValueChanged<double>? onLoudnessChanged;
  final ValueChanged<bool>? onSoundBoostChanged;
  final ValueChanged<bool>? onSoundOptimizeChanged;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback? onResetToneAndVolume;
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
    this.virtualization = 0.0,
    required this.limiterEnabled,
    required this.limiterThreshold,
    required this.reverbEnabled,
    required this.reverbRoom,
    required this.reverbDamping,
    this.reverbPreDelay = 18.0,
    this.reverbWidth = 75.0,
    this.reverbEchoDecay = 30.0,
    required this.reverbMix,
    this.rotation3d = 0.0,
    this.pitchSemitones = 0.0,
    this.loudness = 0.0,
    this.soundBoost = false,
    this.soundOptimize = false,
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
    this.onVirtualizationChanged,
    required this.onLimiterEnabledChanged,
    required this.onLimiterThresholdChanged,
    required this.onReverbEnabledChanged,
    required this.onReverbRoomChanged,
    required this.onReverbDampingChanged,
    this.onReverbPreDelayChanged,
    this.onReverbWidthChanged,
    this.onReverbEchoDecayChanged,
    required this.onReverbMixChanged,
    this.onRotation3dChanged,
    this.onPitchChanged,
    this.onLoudnessChanged,
    this.onSoundBoostChanged,
    this.onSoundOptimizeChanged,
    required this.onVolumeChanged,
    this.onResetToneAndVolume,
    required this.onOpenAutoEq,
  });

  @override
  State<EqTab> createState() => _EqTabState();
}

class _EqTabState extends State<EqTab> {
  int _subPage = 0; // 0: Equalizer, 1: Decks & FX
  int _eqViewMode = 0; // 0: 10-Band, 1: 15-Band, 2: Parametric
  int _paramBand = 0;
  double _paramQ = 1.41;

  static const _k15Labels = [
    '25', '40', '62', '100', '160', '250', '400', '630', '1k', '1.6k', '2.5k', '4k', '6.3k', '10k', '16k'
  ];

  Future<void> _openPresetsDropdown(BuildContext btnCtx) async {
    final box = btnCtx.findRenderObject() as RenderBox;
    final pos = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.of(btnCtx).size;
    final all = [...widget.userPresets, ...kSoundWebsPresets];
    final items = <SwMenuOption<String>>[
      const SwMenuOption(value: '__save__', label: 'Save Current Preset', icon: Icons.add_circle_outline_rounded),
      for (final p in all)
        SwMenuOption(
          value: p.name,
          label: p.name,
          icon: widget.userPresets.any((u) => u.name == p.name) ? Icons.star_rounded : Icons.graphic_eq_rounded,
          selected: p.name == widget.presetName,
        ),
    ];
    final chosen = await showSwMenu<String>(
      context: btnCtx,
      position: RelativeRect.fromLTRB(
        pos.dx,
        pos.dy + box.size.height + 6,
        screen.width - pos.dx - box.size.width,
        0,
      ),
      items: items,
    );
    if (chosen == null) return;
    if (chosen == '__save__') {
      widget.onSavePreset();
      return;
    }
    final match = all.where((p) => p.name == chosen);
    if (match.isNotEmpty) {
      widget.onPresetSelected(match.first);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
            child: Row(
              children: [
                const Text(
                  'Equalizer',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4),
                ),
                const Spacer(),
                // Presets Dropdown Menu Pill on top right of EQ toggles
                Builder(
                  builder: (btnCtx) => SubtleSpringTap(
                    onTap: () => _openPresetsDropdown(btnCtx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.tune_rounded, size: 14, color: cs.primary),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 88),
                            child: Text(
                              widget.presetName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: cs.primary),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SubtleSpringTap(
                  onTap: widget.onOpenAutoEq,
                  child: GlassSurface(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    radius: 18,
                    child: Row(
                      children: [
                        Icon(Icons.headphones_rounded, size: 14, color: cs.primary),
                        const SizedBox(width: 4),
                        const Text('AutoEQ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Switch(
                  value: widget.masterEnabled,
                  activeColor: cs.primary,
                  onChanged: widget.onMasterChanged,
                ),
              ],
            ),
          ),

          // Two-Tab Switcher: Equalizer | Decks & FX
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  _tabButton('Equalizer', Icons.equalizer_rounded, 0, cs),
                  _tabButton('Decks & FX', Icons.album_rounded, 1, cs),
                ],
              ),
            ),
          ),

          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: const Interval(0.32, 1.0, curve: Curves.easeOutCubic),
              switchOutCurve: const Interval(0.0, 0.36, curve: Curves.easeInCubic),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
                  child: child,
                ),
              ),
              child: _subPage == 0
                  ? _buildMainEqPage(cs)
                  : _buildDecksAndFxPage(cs),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, IconData icon, int index, ColorScheme cs) {
    final active = _subPage == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_subPage != index) {
            HapticFeedback.selectionClick();
            setState(() => _subPage = index);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutQuart,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? cs.primary.withValues(alpha: 0.22) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: active ? cs.primary : SwTheme.textSecondary),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: active ? cs.primary : SwTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMainEqPage(ColorScheme cs) {
    return ListView(
      key: const ValueKey('eq_page_0'),
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 175),
      children: [
        // Cute Alive Reactive Equalizer Visualizer Card
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 15, color: cs.primary),
                      const SizedBox(width: 6),
                      Text(
                        widget.presetName,
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: cs.primary),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () => widget.onPresetSelected(const EqPreset('Flat', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0])),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: SwTheme.surfaceGlass,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text('Reset EQ', style: TextStyle(fontSize: 11.5, color: SwTheme.textSecondary)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: widget.onSavePreset,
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
              const SizedBox(height: 10),
              ListenableBuilder(
                listenable: widget.telemetry,
                builder: (_, __) => EqCurveView(
                  gains: widget.bands,
                  spectrum: widget.telemetry.spectrum,
                  peakL: widget.telemetry.peakL,
                  peakR: widget.telemetry.peakR,
                  phase: widget.telemetry.visPhase,
                  enabled: widget.masterEnabled,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 10-Band / 15-Band / Parametric Equalizer + Preamp
        GlassSurface(
          child: Column(
            children: [
              Row(
                children: [
                  const Text('Mode', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                  const Spacer(),
                  for (final (mIdx, mLabel) in [(0, '10-Band'), (1, '15-Band'), (2, 'Parametric')])
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _eqViewMode = mIdx);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: _eqViewMode == mIdx ? cs.primary.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            mLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _eqViewMode == mIdx ? cs.primary : SwTheme.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Text('Preamp', style: TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                  Expanded(
                    child: Slider(
                      min: -15,
                      max: 15,
                      value: widget.preamp,
                      activeColor: cs.primary,
                      inactiveColor: Colors.white.withValues(alpha: 0.08),
                      onChanged: widget.onPreampChanged,
                    ),
                  ),
                  SizedBox(
                    width: 56,
                    child: Text(
                      '${widget.preamp >= 0 ? '+' : ''}${widget.preamp.toStringAsFixed(1)} dB',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (_eqViewMode == 0)
                SizedBox(
                  height: 175,
                  child: Row(
                    children: List.generate(10, (i) {
                      return Expanded(
                        child: Column(
                          children: [
                            Text(widget.bands[i].toStringAsFixed(0), style: const TextStyle(fontSize: 10, color: SwTheme.textSecondary)),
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
                                    value: widget.bands[i],
                                    activeColor: cs.primary,
                                    inactiveColor: Colors.white.withValues(alpha: 0.08),
                                    onChanged: (v) => widget.onBandChanged(i, v),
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
                )
              else if (_eqViewMode == 1)
                SizedBox(
                  height: 175,
                  child: Row(
                    children: List.generate(15, (i) {
                      final mappedPos = (i / 14.0) * 9.0;
                      final i0 = mappedPos.floor().clamp(0, 9);
                      final i1 = mappedPos.ceil().clamp(0, 9);
                      final frac = mappedPos - i0;
                      final val = (widget.bands[i0] * (1.0 - frac) + widget.bands[i1] * frac).clamp(-15.0, 15.0);
                      return Expanded(
                        child: Column(
                          children: [
                            Text(val.toStringAsFixed(0), style: const TextStyle(fontSize: 9, color: SwTheme.textSecondary)),
                            Expanded(
                              child: RotatedBox(
                                quarterTurns: 3,
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 2.5,
                                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                                  ),
                                  child: Slider(
                                    min: -15,
                                    max: 15,
                                    value: val,
                                    activeColor: cs.primary,
                                    inactiveColor: Colors.white.withValues(alpha: 0.08),
                                    onChanged: (v) {
                                      if (i0 == i1) {
                                        widget.onBandChanged(i0, v);
                                      } else {
                                        widget.onBandChanged(i0, (widget.bands[i0] * frac + v * (1.0 - frac)).clamp(-15.0, 15.0));
                                        widget.onBandChanged(i1, (widget.bands[i1] * (1.0 - frac) + v * frac).clamp(-15.0, 15.0));
                                      }
                                    },
                                  ),
                                ),
                              ),
                            ),
                            Text(_k15Labels[i], style: const TextStyle(fontSize: 8.5, color: SwTheme.textMuted)),
                          ],
                        ),
                      );
                    }),
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: List.generate(10, (i) {
                        final sel = _paramBand == i;
                        return GestureDetector(
                          onTap: () => setState(() => _paramBand = i),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: sel ? cs.primary.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${kEqBandLabels[i]} (${widget.bands[i].toStringAsFixed(1)}dB)',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: sel ? cs.primary : SwTheme.textSecondary),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const SizedBox(width: 60, child: Text('Gain', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                        Expanded(
                          child: Slider(
                            min: -15,
                            max: 15,
                            value: widget.bands[_paramBand],
                            activeColor: cs.primary,
                            onChanged: (v) => widget.onBandChanged(_paramBand, v),
                          ),
                        ),
                        SizedBox(
                          width: 58,
                          child: Text(
                            '${widget.bands[_paramBand] >= 0 ? '+' : ''}${widget.bands[_paramBand].toStringAsFixed(1)} dB',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        const SizedBox(width: 60, child: Text('Q-Width', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                        Expanded(
                          child: Slider(
                            min: 0.5,
                            max: 4.0,
                            value: _paramQ,
                            activeColor: cs.secondary,
                            onChanged: (v) => setState(() => _paramQ = v),
                          ),
                        ),
                        SizedBox(
                          width: 58,
                          child: Text(
                            _paramQ.toStringAsFixed(2),
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.secondary),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Bass, Treble, Volume Knobs + Reset Button + Limit Switch
        GlassSurface(
          child: Column(
            children: [
              Row(
                children: [
                  const Text('Tone & Output', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  SubtleSpringTap(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      if (widget.onResetToneAndVolume != null) {
                        widget.onResetToneAndVolume!();
                      } else {
                        widget.onBassChanged(50.0);
                        widget.onTrebleChanged(50.0);
                        widget.onVolumeChanged(75.0);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: SwTheme.surfaceGlass,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.refresh_rounded, size: 13, color: SwTheme.textSecondary),
                          SizedBox(width: 4),
                          Text('Reset', style: TextStyle(fontSize: 11.5, color: SwTheme.textSecondary, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: widget.toneEnabled,
                    activeColor: cs.primary,
                    onChanged: widget.onToneEnabledChanged,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  RotaryKnob(
                    label: 'Bass',
                    value: widget.bass,
                    min: 0,
                    max: 100,
                    defaultValue: 50,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: widget.onBassChanged,
                  ),
                  RotaryKnob(
                    label: 'Treble',
                    value: widget.treble,
                    min: 0,
                    max: 100,
                    defaultValue: 50,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: widget.onTrebleChanged,
                  ),
                  RotaryKnob(
                    label: 'Volume',
                    value: widget.volumePercent,
                    min: 0,
                    max: 100,
                    defaultValue: 75,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: widget.onVolumeChanged,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Limit (Anti-Clipping)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                subtitle: Text(
                  'Threshold ${widget.limiterThreshold.toStringAsFixed(1)} dB',
                  style: const TextStyle(fontSize: 11.5, color: SwTheme.textMuted),
                ),
                value: widget.limiterEnabled,
                activeColor: cs.primary,
                onChanged: widget.onLimiterEnabledChanged,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDecksAndFxPage(ColorScheme cs) {
    return ListView(
      key: const ValueKey('eq_page_1'),
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 175),
      children: [
        // 1. Master Deck: Balance, Virtualization (Echoic/Angelic), Tempo
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('MASTER DECK', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                  Switch(
                    value: widget.soundstageEnabled,
                    activeColor: cs.primary,
                    onChanged: widget.onSoundstageEnabledChanged,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  RotaryKnob(
                    label: 'Balance',
                    value: widget.balance,
                    min: -100,
                    max: 100,
                    defaultValue: 0,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => v.abs() < 2 ? 'Center' : (v < 0 ? 'L${(-v).round()}' : 'R${v.round()}'),
                    onChanged: widget.onBalanceChanged,
                  ),
                  RotaryKnob(
                    label: 'Virtualize',
                    value: widget.virtualization,
                    min: 0,
                    max: 100,
                    defaultValue: 0,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: (v) => widget.onVirtualizationChanged?.call(v),
                  ),
                  RotaryKnob(
                    label: 'Tempo',
                    value: widget.tempo,
                    min: 0.5,
                    max: 2.0,
                    defaultValue: 1.0,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.toStringAsFixed(2)}x',
                    onChanged: (v) => widget.onTempoChanged?.call(v),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Reverb Deck: 6 Main Knobs for Reverb & Echo
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('REVERB DECK', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                  Switch(
                    value: widget.reverbEnabled,
                    activeColor: cs.primary,
                    onChanged: widget.onReverbEnabledChanged,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  RotaryKnob(
                    label: 'Room Size',
                    value: widget.reverbRoom,
                    min: 0,
                    max: 100,
                    defaultValue: 45,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: widget.onReverbRoomChanged,
                  ),
                  RotaryKnob(
                    label: 'Damping',
                    value: widget.reverbDamping,
                    min: 0,
                    max: 100,
                    defaultValue: 40,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: widget.onReverbDampingChanged,
                  ),
                  RotaryKnob(
                    label: 'Pre-Delay',
                    value: widget.reverbPreDelay,
                    min: 0,
                    max: 150,
                    defaultValue: 18,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}ms',
                    onChanged: (v) => widget.onReverbPreDelayChanged?.call(v),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  RotaryKnob(
                    label: 'Width',
                    value: widget.reverbWidth,
                    min: 0,
                    max: 100,
                    defaultValue: 75,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: (v) => widget.onReverbWidthChanged?.call(v),
                  ),
                  RotaryKnob(
                    label: 'Echo Decay',
                    value: widget.reverbEchoDecay,
                    min: 0,
                    max: 100,
                    defaultValue: 30,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: (v) => widget.onReverbEchoDecayChanged?.call(v),
                  ),
                  RotaryKnob(
                    label: 'Wet Mix',
                    value: widget.reverbMix,
                    min: 0,
                    max: 100,
                    defaultValue: 22,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: widget.onReverbMixChanged,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Advanced Deck: 3D Rotation, Pitch, Loudness
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ADVANCED DECK', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  RotaryKnob(
                    label: '3D Rotate',
                    value: widget.rotation3d,
                    min: 0,
                    max: 100,
                    defaultValue: 0,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: (v) => widget.onRotation3dChanged?.call(v),
                  ),
                  RotaryKnob(
                    label: 'Pitch',
                    value: widget.pitchSemitones,
                    min: -12,
                    max: 12,
                    defaultValue: 0,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}st',
                    onChanged: (v) => widget.onPitchChanged?.call(v),
                  ),
                  RotaryKnob(
                    label: 'Loudness',
                    value: widget.loudness,
                    min: 0,
                    max: 100,
                    defaultValue: 0,
                    colorfulArcs: widget.colorfulKnobs,
                    valueLabel: (v) => '${v.round()}%',
                    onChanged: (v) => widget.onLoudnessChanged?.call(v),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Sound Boost & Sound Optimize Toggles + Live Signal
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SOUND ENHANCEMENT', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sound Boost', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                subtitle: const Text(
                  'Clean upward gain with soft-saturation protection (no clipping)',
                  style: TextStyle(fontSize: 11.5, color: SwTheme.textMuted),
                ),
                value: widget.soundBoost,
                activeColor: cs.primary,
                onChanged: (v) => widget.onSoundBoostChanged?.call(v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sound Optimize', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                subtitle: const Text(
                  'Sub-sonic rumble cut, anti-mud balance & air clarity polish',
                  style: TextStyle(fontSize: 11.5, color: SwTheme.textMuted),
                ),
                value: widget.soundOptimize,
                activeColor: cs.primary,
                onChanged: (v) => widget.onSoundOptimizeChanged?.call(v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mono Mix', style: TextStyle(fontSize: 14)),
                value: widget.monoEnabled,
                activeColor: cs.primary,
                onChanged: widget.onMonoChanged,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Global System DSP', style: TextStyle(fontSize: 14)),
                value: widget.globalDsp,
                activeColor: cs.primary,
                onChanged: widget.onGlobalDspChanged,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
