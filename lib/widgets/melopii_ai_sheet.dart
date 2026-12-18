import 'dart:ui';
import 'package:flutter/material.dart';
import '../engine/melopii_ai.dart';
import '../theme/melopii_theme.dart';

class MelopiiAiSheet extends StatefulWidget {
  final List<Map<String, dynamic>> library;
  final String regionCode;
  final String languageCode;
  final Future<void> Function(AiAgentResult result) onExecuteAction;
  final VoidCallback onSaveAiPrefs;

  const MelopiiAiSheet({
    super.key,
    required this.library,
    required this.regionCode,
    required this.languageCode,
    required this.onExecuteAction,
    required this.onSaveAiPrefs,
  });

  @override
  State<MelopiiAiSheet> createState() => _MelopiiAiSheetState();
}

class _MelopiiAiSheetState extends State<MelopiiAiSheet> with SingleTickerProviderStateMixin {
  final _ctrl = TextEditingController();
  final _geminiCtrl = TextEditingController(text: MelopiiAiEngine.instance.geminiKey);
  final _groqCtrl = TextEditingController(text: MelopiiAiEngine.instance.groqKey);
  final List<(bool isUser, String text, String? engine, String? badge)> _messages = [
    (false, 'Hi! I\'m Melopii AI ♪ Ask me to play, stream, shuffle, build a mood mix, or tune your EQ!', 'Hybrid Agent', null),
  ];
  late final AnimationController _avatarCtrl;
  bool _thinking = false;
  bool _showConfig = false;

  @override
  void initState() {
    super.initState();
    _avatarCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _avatarCtrl.dispose();
    _ctrl.dispose();
    _geminiCtrl.dispose();
    _groqCtrl.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _thinking) return;
    _ctrl.clear();
    setState(() {
      _messages.add((true, q, null, null));
      _thinking = true;
    });

    final res = await MelopiiAiEngine.instance.processPrompt(
      prompt: q,
      library: widget.library,
      regionCode: widget.regionCode,
      languageCode: widget.languageCode,
    );
    await widget.onExecuteAction(res);
    final badge = switch (res.action) {
      'stream_query' => 'Streaming',
      'play_query' => 'Library Play',
      'mood_mix' => 'Mix Built',
      'set_eq' => 'EQ Tuned',
      'sleep_timer' => 'Timer Set',
      'playback' => 'Playback',
      _ => null,
    };
    if (mounted) {
      setState(() {
        _messages.add((false, res.reply, res.engineUsed, badge));
        _thinking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ai = MelopiiAiEngine.instance;
    final modeLabel = switch (ai.mode) {
      AiProviderMode.gemini => 'Gemini 2.5 Flash',
      AiProviderMode.groq => 'Groq Llama 3.3 70B',
      AiProviderMode.offline => 'Offline Agentic AI',
    };

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 28),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.80),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            color: const Color(0xD913131F),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    AnimatedBuilder(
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
                        child: Image.asset('assets/melopii_agent.png', fit: BoxFit.contain, filterQuality: FilterQuality.high),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Melopii AI', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                          Text(modeLabel, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'AI Settings & Keys',
                      icon: Icon(_showConfig ? Icons.expand_less_rounded : Icons.tune_rounded, color: cs.primary),
                      onPressed: () => setState(() => _showConfig = !_showConfig),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: SwTheme.textSecondary),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                if (_showConfig) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final m in [
                              (AiProviderMode.offline, 'Offline AI'),
                              (AiProviderMode.gemini, 'Gemini 2.5 Flash'),
                              (AiProviderMode.groq, 'Groq 70B'),
                            ])
                              ChoiceChip(
                                label: Text(m.$2, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                selected: ai.mode == m.$1,
                                onSelected: (_) {
                                  setState(() => ai.mode = m.$1);
                                  widget.onSaveAiPrefs();
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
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
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.06),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                            hintText: 'Groq API Key (llama-3.3-70b-versatile)',
                            hintStyle: const TextStyle(fontSize: 12, color: SwTheme.textMuted),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.06),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _messages.length + (_thinking ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (_thinking && i == _messages.length) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(right: 8, bottom: 2),
                                child: Image.asset('assets/melopii_agent.png', width: 28, height: 28),
                              ),
                              AnimatedBuilder(
                                animation: _avatarCtrl,
                                builder: (_, _) {
                                  final pulse = 0.55 + 0.45 * _avatarCtrl.value;
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: cs.surfaceContainerHigh.withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Text(
                                      'Melopii AI is thinking...',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: cs.primary.withValues(alpha: pulse),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        );
                      }
                      final (isUser, text, engine, badge) = _messages[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (!isUser) ...[
                              Image.asset('assets/melopii_agent.png', width: 28, height: 28, fit: BoxFit.contain),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  gradient: isUser
                                      ? LinearGradient(colors: [cs.primary.withValues(alpha: 0.34), cs.secondary.withValues(alpha: 0.24)])
                                      : null,
                                  color: isUser ? null : Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(text, style: const TextStyle(fontSize: 13.5, height: 1.35)),
                                    if (engine != null || badge != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 5),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (badge != null) ...[
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: cs.primary.withValues(alpha: 0.20),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(badge, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: cs.primary)),
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            if (engine != null)
                                              Text(engine, style: const TextStyle(fontSize: 10, color: SwTheme.textMuted)),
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
                    },
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final chip in ['Chill mix', 'Workout mix', 'Boost bass', '3D spatial', 'Sleep 30m'])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: SubtleSpringTap(
                            onTap: () => _send(chip),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(chip, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary)),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: InputDecoration(
                          hintText: 'Ask Melopii AI anything...',
                          hintStyle: const TextStyle(fontSize: 13.5, color: SwTheme.textMuted),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SubtleSpringTap(
                      onTap: () => _send(_ctrl.text),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_upward_rounded, color: Colors.black, size: 20),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
