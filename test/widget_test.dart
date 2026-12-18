import 'package:flutter_test/flutter_test.dart';
import 'package:melopii/engine/melopii_ai.dart';

void main() {
  final sampleLibrary = <Map<String, dynamic>>[
    {'title': 'Midnight Rain', 'artist': 'LoFi Girl', 'album': 'Chill Nights', 'genre': 'Lo-Fi', 'path': '/music/1.mp3'},
    {'title': 'Phonk Drift', 'artist': 'Kordhell', 'album': 'Workout Gym', 'genre': 'Phonk', 'path': '/music/2.mp3'},
    {'title': 'Blue Bird', 'artist': 'Ikimono Gakari', 'album': 'Anime OST', 'genre': 'Anime', 'path': '/music/3.mp3'},
  ];

  test('Offline AI responds with cute pii-pii greeting', () async {
    final ai = MelopiiAiEngine.instance..mode = AiProviderMode.offline;
    final res = await ai.processPrompt(prompt: 'hi', library: sampleLibrary, regionCode: 'US', languageCode: 'en');
    expect(res.action, 'chat');
    expect(res.reply.toLowerCase(), anyOf(contains('pii-pii'), contains('nya-pii')));
  });

  test('Offline AI handles EQ bass boost, sleep timer, and mood mixes', () async {
    final ai = MelopiiAiEngine.instance..mode = AiProviderMode.offline;

    final eq = await ai.processPrompt(prompt: 'boost bass please', library: sampleLibrary, regionCode: 'US', languageCode: 'en');
    expect(eq.action, 'set_eq');
    expect(eq.params['preset'], 'Bass Boost');

    final timer = await ai.processPrompt(prompt: 'sleep in 45 min', library: sampleLibrary, regionCode: 'US', languageCode: 'en');
    expect(timer.action, 'sleep_timer');
    expect(timer.params['minutes'], 45);

    final mix = await ai.processPrompt(prompt: 'build a chill mix', library: sampleLibrary, regionCode: 'US', languageCode: 'en');
    expect(mix.action, 'mood_mix');
    expect((mix.params['paths'] as List), isNotEmpty);
  });

  test('Offline AI weighted local search matches title and artist', () async {
    final ai = MelopiiAiEngine.instance..mode = AiProviderMode.offline;
    final play = await ai.processPrompt(prompt: 'play Blue Bird by Ikimono', library: sampleLibrary, regionCode: 'US', languageCode: 'en');
    expect(play.action, 'play_query');
    expect((play.params['paths'] as List).first, '/music/3.mp3');
  });
}
