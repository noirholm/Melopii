import 'dart:ffi';
import 'package:ffi/ffi.dart';

typedef _VoidC = Void Function();
typedef _VoidDart = void Function();

typedef _StrC = Void Function(Pointer<Utf8>);
typedef _StrDart = void Function(Pointer<Utf8>);

typedef _U64C = Void Function(Uint64);
typedef _U64Dart = void Function(int);

typedef _U32C = Void Function(Uint32);
typedef _U32Dart = void Function(int);

typedef _BoolC = Void Function(Bool);
typedef _BoolDart = void Function(bool);

typedef _F32C = Void Function(Float);
typedef _F32Dart = void Function(double);

typedef _EqBandC = Void Function(Uint32, Float);
typedef _EqBandDart = void Function(int, double);

typedef _ToneC = Void Function(Float, Float, Float, Bool);
typedef _ToneDart = void Function(double, double, double, bool);

typedef _StageC = Void Function(Float, Bool);
typedef _StageDart = void Function(double, bool);

typedef _LimC = Void Function(Float, Float, Bool);
typedef _LimDart = void Function(double, double, bool);

typedef _I64RetC = Int64 Function();
typedef _I64RetDart = int Function();

typedef _U32RetC = Uint32 Function();
typedef _U32RetDart = int Function();

typedef _BoolRetC = Bool Function();
typedef _BoolRetDart = bool Function();

typedef _RevC = Void Function(Float, Float, Float, Bool);
typedef _RevDart = void Function(double, double, double, bool);

typedef _RevFullC = Void Function(Float, Float, Float, Float, Float, Float, Bool);
typedef _RevFullDart = void Function(double, double, double, double, double, double, bool);

typedef _AdvFxC = Void Function(Float, Float, Float);
typedef _AdvFxDart = void Function(double, double, double);

typedef _ModesC = Void Function(Bool, Bool);
typedef _ModesDart = void Function(bool, bool);

typedef _3dAudioC = Void Function(Float, Float);
typedef _3dAudioDart = void Function(double, double);

typedef _SpecC = Void Function(Pointer<Float>, Uint32);
typedef _SpecDart = void Function(Pointer<Float>, int);

typedef _GetStrBufC = Int32 Function(Pointer<Uint8>, Uint32);
typedef _GetStrBufDart = int Function(Pointer<Uint8>, int);

typedef _WaveC = Void Function(Pointer<Utf8>, Pointer<Float>, Uint32);
typedef _WaveDart = void Function(Pointer<Utf8>, Pointer<Float>, int);

typedef _PeaksC = Void Function(Pointer<Float>, Pointer<Float>);
typedef _PeaksDart = void Function(Pointer<Float>, Pointer<Float>);

class SoundWebsEngine {
  static final SoundWebsEngine instance = SoundWebsEngine._internal();

  late final DynamicLibrary _lib;
  late final _VoidDart _init;
  late final _StrDart _playFile;
  late final _StrDart _setNextFile;
  late final _VoidDart _pause;
  late final _VoidDart _resume;
  late final _VoidDart _stop;
  late final _U64Dart _seekMs;
  late final _BoolDart _setMaster;
  late final _F32Dart _setPreamp;
  late final _EqBandDart _setEqBand;
  late final _ToneDart _setTone;
  late final _StageDart _setSoundstage;
  late final _LimDart _setLimiter;
  late final _I64RetDart _getPosMs;
  late final _I64RetDart _getDurMs;
  late final _U32RetDart _getSr;
  late final _BoolRetDart _isPlaying;
  late final _BoolRetDart _hasEnded;
  late final _BoolRetDart _consumeGapless;
  late final _PeaksDart _getPeaks;
  late final _RevDart _setReverb;
  late final _RevFullDart _setReverbFull;
  late final _F32Dart _setVirtualization;
  late final _AdvFxDart _setAdvancedFx;
  _3dAudioDart? _set3dAudio;
  late final _ModesDart _setSoundModes;
  late final _SpecDart _getSpectrum;
  late final _BoolDart _setMono;
  late final _F32Dart _setTempo;
  late final _U32Dart _setCrossfadeMs;
  late final _U32Dart _setBufferMs;
  late final _U32RetDart _getChannels;
  late final _U32RetDart _getBits;
  late final _GetStrBufDart _getCurrentFile;
  late final _WaveDart _computeWaveform;
  late final Pointer<Float> _specBuf;
  late final Pointer<Float> _waveBuf;
  late final Pointer<Float> _peakLBuf;
  late final Pointer<Float> _peakRBuf;

