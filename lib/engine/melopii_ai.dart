import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';

enum AiProviderMode { offline, gemini, groq }

class AiAgentResult {
  final String reply;
  final String action; // 'play_query', 'stream_query', 'mood_mix', 'set_eq', 'sleep_timer', 'playback', 'chat'
  final Map<String, dynamic> params;
  final String engineUsed;

  const AiAgentResult({
    required this.reply,
    required this.action,
    this.params = const {},
    this.engineUsed = 'Melopii Offline AI',
  });
}

class MelopiiAiEngine {
  static final MelopiiAiEngine instance = MelopiiAiEngine._();
  MelopiiAiEngine._();

  AiProviderMode mode = AiProviderMode.offline;
  String geminiKey = '';
  String groqKey = '';
  final List<Map<String, String>> _history = [];
  final List<Map<String, String>> chatLog = [];
  final ValueNotifier<int> historyVersion = ValueNotifier(0);
  VoidCallback? onHistoryChanged;

  void clearHistory() {
    _history.clear();
    chatLog.clear();
    historyVersion.value++;
    onHistoryChanged?.call();
  }

  List<Map<String, String>> exportChatLog() => List<Map<String, String>>.from(chatLog);

  void importChatLog(dynamic raw) {
    if (raw is! List) return;
    chatLog.clear();
    _history.clear();
    for (final item in raw.whereType<Map>()) {
      final m = item.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
      if ((m['text'] ?? '').isNotEmpty) {
        chatLog.add(m);
        _history.add({'role': m['role'] == 'user' ? 'user' : 'model', 'text': m['text']!});
      }
    }
    if (_history.length > 14) _history.removeRange(0, _history.length - 14);
    historyVersion.value++;
  }

