import 'package:flutter/foundation.dart';
import 'melopii_ffi.dart';

class PlayerTelemetry extends ChangeNotifier {
  final SoundWebsEngine _engine = SoundWebsEngine.instance;

  int positionMs = 0;
  int durationMs = 0;
  int sampleRate = 48000;
  bool isPlaying = false;
  double peakL = 0.0;
  double peakR = 0.0;
  List<double> spectrum = List.filled(48, 0.0);
  double visPhase = 0.0;
  bool trackEnded = false;
  bool gaplessAdvanced = false;

  void resetTrack({int durationMs = 0}) {
    isPlaying = false;
    positionMs = 0;
    this.durationMs = durationMs;
    peakL = 0.0;
    peakR = 0.0;
    spectrum = List.filled(48, 0.0);
    trackEnded = false;
    gaplessAdvanced = false;
    notifyListeners();
  }

  void poll(bool visEnabled, {bool spinPhase = false}) {
    final (pl, pr) = _engine.getPeaks();
    final playing = _engine.isPlaying;
    final pos = _engine.positionMs;
    final dur = _engine.durationMs;
    final sr = _engine.sampleRate;
    final ended = _engine.hasTrackEnded;
    final gapless = _engine.consumeGaplessAdvanced;

    final changed = pos != positionMs ||
        dur != durationMs ||
        playing != isPlaying ||
        (pl - peakL).abs() > 0.01 ||
        (pr - peakR).abs() > 0.01 ||
        ended != trackEnded ||
        gapless ||
        (playing && (visEnabled || spinPhase));

    positionMs = pos;
    durationMs = dur;
    sampleRate = sr;
    isPlaying = playing;
    peakL = pl;
    peakR = pr;
    trackEnded = ended;
    if (gapless) gaplessAdvanced = true;

    if (playing && visEnabled) {
      spectrum = _engine.getSpectrum();
    }
    if (playing && (visEnabled || spinPhase)) {
      visPhase += 0.035;
    }

    if (changed) {
      notifyListeners();
    }
  }
}