  bool _initialized = false;

  SoundWebsEngine._internal() {
    DynamicLibrary.open('libc++_shared.so');
    _lib = DynamicLibrary.open('libmelopii_engine.so');
    _init = _lib.lookupFunction<_VoidC, _VoidDart>('sw_init');
    _playFile = _lib.lookupFunction<_StrC, _StrDart>('sw_play_file');
    _setNextFile = _lib.lookupFunction<_StrC, _StrDart>('sw_set_next_file');
    _pause = _lib.lookupFunction<_VoidC, _VoidDart>('sw_pause');
    _resume = _lib.lookupFunction<_VoidC, _VoidDart>('sw_resume');
    _stop = _lib.lookupFunction<_VoidC, _VoidDart>('sw_stop');
    _seekMs = _lib.lookupFunction<_U64C, _U64Dart>('sw_seek_ms');
    _setMaster = _lib.lookupFunction<_BoolC, _BoolDart>('sw_set_master_enabled');
    _setPreamp = _lib.lookupFunction<_F32C, _F32Dart>('sw_set_preamp');
    _setEqBand = _lib.lookupFunction<_EqBandC, _EqBandDart>('sw_set_eq_band');
    _setTone = _lib.lookupFunction<_ToneC, _ToneDart>('sw_set_tone');
    _setSoundstage = _lib.lookupFunction<_StageC, _StageDart>('sw_set_soundstage');
    _setLimiter = _lib.lookupFunction<_LimC, _LimDart>('sw_set_limiter');
    _getPosMs = _lib.lookupFunction<_I64RetC, _I64RetDart>('sw_get_position_ms');
    _getDurMs = _lib.lookupFunction<_I64RetC, _I64RetDart>('sw_get_duration_ms');
    _getSr = _lib.lookupFunction<_U32RetC, _U32RetDart>('sw_get_sample_rate');
    _isPlaying = _lib.lookupFunction<_BoolRetC, _BoolRetDart>('sw_is_playing');
    _hasEnded = _lib.lookupFunction<_BoolRetC, _BoolRetDart>('sw_has_track_ended');
    _consumeGapless = _lib.lookupFunction<_BoolRetC, _BoolRetDart>('sw_consume_gapless_advanced');
    _getPeaks = _lib.lookupFunction<_PeaksC, _PeaksDart>('sw_get_peaks');
    _setReverb = _lib.lookupFunction<_RevC, _RevDart>('sw_set_reverb');
    _setReverbFull = _lib.lookupFunction<_RevFullC, _RevFullDart>('sw_set_reverb_full');
    _setVirtualization = _lib.lookupFunction<_F32C, _F32Dart>('sw_set_virtualization');
    _setAdvancedFx = _lib.lookupFunction<_AdvFxC, _AdvFxDart>('sw_set_advanced_fx');
    try {
      _set3dAudio = _lib.lookupFunction<_3dAudioC, _3dAudioDart>('sw_set_3d_audio');
    } catch (_) {}
    _setSoundModes = _lib.lookupFunction<_ModesC, _ModesDart>('sw_set_sound_modes');
    _getSpectrum = _lib.lookupFunction<_SpecC, _SpecDart>('sw_get_spectrum');
    _setMono = _lib.lookupFunction<_BoolC, _BoolDart>('sw_set_mono');
    _setTempo = _lib.lookupFunction<_F32C, _F32Dart>('sw_set_tempo');
    _setCrossfadeMs = _lib.lookupFunction<_U32C, _U32Dart>('sw_set_crossfade_ms');
    _setBufferMs = _lib.lookupFunction<_U32C, _U32Dart>('sw_set_buffer_ms');
    _getChannels = _lib.lookupFunction<_U32RetC, _U32RetDart>('sw_get_channels');
    _getBits = _lib.lookupFunction<_U32RetC, _U32RetDart>('sw_get_bits_per_sample');
    _getCurrentFile = _lib.lookupFunction<_GetStrBufC, _GetStrBufDart>('sw_get_current_file');
    _computeWaveform = _lib.lookupFunction<_WaveC, _WaveDart>('sw_compute_waveform');
    _specBuf = calloc<Float>(48);
    _waveBuf = calloc<Float>(72);
    _peakLBuf = calloc<Float>();
    _peakRBuf = calloc<Float>();
  }