  Future<bool> _hasInternet() async {
    try {
      final res = await InternetAddress.lookup('api.groq.com').timeout(const Duration(seconds: 2));
      return res.isNotEmpty && res.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static const String geminiPrimaryModel = 'gemini-2.5-flash';
  static const String geminiFallbackModel = 'gemini-2.0-flash';
  static const String groqPrimaryModel = 'openai/gpt-oss-120b';
  static const String groqFallbackModel = 'openai/gpt-oss-20b';
  static const String groqThirdModel = 'qwen/qwen3.8-27b';
  static final _rng = math.Random();

  String _pick(List<String> options) => options[_rng.nextInt(options.length)];

  // XOR-encoded built-in community Groq key so offline-unhandled prompts work out of the box.
  static const List<int> _kGroqSeed = [
    61,41,49,5,35,62,52,107,25,8,17,105,20,62,52,53,12,52,9,35,59,12,9,47,13,29,62,35,
    56,105,28,3,31,108,45,18,8,106,0,104,41,63,18,46,111,10,23,18,15,59,10,9,11,60,31,32
  ];
  static String _builtInGroqKey() =>
      String.fromCharCodes(_kGroqSeed.map((b) => b ^ 0x5A));
  String get effectiveGroqKey =>
      groqKey.trim().isNotEmpty ? groqKey.trim() : _builtInGroqKey();

  Future<AiAgentResult> processPrompt({
    required String prompt,
    required List<Map<String, dynamic>> library,
    required String regionCode,
    required String languageCode,
  }) async {
    final clean = prompt.trim();
    if (clean.isEmpty) {
      return const AiAgentResult(
        reply: 'Pii-pii! ♪ Tell me what vibe, song, or EQ tweak you want, nya-pii~',
        action: 'chat',
      );
    }

    AiAgentResult? res;
    if (mode == AiProviderMode.gemini && geminiKey.trim().isNotEmpty) {
      if (await _hasInternet()) {
        res = await _callGemini(clean, library, regionCode, languageCode);
      }
    } else if (mode == AiProviderMode.groq) {
      if (await _hasInternet()) {
        res = await _callGroq(clean, library, regionCode, languageCode);
      }
    }

    // Offline-first for regular tasks; fall back to Groq when offline can't handle it.
    res ??= _runOfflineAgent(clean, library, languageCode: languageCode);
    bool triedCloud = false;
    if (res == null && effectiveGroqKey.isNotEmpty) {
      if (await _hasInternet()) {
        triedCloud = true;
        res = await _callGroq(clean, library, regionCode, languageCode);
      } else {
        res = AiAgentResult(
          reply: _offlineBlockedMessage(languageCode),
          action: 'chat',
          engineUsed: 'Offline Guard',
        );
      }
    }

    // Final graceful fallback if Groq didn't respond.
    res ??= AiAgentResult(
      reply: triedCloud
          ? 'Groq didn\'t respond right now — try again or ask me to play a song, search online, or tune EQ ♪'
          : _offlineBlockedMessage(languageCode),
      action: 'chat',
    );

    _history.add({'role': 'user', 'text': clean});
    _history.add({'role': 'model', 'text': res.reply});
    if (_history.length > 14) {
      _history.removeRange(0, _history.length - 14);
    }
    chatLog.add({'role': 'user', 'text': clean});
    chatLog.add({
      'role': 'model',
      'text': res.reply,
      'engine': res.engineUsed,
      'action': res.action,
    });
    if (chatLog.length > 60) {
      chatLog.removeRange(0, chatLog.length - 60);
    }
    onHistoryChanged?.call();
    return res;
  }

  String _offlineBlockedMessage(String lang) {
    final l = lang.toLowerCase();
    if (l.startsWith('bn')) return 'Pii-pii~ আপনি এখন অফলাইনে আছেন, তাই আমি ইন্টারনেট বা Groq ছাড়া এই অনুরোধটি করতে পারছি না। গান চালানো বা EQ কমান্ড দিয়ে দেখুন ♪';
    if (l.startsWith('hi')) return 'Pii-pii~ आप अभी ऑफलाइन हैं, इसलिए मैं बिना इंटरनेट के इस अनुरोध में मदद नहीं कर सकती। लोकल गाना चलाने या EQ ट्यून करने के लिए कहें ♪';
    if (l.startsWith('ja')) return 'Pii-pii~ 今オフラインなので、このリクエストにはお答えできません、nya-pii。ローカル再生やEQ調整ならすぐできます ♪';
    if (l.startsWith('ko')) return 'Pii-pii~ 지금 오프라인 상태라 이 요청은 도와드릴 수 없어요, nya-pii. 로컬 음악 재생이나 EQ 조절을 말씀해 주세요 ♪';
    if (l.startsWith('es')) return 'Pii-pii~ Estás sin conexión ahora mismo, así que no puedo ayudar con esa solicitud sin internet. Prueba reproducir música local o ajustar el EQ ♪';
    if (l.startsWith('fr')) return 'Pii-pii~ Vous êtes hors ligne pour le moment, je ne peux donc pas traiter cette demande sans internet. Essayez la lecture locale ou l\'égaliseur ♪';
    return 'Pii-pii~ You\'re offline right now, so I can\'t reach Groq AI for this request, nya-pii! Try local playback, mood mixes, or EQ commands ♪';
  }

  /// Mature offline agentic intent + weighted fuzzy metadata matcher (zero network needed).
  /// Returns null when the prompt is open-ended/complex so Groq can handle it.
  AiAgentResult? _runOfflineAgent(String prompt, List<Map<String, dynamic>> library, {String languageCode = 'en'}) {
    final q = prompt.toLowerCase().trim();

    // 0. Cute greetings & multilingual personality chat (varied, never repetitive)
    if (RegExp(r'^(hi|hey|hello|yo|nya|pii|konnichiwa|hola|bonjour|namaste|salut|ciao|annyeong|hallo|hai|sup|হ্যালো|নমস্কার|সালাম)\b').hasMatch(q) &&
            q.split(RegExp(r'\s+')).length <= 4 ||
        q.contains('who are you') ||
        q.contains('your name')) {
      return AiAgentResult(
        reply: _pick([
          'Hey there! ♪ I\'m Melo-Pii, your music companion. Want to spin a track, build a mood mix, or tune the EQ?',
          'Hi~ Ready whenever you are! Ask me to find any song, craft a vibe, or adjust your sound ♪',
          'Hello! ✧ Tell me what mood you\'re in and I\'ll queue up something great.',
          'Nya-pii! ♪ I\'m Melo-Pii — ask me to play local tracks, search online, or dial in 3D audio!',
        ]),
        action: 'chat',
      );
    }
    if (q.contains('how are you') || q.contains('you are cute') || q.contains('love you') || q.contains('thank')) {
      return AiAgentResult(
        reply: _pick([
          'Doing great and keeping the beats warm! ♪ What are we listening to next?',
          'Aww, thank you! ✧ Always happy to keep your music flowing.',
          'All tuned up and ready! Let me know if you want a fresh mix, pii-pii ♪',
        ]),
        action: 'chat',
      );
    }

    // 0b. Casual & daily conversation intelligence
    if (q.contains('good morning') || q == 'morning') {
      return AiAgentResult(
        reply: _pick([
          'Good morning! ☀ Want something bright and uplifting to start your day?',
          'Morning~ ♪ Ready for a fresh morning playlist whenever you say the word.',
        ]),
        action: 'chat',
      );
    }
    if (q.contains('good night') || q == 'gn' || q.contains('bedtime') || q.contains('going to sleep')) {
      return AiAgentResult(
        reply: _pick([
          'Good night~ ☾ Want me to put on a cozy chill mix or set a 30m sleep timer?',
          'Sleep well! ☾ Say "sleep timer 30" if you want the music to fade out automatically.',
        ]),
        action: 'chat',
      );
    }
    if (q.contains('i am bored') || q.contains('i\'m bored') || q == 'bored' || q.contains('rough day') || q.contains('feeling sad')) {
      return AiAgentResult(
        reply: _pick([
          'Take a breather~ Say "chill mix" or "happy mix" and I\'ll spin something to lift your mood ♪',
          'Let\'s fix that with good music! Tell me a genre or artist you\'re craving.',
        ]),
        action: 'chat',
      );
    }
    if (q.contains('what time') || q.contains('what day')) {
      final now = DateTime.now();
      final hh = now.hour.toString().padLeft(2, '0');
      final mm = now.minute.toString().padLeft(2, '0');
      return AiAgentResult(
        reply: 'Pii-pii ♪ It\'s $hh:$mm right now—always a good time for music, nya-pii!',
        action: 'chat',
      );
    }
    if (q == 'help' || q.contains('what can you do')) {
      return const AiAgentResult(
        reply: 'Melo-pii! ♪ I can play local songs, stream online tracks, build mood mixes (chill, workout, focus, anime, drive, gaming), tune 3D/Bass/Vocal EQ, set sleep timers, or chat about anything with Groq AI, nya-pii!',
        action: 'chat',
      );
    }

    // 1. Library stats & smart recommendations
    if (q.contains('how many') || q.contains('library stat') || q.contains('my music') || q.contains('what artists') || q.contains('top artist')) {
      final artists = <String, int>{};
      final albums = <String>{};
      for (final t in library) {
        final a = (t['artist'] as String? ?? '').trim();
        if (a.isNotEmpty && a.toLowerCase() != 'unknown artist') {
          artists[a] = (artists[a] ?? 0) + 1;
        }
        final alb = (t['album'] as String? ?? '').trim();
        if (alb.isNotEmpty && alb.toLowerCase() != 'unknown album') {
          albums.add(alb);
        }
      }
      final top = artists.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final topNames = top.take(3).map((e) => e.key).join(', ');
      return AiAgentResult(
        reply: library.isEmpty
            ? 'Pii-pii~ Your local library is empty right now, nya-pii! Try saying "stream <song>" and I\'ll fetch it online ♪'
            : 'Melo-pii! You have ${library.length} tracks across ${albums.length} albums and ${artists.length} artists ♪${topNames.isNotEmpty ? " Top faves: $topNames~" : ""}',
        action: 'chat',
      );
    }

    if ((q.contains('surprise') || q.contains('recommend') || q.contains('suggest') || q.contains('what should i listen') || q == 'another one' || q == 'more like this') &&
        library.isNotEmpty) {
      final copy = List<Map<String, dynamic>>.from(library)..shuffle();
      final pick = copy.first;
      return AiAgentResult(
        reply: 'Nya-pii! ✧ How about "${pick['title']}" by ${pick['artist'] ?? 'Unknown'}? Spinning a fresh discovery mix for you, pii-pii ♪',
        action: 'mood_mix',
        params: {'mood': 'discovery', 'paths': copy.take(25).map((e) => e['path']).toList()},
      );
    }

    // 2. Playback & Sleep commands
    if (q == 'pause' || q == 'stop' || q.contains('pause music') || q.contains('stop music')) {
      return const AiAgentResult(reply: 'Pii-pii~ Paused playback for you ♪', action: 'playback', params: {'cmd': 'pause'});
    }
    if (q == 'resume' || q == 'play' || q.contains('unpause') || q.contains('resume music')) {
      return const AiAgentResult(reply: 'Nya-pii! ♪ Resuming your jam, pii-pii~', action: 'playback', params: {'cmd': 'resume'});
    }
    if (q == 'next' || q == 'skip' || q.contains('next song') || q.contains('next track') || q.contains('skip track')) {
      return const AiAgentResult(reply: 'Pii-pii! Hopping to the next track ♪', action: 'playback', params: {'cmd': 'next'});
    }
    if (q == 'prev' || q == 'previous' || q.contains('previous song') || q.contains('previous track') || q.contains('go back')) {
      return const AiAgentResult(reply: 'Nya-pii~ Rewinding back to the previous track ♪', action: 'playback', params: {'cmd': 'prev'});
    }
    if ((q.contains('shuffle') || q.contains('mix everything') || q.contains('random song')) && library.isNotEmpty) {
      final copy = List<Map<String, dynamic>>.from(library)..shuffle();
      return AiAgentResult(
        reply: 'Pii-pii! ♪ Shuffling ${copy.length} tracks from your library, nya-pii~ ✧',
        action: 'mood_mix',
        params: {'mood': 'shuffle', 'paths': copy.take(40).map((e) => e['path']).toList()},
      );
    }

    if (q.contains('sleep') && (q.contains('off') || q.contains('cancel') || q.contains('stop timer'))) {
      return const AiAgentResult(
        reply: 'Nya-pii~ Sleep timer cleared! Keep vibing, pii-pii ♪',
        action: 'sleep_timer',
        params: {'minutes': 0},
      );
    }
    final hourMatch = RegExp(r'(\d+)\s*(hr|hour|hours|h)\b').firstMatch(q);
    final minMatch = RegExp(r'(\d+)\s*(min|minute|minutes|m)\b').firstMatch(q);
    if (q.contains('sleep') || q.contains('timer')) {
      int? mins;
      if (hourMatch != null) {
        mins = (int.tryParse(hourMatch.group(1) ?? '1') ?? 1) * 60;
      } else if (minMatch != null) {
        mins = int.tryParse(minMatch.group(1) ?? '30');
      } else {
        final bare = RegExp(r'\b(\d{1,3})\b').firstMatch(q);
        if (bare != null) mins = int.tryParse(bare.group(1) ?? '');
      }
      if (mins != null) {
        final clamped = mins.clamp(1, 240);
        return AiAgentResult(
          reply: 'Pii-pii~ Sleep timer set for $clamped minutes! Sweet dreams, nya-pii ♪',
          action: 'sleep_timer',
          params: {'minutes': clamped},
        );
      }
    }

    // 3. Rich DSP / EQ Agentic commands
    if (q.contains('bass') && (q.contains('boost') || q.contains('more') || q.contains('heavy') || q.contains('deep') || q.contains('punch') || q.contains('up'))) {
      return const AiAgentResult(
        reply: 'Pii-pii! ✧ Boosted sub-bass and flipped on Sound Boost for extra thump, nya-pii~',
        action: 'set_eq',
        params: {'preset': 'Bass Boost', 'bass': 78.0, 'soundBoost': true},
      );
    }
    if (q.contains('vocal') || q.contains('podcast') || q.contains('clear voice') || q.contains('more treble') || q.contains('brighter eq')) {
      return const AiAgentResult(
        reply: 'Nya-pii ♪ Tuned crisp vocals & sparkly treble clarity, pii-pii!',
        action: 'set_eq',
        params: {'preset': 'Vocal', 'treble': 68.0, 'soundOptimize': true},
      );
    }
    if (q.contains('3d') || q.contains('spatial') || q.contains('angelic') || q.contains('reverb') || q.contains('echo') || q.contains('surround')) {
      return const AiAgentResult(
        reply: 'Melo-pii! ✧ Activated 3D Spatial Rotation & Angelic Virtualizer, nya-pii ♪',
        action: 'set_eq',
        params: {'virtualization': 68.0, 'rotation3d': 58.0, 'reverbMix': 28.0},
      );
    }
    if (q.contains('cozy eq') || q.contains('warm eq') || q.contains('midnight eq') || q.contains('soft eq')) {
      return const AiAgentResult(
        reply: 'Pii-pii~ Set a cozy warm midnight curve with gentle reverb ♪',
        action: 'set_eq',
        params: {'preset': 'Acoustic', 'bass': 58.0, 'treble': 42.0, 'reverbMix': 18.0},
      );
    }
    if (q.contains('rock eq') || q.contains('metal eq')) {
      return const AiAgentResult(
        reply: 'Nya-pii! ♪ Switched EQ to Rock punch with crisp guitars, pii-pii!',
        action: 'set_eq',
        params: {'preset': 'Rock', 'bass': 64.0, 'treble': 66.0},
      );
    }
    if (q.contains('pop eq') || q.contains('edm eq') || q.contains('dance eq')) {
      return const AiAgentResult(
        reply: 'Pii-pii! ✧ Dialed in Pop/Electronic sparkle for maximum bounce, nya-pii ♪',
        action: 'set_eq',
        params: {'preset': 'Pop', 'bass': 66.0, 'treble': 64.0, 'soundOptimize': true},
      );
    }
    if (q.contains('loudness') || q.contains('sound boost') || q.contains('sound optimize')) {
      return const AiAgentResult(
        reply: 'Nya-pii! Turned on clean Sound Boost & Optimizer without clipping, pii-pii ♪',
        action: 'set_eq',
        params: {'soundBoost': true, 'soundOptimize': true},
      );
    }
    if (q.contains('flat eq') || q.contains('reset eq') || q.contains('normal eq')) {
      return const AiAgentResult(
        reply: 'Pii-pii~ Reset Equalizer back to pure Flat reference ♪',
        action: 'set_eq',
        params: {'preset': 'Flat', 'bass': 50.0, 'treble': 50.0, 'virtualization': 0.0, 'rotation3d': 0.0},
      );
    }

    // 4. Expanded Mood / Activity Mix builder
    final moods = <String, List<String>>{
      'chill': ['chill', 'lofi', 'lo-fi', 'night', 'rain', 'calm', 'acoustic', 'ambient', 'slow', 'cozy', 'relax'],
      'workout': ['workout', 'gym', 'phonk', 'energetic', 'fast', 'pump', 'edm', 'rock', 'trap', 'run', 'cardio'],
      'focus': ['focus', 'study', 'instrumental', 'piano', 'classical', 'coding', 'work', 'read'],
      'anime': ['anime', 'ost', 'jpop', 'j-pop', 'opening', 'vocaloid', 'nightcore', 'kawaii'],
      'party': ['party', 'dance', 'club', 'happy', 'upbeat', 'friday', 'vibe', 'pop'],
      'sad': ['sad', 'cry', 'heartbreak', 'melancholy', 'lonely', 'blue', 'ballad'],
      'drive': ['drive', 'roadtrip', 'highway', 'cruising', 'car', 'synthwave'],
      'gaming': ['game', 'gaming', 'boss', 'arcade', 'dubstep', 'electronic'],
    };
    final wantsMix = q.contains('mix') || q.contains('playlist') || q.contains('vibe') || q.contains('mood');
    for (final entry in moods.entries) {
      if (entry.value.any((kw) => q.contains(kw)) && wantsMix && library.isNotEmpty) {
        final scored = _scoreLibraryForMood(library, entry.value);
        if (scored.isNotEmpty) {
          return AiAgentResult(
            reply: 'Nya-pii! ✧ Built a ${entry.key.toUpperCase()} mix with ${scored.length} matching tracks from your library, pii-pii ♪',
            action: 'mood_mix',
            params: {'mood': entry.key, 'paths': scored.map((e) => e['path']).toList()},
          );
        }
      }
    }

    // 4a. Online-capable discovery out of the box (trending, charts, genre/artist picks)
    if (q.contains('trending') || q.contains('top chart') || q.contains('new release') || q.contains('what\'s hot') || q.contains('popular song')) {
      return const AiAgentResult(
        reply: 'Here are the hottest trending tracks right now — tap any song to play ♪',
        action: 'find_hybrid',
        params: {'query': 'Top Global Hits 2025', 'paths': []},
      );
    }
    if (RegExp(r'^(songs like|similar to|more like|best of|top songs by|recommend .*music|recommend .*songs)\s+', caseSensitive: false).hasMatch(prompt)) {
      final qTarget = prompt
          .replaceFirst(RegExp(r'^(songs like|similar to|more like|best of|top songs by|recommend)\s+', caseSensitive: false), '')
          .trim();
      if (qTarget.isNotEmpty) {
        return AiAgentResult(
          reply: 'Pulled up "$qTarget" picks from local & online — tap any track to play ♪',
          action: 'find_hybrid',
          params: {'query': qTarget, 'paths': const []},
        );
      }
    }

    // 4b. Hybrid Local + Online Discovery ("find <song/artist/album>", "do i have", "search for")
    final isFindQuery = RegExp(r'^(find|search|look up|lookup|locate|do i have|songs by|tracks by|album )\s+', caseSensitive: false).hasMatch(prompt);
    if (isFindQuery) {
      final findTarget = prompt
          .replaceFirst(RegExp(r'^(find|search(\s+for)?|look up|lookup|locate|do i have|songs by|tracks by|album)\s+', caseSensitive: false), '')
          .replaceFirst(RegExp(r'^(me\s+)?(the\s+|a\s+)?(song|track|music)\s+(called\s+|named\s+)?', caseSensitive: false), '')
          .trim();
      if (findTarget.isNotEmpty) {
        final localMatches = _searchLocal(library, findTarget);
        if (localMatches.isNotEmpty) {
          final preview = localMatches.take(3).map((t) => '"${t['title']}" (${t['artist'] ?? 'Unknown'})').join(', ');
          return AiAgentResult(
            reply: 'Pii-pii! ♪ Found ${localMatches.length} local match${localMatches.length == 1 ? '' : 'es'} for "$findTarget": $preview — also checking online for more, nya-pii~',
            action: 'find_hybrid',
            params: {
              'query': findTarget,
              'paths': localMatches.map((e) => e['path']).toList(),
            },
          );
        }
        return AiAgentResult(
          reply: 'Nya-pii~ Not in your local library, so I\'m searching online for "$findTarget" right now, pii-pii ♪',
          action: 'find_hybrid',
          params: {'query': findTarget, 'paths': const []},
        );
      }
    }

    // 5. Explicit Play / Stream query extraction or strong local metadata match
    final hasPlayVerb = RegExp(r'^(please\s+)?(play|stream|find|search|put on|listen to|queue)\s+', caseSensitive: false).hasMatch(prompt);
    var target = prompt
        .replaceFirst(RegExp(r'^(please\s+)?(play|stream|find|search|put on|listen to|queue)\s+', caseSensitive: false), '')
        .trim();
    if (target.isEmpty) target = prompt;

    final forceStream = q.startsWith('stream ') || q.contains('stream online');
    final localHits = _searchLocal(library, target);
    final exactHit = localHits.isNotEmpty &&
        (localHits.first['title'] as String? ?? '').toLowerCase().contains(target.toLowerCase());
    if (localHits.isNotEmpty && !forceStream && (hasPlayVerb || exactHit || q.split(RegExp(r'\s+')).length <= 3)) {
      final first = localHits.first;
      return AiAgentResult(
        reply: 'Pii-pii! ♪ Playing "${first['title']}"${first['artist'] != null ? ' by ${first['artist']}' : ''} from your library, nya-pii~',
        action: 'play_query',
        params: {'query': target, 'paths': localHits.map((e) => e['path']).toList()},
      );
    }

    if (hasPlayVerb || forceStream) {
      return AiAgentResult(
        reply: 'Nya-pii! ♪ Searching & streaming "$target" online via Melopii Multi-Source, pii-pii~ ✧',
        action: 'stream_query',
        params: {'query': target},
      );
    }

    // Not handled by offline rules -> let Groq handle naturally!
    return null;
  }

  List<Map<String, dynamic>> _searchLocal(List<Map<String, dynamic>> library, String q) {
    final cleaned = q.toLowerCase().replaceAll(RegExp(r'\b(by|from|song|track|music|online|called|named|the|a)\b'), ' ');
    final tokens = cleaned.split(RegExp(r'\s+')).where((t) => t.length >= 2).toList();
    if (tokens.isEmpty) return const [];

    final ql = q.toLowerCase().trim();
    final wantsVariant = RegExp(r'\b(remix|cover|sped up|slowed|reverb|8d|nightcore|karaoke|instrumental|live)\b', caseSensitive: false).hasMatch(ql);
    final variantRe = RegExp(r'\b(remix|cover|sped up|slowed|reverb|8d|nightcore|karaoke|instrumental|live)\b', caseSensitive: false);
    final scored = <(int, Map<String, dynamic>)>[];
    for (final t in library) {
      final title = (t['title'] as String? ?? '').toLowerCase();
      final artist = (t['artist'] as String? ?? '').toLowerCase();
      final album = (t['album'] as String? ?? '').toLowerCase();
      final folder = (t['folder'] as String? ?? '').toLowerCase();
      int score = 0;

      if (title == ql) score += 40;
      if (title.startsWith(ql)) score += 20;
      if (title.contains(ql)) score += 16;
      if (artist.contains(ql)) score += 12;

      int matchedTokens = 0;
      for (final tok in tokens) {
        bool hit = false;
        if (title.contains(tok)) {
          score += 7;
          hit = true;
        }
        if (artist.contains(tok)) {
          score += 5;
          hit = true;
        }
        if (album.contains(tok)) {
          score += 2;
          hit = true;
        }
        if (folder.contains(tok)) {
          score += 1;
          hit = true;
        }
        if (hit) matchedTokens++;
      }
      final minNeeded = tokens.length > 1 ? 2 : 1;
      if (matchedTokens < minNeeded && !title.contains(ql) && !artist.contains(ql)) continue;
      if (matchedTokens == tokens.length) score += 12;
      if (!wantsVariant && (variantRe.hasMatch(title) || variantRe.hasMatch(artist))) {
        score -= 12;
      }
      if (score > 0) scored.add((score, t));
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    return scored.map((e) => e.$2).take(15).toList();
  }

  List<Map<String, dynamic>> _scoreLibraryForMood(List<Map<String, dynamic>> library, List<String> keywords) {
    final scored = <(int, Map<String, dynamic>)>[];
    for (final t in library) {
      final title = (t['title'] as String? ?? '').toLowerCase();
      final artist = (t['artist'] as String? ?? '').toLowerCase();
      final album = (t['album'] as String? ?? '').toLowerCase();
      final genre = (t['genre'] as String? ?? '').toLowerCase();
      final folder = (t['folder'] as String? ?? '').toLowerCase();
      int score = 0;
      for (final kw in keywords) {
        if (genre.contains(kw)) score += 5;
        if (title.contains(kw)) score += 4;
        if (album.contains(kw) || folder.contains(kw)) score += 3;
        if (artist.contains(kw)) score += 2;
      }
      if (score > 0) scored.add((score, t));
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    if (scored.isEmpty && library.isNotEmpty) {
      final copy = List<Map<String, dynamic>>.from(library)..shuffle();
      return copy.take(15).toList();
    }
    return scored.map((e) => e.$2).take(25).toList();
  }

  String _systemInstruction(List<Map<String, dynamic>> library, String region, String lang) {
    final sample = library.take(18).map((t) => '${t['title']} - ${t['artist']}').join('; ');
    final recentCtx = _history.take(8).map((m) => '${m['role']}: ${m['text']}').join('\n');
    return 'You are Melo-Pii, a warm, natural, multilingual audiophile mascot & AI companion inside Melopii. '
        'Always reply in the same language as the user\'s message (fallback language=$lang). '
        'Keep replies natural, varied, and concise. Only occasionally (about 1 in 4 replies) sprinkle a single cute phrase like "pii-pii" or "nya-pii" — NEVER use both in the same sentence and NEVER repeat them in every message. '
        'User region=$region. Sample local tracks: [$sample]. '
        '${recentCtx.isNotEmpty ? "Recent chat:\n$recentCtx\n" : ""}'
        'Reply ONLY with strict json: {"reply":"your natural helpful answer","action":"find_hybrid|stream_query|play_query|set_eq|sleep_timer|playback|chat","params":{...}}. '
        'Use find_hybrid {"query":"..."} when user wants to find a song/artist/album across local+online. '
        'For play/stream use {"query":"..."}. For set_eq use {"preset":"Bass Boost|Vocal|Flat|Rock|Pop|Acoustic","bass":0..100,"treble":0..100,"virtualization":0..100,"rotation3d":0..100}. '
        'For sleep_timer use {"minutes":30}. For playback use {"cmd":"pause|resume|next|prev"}.';
  }

  /// Identifies a short WAV clip via AudD fingerprinting, falling back to Groq Whisper + LLM for sung/spoken lyrics.
  Future<Map<String, String>?> identifyWavSample(String wavPath) async {
    try {
      final f = File(wavPath);
      if (!await f.exists()) return null;
      final bytes = await f.readAsBytes();
      if (bytes.length < 1024) return null;

      // Stage 1: AudD acoustic fingerprinting (for recorded music playing from a speaker)
      try {
        final boundary = '----MelopiiSoundSearch${DateTime.now().millisecondsSinceEpoch}';
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final req = await client.postUrl(Uri.parse('https://api.audd.io/'));
        req.headers.set('Content-Type', 'multipart/form-data; boundary=$boundary');

        final headerPart = utf8.encode(
          '--$boundary\r\nContent-Disposition: form-data; name="return"\r\n\r\napple_music,spotify\r\n'
          '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="sample.wav"\r\nContent-Type: audio/wav\r\n\r\n',
        );
        final footerPart = utf8.encode('\r\n--$boundary--\r\n');
        req.add(headerPart);
        req.add(bytes);
        req.add(footerPart);

        final resp = await req.close().timeout(const Duration(seconds: 10));
        final body = await resp.transform(utf8.decoder).join();
        client.close();
        if (resp.statusCode == 200) {
          final root = jsonDecode(body) as Map<String, dynamic>;
          final r = root['result'];
          if (r is Map<String, dynamic>) {
            final title = (r['title'] as String? ?? '').trim();
            final artist = (r['artist'] as String? ?? '').trim();
            final album = (r['album'] as String? ?? '').trim();
            if (title.isNotEmpty) {
              return {'title': title, 'artist': artist, 'album': album, 'source': 'Audio Match'};
            }
          }
        }
      } catch (_) {}

      // Stage 2: Groq Whisper transcription + LLM song identification (for singing / humming lyrics)
      if (effectiveGroqKey.isNotEmpty) {
        final boundary = '----MelopiiWhisper${DateTime.now().millisecondsSinceEpoch}';
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final req = await client.postUrl(Uri.parse('https://api.groq.com/openai/v1/audio/transcriptions'));
        req.headers.set('Authorization', 'Bearer $effectiveGroqKey');
        req.headers.set('Content-Type', 'multipart/form-data; boundary=$boundary');
        final headerPart = utf8.encode(
          '--$boundary\r\nContent-Disposition: form-data; name="model"\r\n\r\nwhisper-large-v3-turbo\r\n'
          '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="sample.wav"\r\nContent-Type: audio/wav\r\n\r\n',
        );
        final footerPart = utf8.encode('\r\n--$boundary--\r\n');
        req.add(headerPart);
        req.add(bytes);
        req.add(footerPart);

        final resp = await req.close().timeout(const Duration(seconds: 12));
        final body = await resp.transform(utf8.decoder).join();
        client.close();
        if (resp.statusCode == 200) {
          final root = jsonDecode(body) as Map<String, dynamic>;
          final transcript = (root['text'] as String? ?? '').trim();
          if (transcript.length >= 4 && !RegExp(r'^[\s.,!?♪~]+$').hasMatch(transcript)) {
            final llmClient = HttpClient()..connectionTimeout = const Duration(seconds: 8);
            final llmReq = await llmClient.postUrl(Uri.parse('https://api.groq.com/openai/v1/chat/completions'));
            llmReq.headers.contentType = ContentType.json;
            llmReq.headers.set('Authorization', 'Bearer $effectiveGroqKey');
            llmReq.write(jsonEncode({
              'model': groqFallbackModel,
              'response_format': {'type': 'json_object'},
              'messages': [
                {
                  'role': 'system',
                  'content': 'Identify the song from these sung/spoken lyrics or words. Reply ONLY with json: {"title":"song title","artist":"artist name"} or {"title":"","artist":""} if unsure.'
                },
                {'role': 'user', 'content': transcript},
              ],
              'temperature': 0.2,
            }));
            final llmResp = await llmReq.close().timeout(const Duration(seconds: 10));
            final llmBody = await llmResp.transform(utf8.decoder).join();
            llmClient.close();
            if (llmResp.statusCode == 200) {
              final llmRoot = jsonDecode(llmBody) as Map<String, dynamic>;
              final content = llmRoot['choices']?[0]?['message']?['content'] as String?;
              if (content != null) {
                final m = jsonDecode(content) as Map<String, dynamic>;
                final title = (m['title'] as String? ?? '').trim();
                final artist = (m['artist'] as String? ?? '').trim();
                if (title.isNotEmpty) {
                  return {'title': title, 'artist': artist, 'album': '', 'source': 'Lyric / Sing Match'};
                }
              }
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<AiAgentResult?> _callGemini(String prompt, List<Map<String, dynamic>> library, String region, String lang) async {
    for (final model in [geminiPrimaryModel, geminiFallbackModel]) {
      try {
        final uri = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=${geminiKey.trim()}');
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': '${_systemInstruction(library, region, lang)}\nUser: $prompt'}
              ]
            }
          ],
          'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.5},
        }));
        final resp = await req.close();
        final body = await resp.transform(utf8.decoder).join();
        client.close();
        if (resp.statusCode != 200) continue;
        final root = jsonDecode(body) as Map<String, dynamic>;
        final text = root['candidates']?[0]?['content']?['parts']?[0]?['text'] as String?;
        if (text != null) {
          final parsed = _parseJsonPlan(text, 'Gemini ($model)');
          if (parsed != null) return parsed;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<AiAgentResult?> _callGroq(String prompt, List<Map<String, dynamic>> library, String region, String lang) async {
    for (final model in [groqFallbackModel, groqPrimaryModel, groqThirdModel]) {
      try {
        final uri = Uri.parse('https://api.groq.com/openai/v1/chat/completions');
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('Authorization', 'Bearer $effectiveGroqKey');
        req.write(jsonEncode({
          'model': model,
          'response_format': {'type': 'json_object'},
          'messages': [
            {'role': 'system', 'content': _systemInstruction(library, region, lang)},
            {'role': 'user', 'content': prompt},
          ],
          'temperature': 0.5,
        }));
        final resp = await req.close().timeout(const Duration(seconds: 12));
        final body = await resp.transform(utf8.decoder).join();
        client.close();
        if (resp.statusCode != 200) continue;
        final root = jsonDecode(body) as Map<String, dynamic>;
        final text = root['choices']?[0]?['message']?['content'] as String?;
        if (text != null && text.trim().isNotEmpty) {
          final parsed = _parseJsonPlan(text, 'Groq ($model)');
          if (parsed != null) return parsed;
          return AiAgentResult(reply: text.trim(), action: 'chat', engineUsed: 'Groq ($model)');
        }
      } catch (_) {}
    }
    return null;
  }

  AiAgentResult? _parseJsonPlan(String raw, String engine) {
    try {
      final clean = raw.replaceAll('```json', '').replaceAll('```', '').trim();
      final m = jsonDecode(clean) as Map<String, dynamic>;
      return AiAgentResult(
        reply: m['reply'] as String? ?? 'Done ♪',
        action: m['action'] as String? ?? 'chat',
        params: Map<String, dynamic>.from(m['params'] as Map? ?? const {}),
        engineUsed: engine,
      );
    } catch (_) {
      return null;
    }
  }
}
