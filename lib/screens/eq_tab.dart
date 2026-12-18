import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/languages_regions.dart';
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
  final double distance3d;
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
  final String languageCode;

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
  final ValueChanged<double>? onDistance3dChanged;
  final ValueChanged<double>? onPitchChanged;
  final ValueChanged<double>? onLoudnessChanged;
  final ValueChanged<bool>? onSoundBoostChanged;
  final ValueChanged<bool>? onSoundOptimizeChanged;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback? onResetToneAndVolume;
  final VoidCallback onOpenAutoEq;
  final VoidCallback? onSwipePrevTab;
  final VoidCallback? onSwipeNextTab;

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
    this.distance3d = 55.0,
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
    this.languageCode = 'en',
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
    this.onDistance3dChanged,
    this.onPitchChanged,
    this.onLoudnessChanged,
    this.onSoundBoostChanged,
    this.onSoundOptimizeChanged,
    required this.onVolumeChanged,
    this.onResetToneAndVolume,
    required this.onOpenAutoEq,
    this.onSwipePrevTab,
    this.onSwipeNextTab,
  });

  @override
  State<EqTab> createState() => _EqTabState();
}

class _EqTabState extends State<EqTab> {
  int _subPage = 0; // 0: Equalizer, 1: Decks & FX
  late final PageController _eqPageCtrl;
  bool _advDeckEnabled = true;
  int _eqViewMode = 0; // 0: 10-Band, 1: 15-Band, 2: Parametric
  int _paramBand = 0;
  double _paramQ = 1.41;
  double _edgeOverscroll = 0.0;
  bool _edgeSwipeTriggered = false;

  @override
  void initState() {
    super.initState();
    _eqPageCtrl = PageController(initialPage: _subPage);
  }

  @override
  void dispose() {
    _eqPageCtrl.dispose();
    super.dispose();
  }