  void init() {
    if (_initialized) return;
    _init();
    _initialized = true;
  }

  void playFile(String path) {
    final p = path.toNativeUtf8();
    try {
      _playFile(p);
    } finally {
      calloc.free(p);
    }
  }

  void setNextFile(String? path) {
    if (path == null) {
      _setNextFile(nullptr);
      return;
    }
    final p = path.toNativeUtf8();
    try {
      _setNextFile(p);
    } finally {
      calloc.free(p);
    }
  }

  void pause() => _pause();
  void resume() => _resume();
  void stop() => _stop();
  void seekMs(int ms) => _seekMs(ms.clamp(0, 1 << 60));
  void setMasterEnabled(bool enabled) => _setMaster(enabled);
  void setPreamp(double db) => _setPreamp(db);
  void setEqBand(int band, double gainDb) => _setEqBand(band, gainDb);
  void setTone(double bass, double treble, double balance, bool enabled) =>
      _setTone(bass, treble, balance, enabled);
  void setSoundstage(double width, bool enabled) => _setSoundstage(width, enabled);
  void setLimiter(double thresholdDb, double ratio, bool enabled) =>
      _setLimiter(thresholdDb, ratio, enabled);
  void setReverb(double roomSize, double damping, double mix, bool enabled) =>
      _setReverb(roomSize, damping, mix, enabled);

  void setReverbFull({
    required double roomSize,
    required double damping,
    required double preDelay,
    required double width,
    required double echoDecay,
    required double mix,
    required bool enabled,
  }) =>
      _setReverbFull(roomSize, damping, preDelay, width, echoDecay, mix, enabled);

  void setVirtualization(double amount) => _setVirtualization(amount.clamp(0.0, 100.0));

  void setAdvancedFx({
    required double rotation3d,
    required double pitchSemitones,
    required double loudness,
  }) =>
      _setAdvancedFx(
        rotation3d.clamp(0.0, 100.0),
        pitchSemitones.clamp(-12.0, 12.0),
        loudness.clamp(0.0, 100.0),
      );

  void setSoundModes({required bool soundBoost, required bool soundOptimize}) =>
      _setSoundModes(soundBoost, soundOptimize);

  void set3dAudio({required double speed, required double distance}) =>
      _set3dAudio?.call(speed.clamp(0.0, 100.0), distance.clamp(0.0, 100.0));

  List<double> getSpectrum() {
    _getSpectrum(_specBuf, 48);
    return List<double>.generate(48, (i) => _specBuf[i], growable: false);
  }

  void setMono(bool enabled) => _setMono(enabled);
  void setTempo(double tempo) => _setTempo(tempo.clamp(0.5, 2.0));
  void setCrossfadeMs(int ms) => _setCrossfadeMs(ms.clamp(0, 10000));
  void setBufferMs(int ms) => _setBufferMs(ms.clamp(10, 200));
  int get channels => _getChannels();
  int get bitsPerSample => _getBits();

  String? get currentFilePath {
    final buf = calloc<Uint8>(2048);
    try {
      final len = _getCurrentFile(buf, 2048);
      if (len <= 0) return null;
      return buf.cast<Utf8>().toDartString(length: len);
    } finally {
      calloc.free(buf);
    }
  }

  List<double> computeWaveform(String path) {
    final p = path.toNativeUtf8();
    try {
      _computeWaveform(p, _waveBuf, 72);
      return List<double>.generate(72, (i) => _waveBuf[i], growable: false);
    } finally {
      calloc.free(p);
    }
  }

  int get positionMs => _getPosMs();
  int get durationMs => _getDurMs();
  int get sampleRate => _getSr();
  bool get isPlaying => _isPlaying();
  bool get hasTrackEnded => _hasEnded();
  bool get consumeGaplessAdvanced => _consumeGapless();

  (double, double) getPeaks() {
    _getPeaks(_peakLBuf, _peakRBuf);
    return (_peakLBuf.value, _peakRBuf.value);
  }
}