  void _toggleSubPage([int? target]) {
    final next = target ?? (_subPage == 0 ? 1 : 0);
    if (next == _subPage) return;
    HapticFeedback.selectionClick();
    setState(() => _subPage = next);
    _eqPageCtrl.animateToPage(
      next,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _cuteMasterPowerButton(bool value, ValueChanged<bool> onChanged, Color accent) {
    return SubtleSpringTap(
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          gradient: value
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [accent, Color.lerp(accent, const Color(0xFFFF8FAB), 0.35)!],
                )
              : null,
          color: value ? null : Colors.white.withValues(alpha: 0.09),
          boxShadow: value
              ? [BoxShadow(color: accent.withValues(alpha: 0.42), blurRadius: 14)]
              : null,
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.power_settings_new_rounded,
          size: 21,
          color: value ? Colors.black : SwTheme.textMuted,
        ),
      ),
    );
  }

  Widget _cutePowerToggle(bool value, ValueChanged<bool> onChanged, Color accent) {
    return SubtleSpringTap(
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        width: 52,
        height: 30,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: value
              ? LinearGradient(colors: [accent, Color.lerp(accent, const Color(0xFFFF8FAB), 0.35)!])
              : null,
          color: value ? null : Colors.white.withValues(alpha: 0.10),
          boxShadow: value
              ? [BoxShadow(color: accent.withValues(alpha: 0.38), blurRadius: 12)]
              : null,
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutBack,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 4)],
            ),
            child: Icon(
              value ? Icons.power_settings_new_rounded : Icons.circle_outlined,
              size: 13,
              color: value ? accent : SwTheme.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _knobSlot(Widget knob) => knob;

  Widget _knobGrid(List<Widget> knobs) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < knobs.length; i += 2) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (i + 1 < knobs.length) ...[
                Expanded(child: Center(child: knobs[i])),
                const SizedBox(width: 12),
                Expanded(child: Center(child: knobs[i + 1])),
              ] else
                Center(child: knobs[i]),
            ],
          ),
          if (i + 2 < knobs.length) const SizedBox(height: 16),
        ],
      ],
    );
  }
  Widget _deckResetPill(VoidCallback onTap) {
    return SubtleSpringTap(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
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
    );
  }

  static const _k15Labels = [
    '25', '40', '62', '100', '160', '250', '400', '630', '1k', '1.6k', '2.5k', '4k', '6.3k', '10k', '16k'
  ];

  Future<void> _openPresetsDropdown(BuildContext btnCtx) async {
    final box = btnCtx.findRenderObject() as RenderBox;
    final pos = box.localToGlobal(Offset.zero);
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
      maxHeight: 300,
      position: RelativeRect.fromLTRB(
        pos.dx,
        pos.dy + box.size.height + 6,
        0,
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
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    MelopiiL10n.label(widget.languageCode, 'equalizer'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      shadows: [Shadow(color: cs.primary.withValues(alpha: 0.24), blurRadius: 12)],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SubtleSpringTap(
                  onTap: () => _toggleSubPage(),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: _subPage == 1
                          ? cs.primary.withValues(alpha: 0.24)
                          : Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: _subPage == 1
                          ? [BoxShadow(color: cs.primary.withValues(alpha: 0.25), blurRadius: 12)]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _subPage == 1 ? Icons.equalizer_rounded : Icons.auto_awesome_rounded,
                          size: 14,
                          color: _subPage == 1 ? cs.primary : SwTheme.textPrimary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _subPage == 1 ? 'EQ' : MelopiiL10n.label(widget.languageCode, 'advanced'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _subPage == 1 ? cs.primary : SwTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SubtleSpringTap(
                  onTap: widget.onOpenAutoEq,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.headphones_rounded, size: 13, color: cs.primary),
                        const SizedBox(width: 4),
                        const Text('AutoEQ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _cuteMasterPowerButton(widget.masterEnabled, widget.onMasterChanged, cs.primary),
              ],
            ),
          ),

          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n is ScrollStartNotification) {
                  _edgeOverscroll = 0.0;
                  _edgeSwipeTriggered = false;
                } else if (n is OverscrollNotification && !_edgeSwipeTriggered) {
                  _edgeOverscroll += n.overscroll;
                  if (_subPage == 0 && _edgeOverscroll < -24.0) {
                    _edgeSwipeTriggered = true;
                    widget.onSwipePrevTab?.call();
                  } else if (_subPage == 1 && _edgeOverscroll > 24.0) {
                    _edgeSwipeTriggered = true;
                    widget.onSwipeNextTab?.call();
                  }
                } else if (n is ScrollEndNotification) {
                  _edgeOverscroll = 0.0;
                  _edgeSwipeTriggered = false;
                }
                return false;
              },
              child: PageView.builder(
              controller: _eqPageCtrl,
              physics: const ClampingScrollPhysics(),
              onPageChanged: (p) => setState(() => _subPage = p),
              itemCount: 2,
              itemBuilder: (_, idx) {
                final page = idx == 0 ? _buildMainEqPage(cs) : _buildDecksAndFxPage(cs);
                return AnimatedBuilder(
                  animation: _eqPageCtrl,
                  builder: (_, child) {
                    final cur = _eqPageCtrl.hasClients && _eqPageCtrl.position.haveDimensions
                        ? (_eqPageCtrl.page ?? _subPage.toDouble())
                        : _subPage.toDouble();
                    final dist = (cur - idx).abs().clamp(0.0, 1.0);
                    return Transform.scale(
                      scale: 1.0 - dist * 0.07,
                      child: Opacity(opacity: (1.0 - dist * 0.45).clamp(0.0, 1.0), child: child),
                    );
                  },
                  child: page,
                );
              },
            ),
            ),
          ),
        ],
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
                  Builder(
                    builder: (btnCtx) => SubtleSpringTap(
                      onTap: () => _openPresetsDropdown(btnCtx),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.tune_rounded, size: 13, color: cs.primary),
                            const SizedBox(width: 5),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 112),
                              child: Text(
                                widget.presetName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: cs.primary),
                          ],
                        ),
                      ),
                    ),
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
                  _cutePowerToggle(widget.toneEnabled, widget.onToneEnabledChanged, const Color(0xFFFF8FAB)),
                ],
              ),
              const SizedBox(height: 10),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: widget.toneEnabled ? 1.0 : 0.35,
                child: IgnorePointer(
                  ignoring: !widget.toneEnabled,
                  child: Column(
                    children: [
                      _knobGrid([
                        _knobSlot(RotaryKnob(
                          label: 'Bass',
                          value: widget.bass,
                          min: 0,
                          max: 100,
                          defaultValue: 50,
                          colorfulArcs: widget.colorfulKnobs,
                          animeColor: const Color(0xFFFF8FAB),
                          valueLabel: (v) => '${v.round()}%',
                          onChanged: widget.onBassChanged,
                        )),
                        _knobSlot(RotaryKnob(
                          label: 'Treble',
                          value: widget.treble,
                          min: 0,
                          max: 100,
                          defaultValue: 50,
                          colorfulArcs: widget.colorfulKnobs,
                          animeColor: const Color(0xFF72EFDD),
                          valueLabel: (v) => '${v.round()}%',
                          onChanged: widget.onTrebleChanged,
                        )),
                        _knobSlot(RotaryKnob(
                          label: 'Volume',
                          value: widget.volumePercent,
                          min: 0,
                          max: 100,
                          defaultValue: 75,
                          colorfulArcs: widget.colorfulKnobs,
                          animeColor: const Color(0xFFC77DFF),
                          valueLabel: (v) => '${v.round()}%',
                          onChanged: widget.onVolumeChanged,
                        )),
                      ]),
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
                children: [
                  Text('MASTER DECK', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                  const Spacer(),
                  _deckResetPill(() {
                    widget.onBalanceChanged(0);
                    widget.onVirtualizationChanged?.call(0);
                    widget.onTempoChanged?.call(1.0);
                  }),
                  const SizedBox(width: 8),
                  _cutePowerToggle(widget.soundstageEnabled, widget.onSoundstageEnabledChanged, const Color(0xFF72EFDD)),
                ],
              ),
              const SizedBox(height: 10),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: widget.soundstageEnabled ? 1.0 : 0.35,
                child: IgnorePointer(
                  ignoring: !widget.soundstageEnabled,
                  child: _knobGrid([
                    _knobSlot(RotaryKnob(
                      label: 'Balance',
                      value: widget.balance,
                      min: -100,
                      max: 100,
                      defaultValue: 0,
                      colorfulArcs: widget.colorfulKnobs,
                      animeColor: const Color(0xFF72EFDD),
                      valueLabel: (v) => v.abs() < 2 ? 'Center' : (v < 0 ? 'L${(-v).round()}' : 'R${v.round()}'),
                      onChanged: widget.onBalanceChanged,
                    )),
                    _knobSlot(RotaryKnob(
                      label: 'Virtualize',
                      value: widget.virtualization,
                      min: 0,
                      max: 100,
                      defaultValue: 0,
                      colorfulArcs: widget.colorfulKnobs,
                      animeColor: const Color(0xFFC77DFF),
                      valueLabel: (v) => '${v.round()}%',
                      onChanged: (v) => widget.onVirtualizationChanged?.call(v),
                    )),
                    _knobSlot(RotaryKnob(
                      label: 'Tempo',
                      value: widget.tempo,
                      min: 0.5,
                      max: 2.0,
                      defaultValue: 1.0,
                      colorfulArcs: widget.colorfulKnobs,
                      animeColor: const Color(0xFFFFB5A7),
                      valueLabel: (v) => '${v.toStringAsFixed(2)}x',
                      onChanged: (v) => widget.onTempoChanged?.call(v),
                    )),
                  ]),
                ),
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
                children: [
                  Text('REVERB DECK', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                  const Spacer(),
                  _deckResetPill(() {
                    widget.onReverbRoomChanged(45);
                    widget.onReverbDampingChanged(40);
                    widget.onReverbPreDelayChanged?.call(18);
                    widget.onReverbWidthChanged?.call(75);
                    widget.onReverbEchoDecayChanged?.call(30);
                    widget.onReverbMixChanged(22);
                  }),
                  const SizedBox(width: 8),
                  _cutePowerToggle(widget.reverbEnabled, widget.onReverbEnabledChanged, const Color(0xFFC77DFF)),
                ],
              ),
              const SizedBox(height: 10),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: widget.reverbEnabled ? 1.0 : 0.35,
                child: IgnorePointer(
                  ignoring: !widget.reverbEnabled,
                  child: _knobGrid([
                    _knobSlot(RotaryKnob(
                      label: 'Room Size',
                      value: widget.reverbRoom,
                      min: 0,
                      max: 100,
                      defaultValue: 45,
                      colorfulArcs: widget.colorfulKnobs,
                      animeColor: const Color(0xFFC77DFF),
                      valueLabel: (v) => '${v.round()}%',
                      onChanged: widget.onReverbRoomChanged,
                    )),
                    _knobSlot(RotaryKnob(
                      label: 'Damping',
                      value: widget.reverbDamping,
                      min: 0,
                      max: 100,
                      defaultValue: 40,
                      colorfulArcs: widget.colorfulKnobs,
                      animeColor: const Color(0xFFFF8FAB),
                      valueLabel: (v) => '${v.round()}%',
                      onChanged: widget.onReverbDampingChanged,
                    )),
                    _knobSlot(RotaryKnob(
                      label: 'Pre-Delay',
                      value: widget.reverbPreDelay,
                      min: 0,
                      max: 150,
                      defaultValue: 18,
                      colorfulArcs: widget.colorfulKnobs,
                      animeColor: const Color(0xFF72EFDD),
                      valueLabel: (v) => '${v.round()}ms',
                      onChanged: (v) => widget.onReverbPreDelayChanged?.call(v),
                    )),
                    _knobSlot(RotaryKnob(
                      label: 'Width',
                      value: widget.reverbWidth,
                      min: 0,
                      max: 100,
                      defaultValue: 75,
                      colorfulArcs: widget.colorfulKnobs,
                      animeColor: const Color(0xFF80ED99),
                      valueLabel: (v) => '${v.round()}%',
                      onChanged: (v) => widget.onReverbWidthChanged?.call(v),
                    )),
                    _knobSlot(RotaryKnob(
                      label: 'Echo Decay',
                      value: widget.reverbEchoDecay,
                      min: 0,
                      max: 100,
                      defaultValue: 30,
                      colorfulArcs: widget.colorfulKnobs,
                      animeColor: const Color(0xFFFFB5A7),
                      valueLabel: (v) => '${v.round()}%',
                      onChanged: (v) => widget.onReverbEchoDecayChanged?.call(v),
                    )),
                    _knobSlot(RotaryKnob(
                      label: 'Wet Mix',
                      value: widget.reverbMix,
                      min: 0,
                      max: 100,
                      defaultValue: 22,
                      colorfulArcs: widget.colorfulKnobs,
                      animeColor: const Color(0xFFFFD166),
                      valueLabel: (v) => '${v.round()}%',
                      onChanged: widget.onReverbMixChanged,
                    )),
                  ]),
                ),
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
              Row(
                children: [
                  Text('ADVANCED DECK', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                  const Spacer(),
                  _deckResetPill(() {
                    widget.onRotation3dChanged?.call(0);
                    widget.onDistance3dChanged?.call(55);
                    widget.onPitchChanged?.call(0);
                    widget.onLoudnessChanged?.call(0);
                  }),
                  const SizedBox(width: 8),
                  _cutePowerToggle(_advDeckEnabled, (v) {
                    setState(() => _advDeckEnabled = v);
                    if (!v) {
                      widget.onRotation3dChanged?.call(0);
                      widget.onDistance3dChanged?.call(55);
                      widget.onPitchChanged?.call(0);
                      widget.onLoudnessChanged?.call(0);
                    }
                  }, const Color(0xFFFFD166)),
                ],
              ),
              const SizedBox(height: 12),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: _advDeckEnabled ? 1.0 : 0.35,
                child: IgnorePointer(
                  ignoring: !_advDeckEnabled,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _knobGrid([
                        _knobSlot(RotaryKnob(
                          label: 'Pitch',
                          value: widget.pitchSemitones,
                          min: -12,
                          max: 12,
                          defaultValue: 0,
                          colorfulArcs: widget.colorfulKnobs,
                          animeColor: const Color(0xFFFF8FAB),
                          valueLabel: (v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}st',
                          onChanged: (v) => widget.onPitchChanged?.call(v),
                        )),
                        _knobSlot(RotaryKnob(
                          label: 'Loudness',
                          value: widget.loudness,
                          min: 0,
                          max: 100,
                          defaultValue: 0,
                          colorfulArcs: widget.colorfulKnobs,
                          animeColor: const Color(0xFFFFD166),
                          valueLabel: (v) => '${v.round()}%',
                          onChanged: (v) => widget.onLoudnessChanged?.call(v),
                        )),
                      ]),
                      const SizedBox(height: 8),
                      Center(
                        child: Text(
                          '3D SURROUND AUDIO',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: cs.primary.withValues(alpha: 0.85)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _knobGrid([
                        _knobSlot(RotaryKnob(
                          label: '3D Speed',
                          value: widget.rotation3d,
                          min: 0,
                          max: 100,
                          defaultValue: 0,
                          colorfulArcs: widget.colorfulKnobs,
                          animeColor: const Color(0xFF72EFDD),
                          valueLabel: (v) => '${v.round()}%',
                          onChanged: (v) => widget.onRotation3dChanged?.call(v),
                        )),
                        _knobSlot(RotaryKnob(
                          label: '3D Distance',
                          value: widget.distance3d,
                          min: 0,
                          max: 100,
                          defaultValue: 55,
                          colorfulArcs: widget.colorfulKnobs,
                          animeColor: const Color(0xFFB39DDB),
                          valueLabel: (v) => '${v.round()}%',
                          onChanged: (v) => widget.onDistance3dChanged?.call(v),
                        )),
                      ]),
                    ],
                  ),
                ),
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
              Row(
                children: [
                  Text('SOUND ENHANCEMENT', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: cs.primary)),
                  const Spacer(),
                  _deckResetPill(() {
                    widget.onSoundBoostChanged?.call(false);
                    widget.onSoundOptimizeChanged?.call(false);
                    widget.onMonoChanged?.call(false);
                    widget.onGlobalDspChanged?.call(false);
                  }),
                ],
              ),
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
