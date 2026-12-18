import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'data/languages_regions.dart';
import 'data/milk_presets_100.dart';
import 'data/presets.dart';
import 'engine/art_cache.dart';
import 'engine/melopii_ai.dart';
import 'engine/player_state.dart';
import 'engine/melopii_ffi.dart';
import 'screens/ai_tab.dart';
import 'screens/eq_tab.dart';
import 'screens/home_tab.dart';
import 'screens/library_tab.dart';
import 'screens/settings_tab.dart';
import 'theme/melopii_theme.dart';
import 'widgets/lyrics_sheet.dart';
import 'widgets/milk_visualizer.dart';
import 'widgets/morphing_player.dart';
import 'widgets/wave_seekbar.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSize = 250;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 << 20;
  SoundWebsEngine.instance.init();
  runApp(const MelopiiApp());
}

List<double> _computeWaveInIsolate(String path) {
  return SoundWebsEngine.instance.computeWaveform(path);
}

class MelopiiApp extends StatefulWidget {
  const MelopiiApp({super.key});

  @override
  State<MelopiiApp> createState() => _MelopiiAppState();
}

class _MelopiiAppState extends State<MelopiiApp> {
  MelopiiThemeStyle _themeStyle = MelopiiThemeStyle.piiPii;
  ColorScheme _scheme = const ColorScheme.dark(
    primary: SwTheme.defaultPrimary,
    secondary: SwTheme.defaultSecondary,
    surface: SwTheme.canvas,
    onPrimary: Color(0xFF1E175E),
  );

  Future<void> _updateDynamicColors(Uint8List? art, bool enabled, [int fallbackArgb = 0xFFC5C0FF, MelopiiThemeStyle? style]) async {
    if (style != null) {
      _themeStyle = style;
      SwTheme.activeStyle = style;
    }
    final isLight = _themeStyle == MelopiiThemeStyle.hollowLight;
    final isNoir = _themeStyle == MelopiiThemeStyle.noir;
    final canvas = isLight
        ? SwTheme.canvasLight
        : (isNoir ? SwTheme.canvasNoir : (_themeStyle == MelopiiThemeStyle.materialYou ? const Color(0xFF14161D) : SwTheme.canvas));

    if (isNoir) {
      if (!mounted) return;
      setState(() {
        _scheme = ColorScheme.dark(
          primary: const Color(0xFFF0F0F5),
          secondary: const Color(0xFF9E9EAC),
          surface: canvas,
          onPrimary: const Color(0xFF0A0A0E),
        );
      });
      return;
    }

    if (art == null || !enabled) {
      if (!mounted) return;
      final accent = Color(fallbackArgb);
      setState(() {
        _scheme = isLight
            ? ColorScheme.light(
                primary: Color.lerp(accent, const Color(0xFF4F46E5), 0.35) ?? accent,
                secondary: Color.lerp(accent, const Color(0xFF0284C7), 0.45) ?? SwTheme.defaultSecondary,
                surface: canvas,
                onPrimary: Colors.white,
              )
            : ColorScheme.dark(
                primary: accent,
                secondary: Color.lerp(accent, SwTheme.defaultSecondary, 0.45) ?? SwTheme.defaultSecondary,
                surface: canvas,
                onPrimary: const Color(0xFF1E175E),
              );
      });
      return;
    }
    try {
      final extracted = await ColorScheme.fromImageProvider(
        provider: MemoryImage(art),
        brightness: isLight ? Brightness.light : Brightness.dark,
      );
      if (mounted) setState(() => _scheme = extracted);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isLight = _themeStyle == MelopiiThemeStyle.hollowLight;
    final isNoir = _themeStyle == MelopiiThemeStyle.noir;
    final bg = isLight
        ? SwTheme.canvasLight
        : (isNoir ? SwTheme.canvasNoir : (_themeStyle == MelopiiThemeStyle.materialYou ? const Color(0xFF14161D) : SwTheme.canvas));
    return MaterialApp(
      title: 'Melopii',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const CupertinoScrollBehavior(),
      theme: ThemeData(
        useMaterial3: true,
        brightness: isLight ? Brightness.light : Brightness.dark,
        colorScheme: _scheme,
        scaffoldBackgroundColor: bg,
        fontFamily: 'sans-serif-rounded',
        fontFamilyFallback: const [
          'sans-serif-rounded',
          'Noto Sans',
          'Noto Sans Bengali',
          'Noto Sans Devanagari',
          'Noto Sans CJK JP',
          'Noto Sans CJK KR',
          'Noto Sans CJK SC',
          'Noto Sans Tamil',
          'Noto Sans Telugu',
          'Noto Sans Arabic',
          'Roboto',
        ],
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
      ),
      home: MelopiiShell(onArtChanged: _updateDynamicColors),
    );
  }
}

class MelopiiShell extends StatefulWidget {
  final void Function(Uint8List? art, bool dynamicEnabled, [int fallbackArgb, MelopiiThemeStyle? style]) onArtChanged;
  const MelopiiShell({super.key, required this.onArtChanged});

  @override
  State<MelopiiShell> createState() => _MelopiiShellState();
}

class _MelopiiShellState extends State<MelopiiShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _channel = MethodChannel('com.nholm.melopii/system');
  final _engine = SoundWebsEngine.instance;
  final _telemetry = PlayerTelemetry();
  final _libraryKey = GlobalKey<LibraryTabState>();
  final _homeKey = GlobalKey<HomeTabState>();
  final _settingsKey = GlobalKey<SettingsTabState>();
  final _guideDockLibKey = GlobalKey();
  final _guideDockEqKey = GlobalKey();
  final _guideDockSetKey = GlobalKey();
  late final AnimationController _tabSlideCtrl;
  int? _prevTab;
  int _slideDir = 1;
  bool _isDraggingTabs = false;
  double _dragProgress = 0.0;
  late final AnimationController _sheetCtrl;
  Rect? _playerMorphOrigin;
  int _idlePollSkip = 0;
  bool _onlineLoading = false;
  String? _resolvedOnlineUrl;
  ui.Image? _cachedBlurBg;
  int _cachedBlurKey = 0;

  Future<void> _updateCachedBlurBg(Uint8List? bytes) async {
    final key = bytes?.hashCode ?? 0;
    if (key == _cachedBlurKey) return;
    _cachedBlurKey = key;
    if (bytes == null) {
      if (mounted) setState(() => _cachedBlurBg = null);
      return;
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96, targetHeight: 96);
      final frame = await codec.getNextFrame();
      final src = frame.image;
      final rec = ui.PictureRecorder();
      final canvas = ui.Canvas(rec, const ui.Rect.fromLTWH(0, 0, 96, 96));
      final paint = ui.Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16);
      canvas.drawImageRect(
        src,
        ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
        const ui.Rect.fromLTWH(0, 0, 96, 96),
        paint,
      );
      final pic = rec.endRecording();
      final blurred = await pic.toImage(96, 96);
      src.dispose();
      if (mounted && _cachedBlurKey == key) {
        setState(() => _cachedBlurBg = blurred);
      }
    } catch (_) {}
  }

  int _tab = 2; // 0: Library, 1: Equalizer, 2: Home (Melopii), 3: Melopii AI, 4: Settings
  MelopiiThemeStyle _themeStyle = MelopiiThemeStyle.piiPii;
  bool _openPlayerOnTap = false;
  bool _dynamicColors = true;
  bool _colorfulKnobs = true;
  double _albumCornerRadius = 26.0;
  bool _showSeekButtons = false;
  String _playerControlStyle = 'fluffy';
  String _languageCode = 'en';
  late String _regionCode = resolveAutoRegion(PlatformDispatcher.instance.locale.countryCode);
  String _appIconVariant = 'auto';
  double _tempo = 1.0;
  double _visOpacity = 0.85;
  bool _gaplessPlayback = true;
  bool _resumeOnHeadset = true;
  bool _resumeOnBluetooth = true;
  bool _strictMediaKeys = true;
  bool _keepScreenOn = false;
  bool _restorePosition = true;
  int _crossfadeMs = 0;
  SeekbarStyle _seekbarStyle = SeekbarStyle.ecg;
  AlbumArtStyle _albumArtStyle = AlbumArtStyle.animeFrame;
  VisMode _visMode = VisMode.overshadow;
  VisAutoMode _visAutoMode = VisAutoMode.off;
  bool _firstGuideShown = false;
  final Set<String> _seenGuides = {};
  String? _activeGuideKey;
  bool _showIntro = true;
  bool _showFirstGuide = false;
  LibraryViewStyle _libraryViewStyle = LibraryViewStyle.listArt;
  bool _ignoreShortTracks = false;
  final Set<String> _excludedFolders = {};
  List<EqPreset> _userPresets = [];

  List<Map<String, dynamic>> _library = [];
  List<Map<String, dynamic>> _trash = [];
  List<Map<String, dynamic>> _queue = [];
  Set<String> get _trashPaths => _trash.map((e) => e['path'] as String? ?? '').toSet();
  int _queueIndex = -1;
  Uint8List? _albumArt;
  List<double> _waveformBars = List.filled(72, 0.25);

  bool _master = true;
  String _presetName = 'Nholm Default';
  double _preamp = 0.0;
  final List<double> _bands = List.of(kSoundWebsPresets.first.gains);
  bool _toneEnabled = true;
  double _bass = 50.0;
  double _treble = 50.0;
  double _balance = 0.0;
  bool _soundstageEnabled = true;
  double _stereoWidth = 500.0;
  bool _limiterEnabled = true;
  double _limiterThreshold = -1.0;
  final double _limiterRatio = 4.0;
  bool _reverbEnabled = false;
  double _reverbRoom = 45.0;
  double _reverbDamping = 40.0;
  double _reverbPreDelay = 18.0;
  double _reverbWidth = 75.0;
  double _reverbEchoDecay = 30.0;
  double _reverbMix = 22.0;
  double _virtualization = 0.0;
  double _rotation3d = 0.0;
  double _distance3d = 55.0;
  double _pitchSemitones = 0.0;
  double _loudness = 0.0;
  bool _notificationsEnabled = true;
  bool _picksNotificationsEnabled = true;
  bool _soundBoost = false;
  bool _soundOptimize = false;
  bool _monoEnabled = false;

  double _volumePercent = 75.0;
  bool _globalDsp = false;
  GlobalMediaFxMode _globalMediaFxMode = GlobalMediaFxMode.off;
  bool _callRingBoost = false;
  bool _callBooster = false;
  bool _ringtoneBooster = false;
  final List<double> _customGlobalBands = List.filled(10, 0.0);
  double _customGlobalPreamp = 0.0;
  double _customGlobalBass = 50.0;
  double _customGlobalTreble = 50.0;
  double _customGlobalBalance = 0.0;
  double _customGlobalVirtualize = 0.0;
  double _customGlobalReverbMix = 0.0;
  double _customGlobalRotation3d = 0.0;
  double _customGlobalPitch = 0.0;
  double _customGlobalLoudness = 0.0;
  bool _customGlobalBoost = false;
  bool _customGlobalOptimize = false;

  bool _smartEngineEnabled = false;
  SmartEngineMode _smartEngineMode = SmartEngineMode.auto;
  String _detectedSourceType = 'music';
  String _detectedSourceLabel = 'Music';
  String _detectedOutputType = 'device_speaker';
  String _detectedOutputLabel = 'Device Speaker';
  String _detectedDeviceId = 'out_device_speaker';
  String _detectedAppPackage = '';
  final Map<String, SmartProfile> _smartCustomProfiles = {};
  int _customAccentArgb = 0xFFC5C0FF;
  String _widgetStyle = 'frost';
  double _widgetCornerRadius = 26.0;
  double _widgetOpacity = 0.85;
  bool _widgetShowArt = true;
  bool _widgetShowProgress = true;
  bool _widgetShowControls = true;

  bool _dvcEnabled = true;
  bool _replayGainEnabled = false;
  bool _fadeOnPlayPause = true;
  int _bufferSizeMs = 40;
  String _resamplerQuality = 'SoX High';
  bool _launcherIconVisible = true;

  bool _visEnabled = true;
  late List<Map<String, dynamic>> _visPresets = kPortedMilkPresets
      .asMap()
      .entries
      .map((e) => <String, dynamic>{
            'name': e.value.name,
            'packName': e.value.style.label,
            'builtinIndex': e.key,
          })
      .toList();
  int _visIndex = 0;
  MilkPresetConfig _visConfig = kPortedMilkPresets.first;

  bool _shuffle = false;
  int _repeatMode = 0; // 0: Off, 1: Repeat All, 2: Repeat Cat, 3: Repeat Song
  final Map<String, int> _ratings = {};
  List<Map<String, dynamic>> _playlists = [];
  String? _lastPlayedPath;
  int _lastPlayedPosMs = 0;
  bool _pausedByFocus = false;
  String _outputDevice = 'Phone Speaker';
  int? _sleepMinutesRemaining;

  Timer? _pollTimer;
  Timer? _sleepTimer;
  Timer? _saveDebounce;
  int _saveTick = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sheetCtrl = AnimationController(vsync: this, value: 0.0);
    _tabSlideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1.0,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && _prevTab != null) {
          setState(() => _prevTab = null);
        }
      });
    Future.delayed(const Duration(milliseconds: 1250), () {
      if (mounted) {
        setState(() {
          _showIntro = false;
          _triggerGuideFor('library');
        });
      }
    });
    _loadSavedState().then((_) {
      _applyAllDsp();
      _engine.setTempo(_tempo);
      _engine.setCrossfadeMs(_crossfadeMs);
      _channel.invokeMethod('setKeepScreenOn', {'enable': _keepScreenOn});
      _scanLibrary();
    });
    _refreshSystemAudio();
    _loadVisPacks();
    _loadLauncherIconState();
    _loadUserPresets();
    _loadPlaylists();
    MelopiiAiEngine.instance.onHistoryChanged = _scheduleSaveState;
    Future.delayed(const Duration(milliseconds: 350), () async {
      try {
        final act = await _channel.invokeMethod<String>('consumeLaunchAction');
        if (act == 'open_widget_studio' && mounted) {
          _switchTab(4);
          Future.delayed(const Duration(milliseconds: 120), () {
            _settingsKey.currentState?.openWidgetStudio();
          });
        }
      } catch (_) {}
    });

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onLaunchAction') {
        final act = (call.arguments as Map?)?['action'] as String?;
        if (act == 'open_widget_studio' && mounted) {
          _switchTab(4);
          Future.delayed(const Duration(milliseconds: 120), () {
            _settingsKey.currentState?.openWidgetStudio();
          });
        }
      } else if (call.method == 'onVolumeChanged') {
        final pct = (call.arguments as num?)?.toDouble();
        if (pct != null && mounted) {
          setState(() => _volumePercent = pct.clamp(0.0, 100.0));
        }
      } else if (call.method == 'onMediaAction') {
        switch (call.arguments) {
          case 'play_pause':
            _togglePlayPause();
          case 'next':
            _playNext();
          case 'prev':
            _playPrev();
        }
      } else if (call.method == 'onVoiceAiQuery') {
        final q = (call.arguments as Map?)?['query'] as String? ?? '';
        if (q.isNotEmpty) {
          final res = await MelopiiAiEngine.instance.processPrompt(
            prompt: q,
            library: _visibleLibrary,
            regionCode: _regionCode,
            languageCode: _languageCode,
          );
          await _executeAiAction(res);
        }
      } else if (call.method == 'onAudioEvent') {
        switch (call.arguments) {
          case 'becoming_noisy':
          case 'device_disconnected':
            if (_telemetry.isPlaying) {
              _engine.pause();
              if (_queueIndex >= 0 && _queueIndex < _queue.length) _updateNotification(_queue[_queueIndex], false);
            }
          case 'focus_loss':
            if (_telemetry.isPlaying) {
              _pausedByFocus = true;
              _engine.pause();
              if (_queueIndex >= 0 && _queueIndex < _queue.length) _updateNotification(_queue[_queueIndex], false);
            }
          case 'focus_gain':
            if (_pausedByFocus) {
              _pausedByFocus = false;
              _engine.resume();
              if (_queueIndex >= 0 && _queueIndex < _queue.length) _updateNotification(_queue[_queueIndex], true);
            }
          case 'headset_connected':
            if (_resumeOnHeadset && !_telemetry.isPlaying && _queueIndex >= 0 && _queueIndex < _queue.length) {
              _engine.resume();
              _updateNotification(_queue[_queueIndex], true);
            }
          case 'bt_connected':
          case 'bluetooth_connected':
            if (_resumeOnBluetooth && !_telemetry.isPlaying && _queueIndex >= 0 && _queueIndex < _queue.length) {
              _engine.resume();
              _updateNotification(_queue[_queueIndex], true);
            }
        }
      } else if (call.method == 'onSmartAudioContext') {
        final map = call.arguments as Map<dynamic, dynamic>?;
        if (map != null && mounted) {
          setState(() {
            _detectedSourceType = map['sourceType'] as String? ?? _detectedSourceType;
            _detectedSourceLabel = map['sourceLabel'] as String? ?? _detectedSourceLabel;
            _detectedOutputType = map['outputType'] as String? ?? _detectedOutputType;
            _detectedOutputLabel = map['outputLabel'] as String? ?? _detectedOutputLabel;
            _detectedDeviceId = map['deviceId'] as String? ?? 'out_$_detectedOutputType';
            _detectedAppPackage = map['activeAppPackage'] as String? ?? _detectedAppPackage;
            _outputDevice = _detectedOutputLabel;
          });
          if (_smartEngineEnabled) _applySmartEngineProfile();
        }
      } else if (call.method == 'onSpotifyImportProgress') {
        final map = call.arguments as Map<dynamic, dynamic>?;
        if (map != null) {
          final m = (map['matched'] as num?)?.toInt() ?? 0;
          final t = (map['total'] as num?)?.toInt() ?? 0;
          LibraryTabState.spotifyProgress.value = (m, t);
        }
      }
    });
    _refreshSmartAudioContext();

    _pollTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted) return;
      if (!_telemetry.isPlaying && (++_idlePollSkip % 4 != 0)) return;
      _telemetry.poll(
        _visEnabled && _sheetCtrl.value > 0.35,
        spinPhase: _visEnabled && _visMode == VisMode.withAlbumArt,
      );
      if (_telemetry.gaplessAdvanced && _queue.isNotEmpty) {
        _telemetry.gaplessAdvanced = false;
        final nextIdx = (_queueIndex + 1 < _queue.length) ? _queueIndex + 1 : (_repeatMode == 1 ? 0 : -1);
        if (nextIdx >= 0) {
          _onGaplessTrackChanged(nextIdx);
        }
      } else if (_telemetry.trackEnded && _queue.isNotEmpty) {
        _playNext();
      }
      if (_telemetry.isPlaying && ++_saveTick >= 80) {
        _saveTick = 0;
        _saveStateNow();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _saveStateNow();
    }
  }

  Future<void> _loadSavedState() async {
    try {
      final raw = await _channel.invokeMethod<String>('loadSettingsJson');
      if (raw == null || raw.isEmpty) return;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _master = m['master'] as bool? ?? _master;
        _presetName = m['presetName'] as String? ?? _presetName;
        _preamp = (m['preamp'] as num?)?.toDouble() ?? _preamp;
        final b = m['bands'] as List<dynamic>?;
        if (b != null && b.length == 10) {
          for (int i = 0; i < 10; i++) {
            _bands[i] = (b[i] as num).toDouble();
          }
        }
        _toneEnabled = m['toneEnabled'] as bool? ?? _toneEnabled;
        _bass = (m['bass'] as num?)?.toDouble() ?? _bass;
        _treble = (m['treble'] as num?)?.toDouble() ?? _treble;
        _balance = (m['balance'] as num?)?.toDouble() ?? _balance;
        _soundstageEnabled = m['soundstageEnabled'] as bool? ?? _soundstageEnabled;
        _stereoWidth = (m['stereoWidth'] as num?)?.toDouble() ?? _stereoWidth;
        _limiterEnabled = m['limiterEnabled'] as bool? ?? _limiterEnabled;
        _limiterThreshold = (m['limiterThreshold'] as num?)?.toDouble() ?? _limiterThreshold;
        _reverbEnabled = m['reverbEnabled'] as bool? ?? _reverbEnabled;
        _reverbRoom = (m['reverbRoom'] as num?)?.toDouble() ?? _reverbRoom;
        _reverbDamping = (m['reverbDamping'] as num?)?.toDouble() ?? _reverbDamping;
        _reverbPreDelay = (m['reverbPreDelay'] as num?)?.toDouble() ?? _reverbPreDelay;
        _reverbWidth = (m['reverbWidth'] as num?)?.toDouble() ?? _reverbWidth;
        _reverbEchoDecay = (m['reverbEchoDecay'] as num?)?.toDouble() ?? _reverbEchoDecay;
        _reverbMix = (m['reverbMix'] as num?)?.toDouble() ?? _reverbMix;
        _virtualization = (m['virtualization'] as num?)?.toDouble() ?? _virtualization;
        _rotation3d = (m['rotation3d'] as num?)?.toDouble() ?? _rotation3d;
        _distance3d = (m['distance3d'] as num?)?.toDouble() ?? _distance3d;
        _pitchSemitones = (m['pitchSemitones'] as num?)?.toDouble() ?? _pitchSemitones;
        _loudness = (m['loudness'] as num?)?.toDouble() ?? _loudness;
        _notificationsEnabled = m['notificationsEnabled'] as bool? ?? _notificationsEnabled;
        _picksNotificationsEnabled = m['picksNotificationsEnabled'] as bool? ?? _picksNotificationsEnabled;
        final tsIdx = (m['themeStyle'] as num?)?.toInt() ?? 0;
        if (tsIdx >= 0 && tsIdx < MelopiiThemeStyle.values.length) {
          _themeStyle = MelopiiThemeStyle.values[tsIdx];
        }
        MelopiiAiEngine.instance.importChatLog(m['aiChatHistory']);
        _soundBoost = m['soundBoost'] as bool? ?? _soundBoost;
        _soundOptimize = m['soundOptimize'] as bool? ?? _soundOptimize;
        _monoEnabled = m['monoEnabled'] as bool? ?? _monoEnabled;
        _tempo = (m['tempo'] as num?)?.toDouble() ?? _tempo;
        _dynamicColors = m['dynamicColors'] as bool? ?? _dynamicColors;
        _colorfulKnobs = m['colorfulKnobs'] as bool? ?? _colorfulKnobs;
        _openPlayerOnTap = m['openPlayerOnTap'] as bool? ?? _openPlayerOnTap;
        _albumCornerRadius = (m['albumCornerRadius'] as num?)?.toDouble() ?? _albumCornerRadius;
        _showSeekButtons = m['showSeekButtons'] as bool? ?? _showSeekButtons;
        _playerControlStyle = m['playerControlStyle'] as String? ?? _playerControlStyle;
        _languageCode = m['languageCode'] as String? ?? _languageCode;
        _regionCode = m['regionCode'] as String? ?? _regionCode;
        _appIconVariant = m['appIconVariant'] as String? ?? _appIconVariant;
        final aiModeIdx = (m['aiMode'] as num?)?.toInt() ?? 0;
        if (aiModeIdx >= 0 && aiModeIdx < AiProviderMode.values.length) {
          MelopiiAiEngine.instance.mode = AiProviderMode.values[aiModeIdx];
        }
        MelopiiAiEngine.instance.geminiKey = m['geminiKey'] as String? ?? '';
        MelopiiAiEngine.instance.groqKey = m['groqKey'] as String? ?? '';
        if (_appIconVariant == 'auto') {
          _channel.invokeMethod('setAppIconVariant', {'variant': 'auto'});
        }
        final rawTrash = m['trash'] as List<dynamic>?;
        if (rawTrash != null) {
          _trash = rawTrash.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
        _visEnabled = m['visEnabled'] as bool? ?? _visEnabled;
        _visOpacity = (m['visOpacity'] as num?)?.toDouble() ?? _visOpacity;
        _gaplessPlayback = m['gaplessPlayback'] as bool? ?? _gaplessPlayback;
        _resumeOnHeadset = m['resumeOnHeadset'] as bool? ?? _resumeOnHeadset;
        _resumeOnBluetooth = m['resumeOnBluetooth'] as bool? ?? _resumeOnBluetooth;
        _strictMediaKeys = m['strictMediaKeys'] as bool? ?? _strictMediaKeys;
        _keepScreenOn = m['keepScreenOn'] as bool? ?? _keepScreenOn;
        _restorePosition = m['restorePosition'] as bool? ?? _restorePosition;
        _crossfadeMs = (m['crossfadeMs'] as num?)?.toInt() ?? _crossfadeMs;
        _globalDsp = m['globalDsp'] as bool? ?? _globalDsp;
        final gmIdx = (m['globalMediaFxMode'] as num?)?.toInt();
        if (gmIdx != null && gmIdx >= 0 && gmIdx < GlobalMediaFxMode.values.length) {
          _globalMediaFxMode = GlobalMediaFxMode.values[gmIdx];
        } else if (_globalDsp) {
          _globalMediaFxMode = GlobalMediaFxMode.followMain;
        }
        _callRingBoost = m['callRingBoost'] as bool? ?? _callRingBoost;
        _callBooster = m['callBooster'] as bool? ?? _callRingBoost;
        _ringtoneBooster = m['ringtoneBooster'] as bool? ?? _callRingBoost;
        _smartEngineEnabled = m['smartEngineEnabled'] as bool? ?? _smartEngineEnabled;
        final smIdx = (m['smartEngineMode'] as num?)?.toInt();
        if (smIdx != null && smIdx >= 0 && smIdx < SmartEngineMode.values.length) {
          _smartEngineMode = SmartEngineMode.values[smIdx];
        }
        _dvcEnabled = m['dvcEnabled'] as bool? ?? _dvcEnabled;
        _replayGainEnabled = m['replayGainEnabled'] as bool? ?? _replayGainEnabled;
        _fadeOnPlayPause = m['fadeOnPlayPause'] as bool? ?? _fadeOnPlayPause;
        _bufferSizeMs = (m['bufferSizeMs'] as num?)?.toInt() ?? _bufferSizeMs;
        _resamplerQuality = m['resamplerQuality'] as String? ?? _resamplerQuality;
        _customAccentArgb = (m['customAccentArgb'] as num?)?.toInt() ?? _customAccentArgb;
        _widgetStyle = m['widgetStyle'] as String? ?? _widgetStyle;
        _widgetCornerRadius = (m['widgetCornerRadius'] as num?)?.toDouble() ?? _widgetCornerRadius;
        _widgetOpacity = (m['widgetOpacity'] as num?)?.toDouble() ?? _widgetOpacity;
        _widgetShowArt = m['widgetShowArt'] as bool? ?? _widgetShowArt;
        _widgetShowProgress = m['widgetShowProgress'] as bool? ?? _widgetShowProgress;
        _widgetShowControls = m['widgetShowControls'] as bool? ?? _widgetShowControls;
        _shuffle = m['shuffle'] as bool? ?? _shuffle;
        _repeatMode = (m['repeatMode'] as num?)?.toInt() ?? _repeatMode;
        _lastPlayedPath = m['lastPath'] as String?;
        _lastPlayedPosMs = (m['lastPosMs'] as num?)?.toInt() ?? 0;
        final sbIdx = (m['seekbarStyle'] as num?)?.toInt();
        if (sbIdx != null && sbIdx >= 0 && sbIdx < SeekbarStyle.values.length) {
          _seekbarStyle = SeekbarStyle.values[sbIdx];
        }
        final artIdx = (m['albumArtStyle'] as num?)?.toInt();
        if (artIdx != null && artIdx >= 0 && artIdx < AlbumArtStyle.values.length) {
          _albumArtStyle = AlbumArtStyle.values[artIdx];
        }
        final visIdx = (m['visMode'] as num?)?.toInt();
        if (visIdx != null && visIdx >= 0 && visIdx < VisMode.values.length) {
          _visMode = VisMode.values[visIdx];
        }
        final vaIdx = (m['visAutoMode'] as num?)?.toInt();
        if (vaIdx != null && vaIdx >= 0 && vaIdx < VisAutoMode.values.length) {
          _visAutoMode = VisAutoMode.values[vaIdx];
        }
        _firstGuideShown = m['firstGuideShown'] as bool? ?? false;
        final rawGuides = m['seenGuides'] as List<dynamic>?;
        if (rawGuides != null) {
          _seenGuides.addAll(rawGuides.map((e) => e.toString()));
        } else if (_firstGuideShown) {
          _seenGuides.addAll({'library', 'eq', 'settings', 'player'});
        }
        final libIdx = (m['libraryViewStyle'] as num?)?.toInt();
        if (libIdx != null && libIdx >= 0 && libIdx < LibraryViewStyle.values.length) {
          _libraryViewStyle = LibraryViewStyle.values[libIdx];
        }
        _ignoreShortTracks = m['ignoreShortTracks'] as bool? ?? _ignoreShortTracks;
        final excl = m['excludedFolders'] as List<dynamic>?;
        if (excl != null) {
          _excludedFolders
            ..clear()
            ..addAll(excl.cast<String>());
        }
        final rat = m['ratings'] as Map<String, dynamic>?;
        if (rat != null) {
          _ratings.clear();
          rat.forEach((k, v) => _ratings[k] = (v as num).toInt());
        }
      });
    } catch (_) {}
  }

  void _scheduleSaveState() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), _saveStateNow);
  }

  void _saveStateNow() {
    final curPath = _engine.currentFilePath ??
        ((_queueIndex >= 0 && _queueIndex < _queue.length) ? _queue[_queueIndex]['path'] as String? : _lastPlayedPath);
    final payload = jsonEncode({
        'master': _master,
        'presetName': _presetName,
        'preamp': _preamp,
        'bands': _bands,
        'toneEnabled': _toneEnabled,
        'bass': _bass,
        'treble': _treble,
        'balance': _balance,
        'soundstageEnabled': _soundstageEnabled,
        'stereoWidth': _stereoWidth,
        'limiterEnabled': _limiterEnabled,
        'limiterThreshold': _limiterThreshold,
        'reverbEnabled': _reverbEnabled,
        'reverbRoom': _reverbRoom,
        'reverbDamping': _reverbDamping,
        'reverbPreDelay': _reverbPreDelay,
        'reverbWidth': _reverbWidth,
        'reverbEchoDecay': _reverbEchoDecay,
        'reverbMix': _reverbMix,
        'virtualization': _virtualization,
        'rotation3d': _rotation3d,
        'distance3d': _distance3d,
        'pitchSemitones': _pitchSemitones,
        'loudness': _loudness,
        'notificationsEnabled': _notificationsEnabled,
        'picksNotificationsEnabled': _picksNotificationsEnabled,
        'themeStyle': _themeStyle.index,
        'aiChatHistory': MelopiiAiEngine.instance.exportChatLog(),
        'soundBoost': _soundBoost,
        'soundOptimize': _soundOptimize,
        'monoEnabled': _monoEnabled,
        'tempo': _tempo,
        'dynamicColors': _dynamicColors,
        'colorfulKnobs': _colorfulKnobs,
        'openPlayerOnTap': _openPlayerOnTap,
        'albumCornerRadius': _albumCornerRadius,
        'showSeekButtons': _showSeekButtons,
        'playerControlStyle': _playerControlStyle,
        'languageCode': _languageCode,
        'regionCode': _regionCode,
        'appIconVariant': _appIconVariant,
        'aiMode': MelopiiAiEngine.instance.mode.index,
        'geminiKey': MelopiiAiEngine.instance.geminiKey,
        'groqKey': MelopiiAiEngine.instance.groqKey,
        'trash': _trash,
        'visEnabled': _visEnabled,
        'visOpacity': _visOpacity,
        'gaplessPlayback': _gaplessPlayback,
        'resumeOnHeadset': _resumeOnHeadset,
        'resumeOnBluetooth': _resumeOnBluetooth,
        'strictMediaKeys': _strictMediaKeys,
        'keepScreenOn': _keepScreenOn,
        'restorePosition': _restorePosition,
        'crossfadeMs': _crossfadeMs,
        'globalDsp': _globalDsp,
        'globalMediaFxMode': _globalMediaFxMode.index,
        'callRingBoost': _callRingBoost,
        'callBooster': _callBooster,
        'ringtoneBooster': _ringtoneBooster,
        'smartEngineEnabled': _smartEngineEnabled,
        'smartEngineMode': _smartEngineMode.index,
        'dvcEnabled': _dvcEnabled,
        'replayGainEnabled': _replayGainEnabled,
        'fadeOnPlayPause': _fadeOnPlayPause,
        'bufferSizeMs': _bufferSizeMs,
        'resamplerQuality': _resamplerQuality,
        'customAccentArgb': _customAccentArgb,
        'widgetStyle': _widgetStyle,
        'widgetCornerRadius': _widgetCornerRadius,
        'widgetOpacity': _widgetOpacity,
        'widgetShowArt': _widgetShowArt,
        'widgetShowProgress': _widgetShowProgress,
        'widgetShowControls': _widgetShowControls,
        'shuffle': _shuffle,
        'repeatMode': _repeatMode,
        'lastPath': curPath,
        'lastPosMs': _telemetry.positionMs,
        'seekbarStyle': _seekbarStyle.index,
        'albumArtStyle': _albumArtStyle.index,
        'visMode': _visMode.index,
        'visAutoMode': _visAutoMode.index,
        'firstGuideShown': _firstGuideShown,
        'seenGuides': _seenGuides.toList(),
        'libraryViewStyle': _libraryViewStyle.index,
        'ignoreShortTracks': _ignoreShortTracks,
        'excludedFolders': _excludedFolders.toList(),
        'ratings': _ratings,
      });
      _channel.invokeMethod('saveSettingsJson', {'json': payload});
  }

  Future<void> _loadPlaylists() async {
    try {
      final raw = await _channel.invokeMethod<String>('loadPlaylistsJson');
      if (raw != null && mounted) {
        final list = jsonDecode(raw) as List<dynamic>;
        setState(() => _playlists = list.map((e) => Map<String, dynamic>.from(e as Map)).toList());
      }
    } catch (_) {}
  }

  Future<void> _savePlaylists() async {
    await _channel.invokeMethod('savePlaylistsJson', {'json': jsonEncode(_playlists)});
  }

  void _createPlaylistDialog([String? initialTrackPath]) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A22),
        title: const Text('New Playlist'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'Playlist name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final name = ctrl.text.trim();
              if (name.isEmpty) return;
              setState(() {
                _playlists.add({
                  'name': name,
                  'paths': initialTrackPath != null ? [initialTrackPath] : <String>[],
                });
              });
              _savePlaylists();
              Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _addToPlaylistDialog(Map<String, dynamic> track) {
    final path = track['path'] as String?;
    if (path == null) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: const Text('Create New Playlist'),
              onTap: () {
                Navigator.pop(ctx);
                _createPlaylistDialog(path);
              },
            ),
            ..._playlists.map((pl) {
              return ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: Text(pl['name'] as String? ?? 'Playlist'),
                onTap: () {
                  setState(() {
                    final paths = List<String>.from(pl['paths'] as List<dynamic>? ?? []);
                    if (!paths.contains(path)) paths.add(path);
                    pl['paths'] = paths;
                  });
                  _savePlaylists();
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveDebounce?.cancel();
    _pollTimer?.cancel();
    _sleepTimer?.cancel();
    _sheetCtrl.dispose();
    _tabSlideCtrl.dispose();
    _telemetry.dispose();
    super.dispose();
  }

  void _animateSheet(double target, {double velocity = 0.0}) {
    if (target <= 0.1 && _queueIndex >= 0 && _queueIndex < _queue.length) {
      final path = _queue[_queueIndex]['path'] as String?;
      final rect = (_tab == 2 ? _homeKey.currentState?.rectForTrack(path) : null) ??
          _libraryKey.currentState?.rectForTrack(path);
      if (rect != null) _playerMorphOrigin = rect;
    }
    _sheetCtrl.animateTo(
      target.clamp(0.0, 1.0),
      duration: Duration(milliseconds: velocity.abs() > 800 ? 230 : 300),
      curve: Curves.easeOutQuart,
    );
    if (target >= 0.9) {
      Future.delayed(const Duration(milliseconds: 340), () {
        if (mounted && _sheetCtrl.value > 0.8) _triggerGuideFor('player');
      });
    }
  }

  void _applyAllDsp() {
    _engine.setMasterEnabled(_master);
    _engine.setPreamp(_preamp);
    for (int i = 0; i < 10; i++) {
      _engine.setEqBand(i, _bands[i]);
    }
    _engine.setTone(_bass, _treble, _balance, _toneEnabled);
    _engine.setSoundstage(_stereoWidth, _soundstageEnabled);
    _engine.setVirtualization(_virtualization);
    _engine.setLimiter(_limiterThreshold, _limiterRatio, _limiterEnabled);
    _engine.setReverbFull(
      roomSize: _reverbRoom,
      damping: _reverbDamping,
      preDelay: _reverbPreDelay,
      width: _reverbWidth,
      echoDecay: _reverbEchoDecay,
      mix: _reverbMix,
      enabled: _reverbEnabled,
    );
    _engine.setAdvancedFx(
      rotation3d: _rotation3d,
      pitchSemitones: _pitchSemitones,
      loudness: _loudness,
    );
    _engine.set3dAudio(speed: _rotation3d, distance: _distance3d);
    _engine.setSoundModes(soundBoost: _soundBoost, soundOptimize: _soundOptimize);
    _engine.setMono(_monoEnabled);
    _syncGlobalDsp();
  }

  Future<void> _refreshSmartAudioContext() async {
    try {
      final map = await _channel.invokeMethod<Map<dynamic, dynamic>>('getSmartAudioContext');
      if (map != null && mounted) {
        setState(() {
          _detectedSourceType = map['sourceType'] as String? ?? _detectedSourceType;
          _detectedSourceLabel = map['sourceLabel'] as String? ?? _detectedSourceLabel;
          _detectedOutputType = map['outputType'] as String? ?? _detectedOutputType;
          _detectedOutputLabel = map['outputLabel'] as String? ?? _detectedOutputLabel;
          _detectedDeviceId = map['deviceId'] as String? ?? 'out_$_detectedOutputType';
          _detectedAppPackage = map['activeAppPackage'] as String? ?? _detectedAppPackage;
          _outputDevice = _detectedOutputLabel;
        });
        if (_smartEngineEnabled) _applySmartEngineProfile();
      }
    } catch (_) {}
  }

  void _applySmartEngineProfile() {
    if (!_smartEngineEnabled) return;
    final srcKey = 'src_$_detectedSourceType';
    final outKey = 'out_$_detectedOutputType';
    final appProf = (_smartEngineMode == SmartEngineMode.custom && _detectedAppPackage.isNotEmpty)
        ? _smartCustomProfiles['app_$_detectedAppPackage']
        : null;
    final srcProf = appProf ??
        (_smartEngineMode == SmartEngineMode.custom ? _smartCustomProfiles[srcKey] : null) ??
        kDefaultSmartProfiles[srcKey] ??
        kDefaultSmartProfiles['src_music']!;
    final outProf = (_smartEngineMode == SmartEngineMode.custom
            ? (_smartCustomProfiles[_detectedDeviceId] ?? _smartCustomProfiles[outKey])
            : null) ??
        kDefaultSmartProfiles[outKey] ??
        kDefaultSmartProfiles['out_device_speaker']!;

    final blendedBands = List<double>.generate(
      10,
      (i) => ((srcProf.bands[i] * 0.65) + (outProf.bands[i] * 0.35)).clamp(-15.0, 15.0),
    );
    final blendedBass = ((srcProf.bass + outProf.bass) * 0.5).clamp(0.0, 100.0);
    final blendedTreble = ((srcProf.treble + outProf.treble) * 0.5).clamp(0.0, 100.0);
    final blendedVirt = ((srcProf.virtualize * 0.7) + (outProf.virtualize * 0.3)).clamp(0.0, 100.0);

    setState(() {
      _presetName = _smartEngineMode == SmartEngineMode.auto
          ? 'Smart: ${srcProf.label}'
          : 'Custom: ${srcProf.label}';
      for (int i = 0; i < 10; i++) {
        _bands[i] = blendedBands[i];
        _engine.setEqBand(i, blendedBands[i]);
      }
      _bass = blendedBass;
      _treble = blendedTreble;
      _virtualization = blendedVirt;
    });
    _engine.setTone(_bass, _treble, _balance, _toneEnabled);
    _engine.setVirtualization(_virtualization);
    _syncGlobalDsp();
  }

  Future<void> _syncWidgets() async {
    _scheduleSaveState();
    try {
      await _channel.invokeMethod('updateWidgets', {
        'style': _widgetStyle,
        'cornerRadius': _widgetCornerRadius,
        'opacity': _widgetOpacity,
        'showArt': _widgetShowArt,
        'showProgress': _widgetShowProgress,
        'showControls': _widgetShowControls,
        'accentArgb': _customAccentArgb,
      });
    } catch (_) {}
  }

  Future<void> _syncGlobalDsp() async {
    _scheduleSaveState();
    final active = _globalMediaFxMode != GlobalMediaFxMode.off || _globalDsp;
    final useCustom = _globalMediaFxMode == GlobalMediaFxMode.custom;
    final bands = useCustom ? _customGlobalBands : _bands;
    final bass = useCustom ? _customGlobalBass : _bass;
    final virt = useCustom
        ? (_customGlobalVirtualize * 10.0)
        : (_soundstageEnabled ? (_virtualization * 10.0).clamp(0.0, 1000.0) : 0.0);
    final loud = useCustom
        ? (_customGlobalLoudness * 10.0 + (_customGlobalBoost ? 250.0 : 0.0))
        : (_loudness * 10.0 + (_soundBoost ? 250.0 : 0.0) + (_preamp * 50.0)).clamp(0.0, 1200.0);
    final revPreset = useCustom && _customGlobalReverbMix > 10.0 ? 2 : (_reverbEnabled && _reverbMix > 10.0 ? 2 : 0);
    try {
      await _channel.invokeMethod('applyGlobalDsp', {
        'enabled': active && _master,
        'bands': bands,
        'bassStrength': ((bass - 50.0) * 16.0).clamp(0.0, 1000.0).toInt(),
        'virtualizerStrength': virt.toInt().clamp(0, 1000),
        'loudnessMb': loud.toInt().clamp(0, 1200),
        'reverbPreset': revPreset,
      });
    } catch (_) {}
  }

  Future<void> _loadLauncherIconState() async {
    try {
      final v = await _channel.invokeMethod<bool>('isLauncherIconVisible');
      if (v != null && mounted) setState(() => _launcherIconVisible = v);
    } catch (_) {}
  }

  Future<void> _loadVisPacks() async {
    try {
      final list = await _channel.invokeMethod<List<dynamic>>('listVisPresets');
      if (list != null && list.isNotEmpty && mounted) {
        final builtins = kPortedMilkPresets
            .asMap()
            .entries
            .map((e) => <String, dynamic>{
                  'name': e.value.name,
                  'packName': e.value.style.label,
                  'builtinIndex': e.key,
                })
            .toList();
        setState(() {
          _visPresets = [
            ...builtins,
            ...list.map((e) => Map<String, dynamic>.from(e as Map)),
          ];
        });
      }
    } catch (_) {}
  }

  Future<void> _selectVisPreset(int index) async {
    if (index < 0 || index >= _visPresets.length) return;
    final p = _visPresets[index];
    final builtinIdx = p['builtinIndex'] as int?;
    if (builtinIdx != null && builtinIdx >= 0 && builtinIdx < kPortedMilkPresets.length) {
      setState(() {
        _visIndex = index;
        _visConfig = kPortedMilkPresets[builtinIdx];
      });
      return;
    }
    try {
      final parsed = await _channel.invokeMethod<Map<dynamic, dynamic>>('loadVisPreset', {
        'package': p['package'],
        'file': p['file'],
      });
      if (parsed != null && mounted) {
        setState(() {
          _visIndex = index;
          _visConfig = MilkPresetConfig.fromMap(parsed);
        });
      }
    } catch (_) {}
  }

  void _cycleVisualizer() {
    if (_visPresets.isEmpty) {
      setState(() => _visEnabled = !_visEnabled);
      return;
    }
    if (!_visEnabled) setState(() => _visEnabled = true);
    _selectVisPreset((_visIndex + 1) % _visPresets.length);
  }

  Future<void> _refreshSystemAudio() async {
    try {
      final info = await _channel.invokeMethod<Map<dynamic, dynamic>>('getAudioSystemInfo');
      if (info != null && mounted) {
        setState(() {
          _outputDevice = info['output'] as String? ?? 'Phone Speaker';
          _volumePercent = (info['volumePercent'] as num?)?.toDouble() ?? 75.0;
        });
      }
    } catch (_) {}
  }

  Future<void> _scanLibrary() async {
    try {
      final res = await _channel.invokeMethod<List<dynamic>>('scanAudioTracks');
      final tagRaw = await _channel.invokeMethod<String>('loadTagOverrides');
      Map<String, dynamic> tagOverrides = {};
      if (tagRaw != null && tagRaw.isNotEmpty) {
        try {
          tagOverrides = jsonDecode(tagRaw) as Map<String, dynamic>;
        } catch (_) {}
      }
      if (res != null && mounted) {
        final list = res.map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          final ov = tagOverrides[m['path']] as Map<String, dynamic>?;
          if (ov != null) {
            if ((ov['title'] as String? ?? '').isNotEmpty) m['title'] = ov['title'];
            if ((ov['artist'] as String? ?? '').isNotEmpty) m['artist'] = ov['artist'];
            if ((ov['album'] as String? ?? '').isNotEmpty) m['album'] = ov['album'];
            if ((ov['genre'] as String? ?? '').isNotEmpty) m['genre'] = ov['genre'];
          }
          return m;
        }).toList();
        setState(() {
          _library = list;
          if (_queue.isEmpty) _queue = list;
        });
        final livePath = _engine.currentFilePath;
        if (livePath != null && livePath.isNotEmpty) {
          final liveIdx = list.indexWhere((t) => t['path'] == livePath);
          if (liveIdx >= 0) {
            await _attachToLiveTrack(list, liveIdx);
            return;
          }
        }
        if (_restorePosition && _queueIndex < 0 && _lastPlayedPath != null) {
          final idx = list.indexWhere((t) => t['path'] == _lastPlayedPath);
          if (idx >= 0) {
            await _playQueueIndex(list, idx, autoPlay: false, seekMs: _lastPlayedPosMs);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _attachToLiveTrack(List<Map<String, dynamic>> queue, int index) async {
    if (queue.isEmpty || index < 0 || index >= queue.length) return;
    final t = queue[index];
    final path = t['path'] as String;
    final nextIdx = (index + 1 < queue.length) ? index + 1 : (_repeatMode == 1 ? 0 : -1);
    _engine.setNextFile((_gaplessPlayback && nextIdx >= 0) ? queue[nextIdx]['path'] as String : null);
    final cachedArt = AlbumArtCache.instance.getCached(path);
    setState(() {
      _queue = queue;
      _queueIndex = index;
      _albumArt = cachedArt;
    });
    widget.onArtChanged(cachedArt, _dynamicColors);
    _updateNotification(t, _engine.isPlaying);
    compute(_computeWaveInIsolate, path).then((bars) {
      if (mounted && _queueIndex == index) {
        setState(() => _waveformBars = bars);
      }
    });
    if (cachedArt == null) {
      AlbumArtCache.instance.load(path).then((art) {
        if (mounted && _queueIndex == index) {
          setState(() => _albumArt = art);
          widget.onArtChanged(art, _dynamicColors);
        }
      });
    }
  }

  void _applyVisAutoAdvance(int trackDelta) {
    if (!_visEnabled || _visPresets.isEmpty || _visAutoMode == VisAutoMode.off) return;
    int next = _visIndex;
    switch (_visAutoMode) {
      case VisAutoMode.off:
        return;
      case VisAutoMode.random:
        if (_visPresets.length > 1) {
          final rng = math.Random();
          do {
            next = rng.nextInt(_visPresets.length);
          } while (next == _visIndex);
        }
      case VisAutoMode.linear:
        next = (_visIndex + 1) % _visPresets.length;
      case VisAutoMode.followMusic:
        next = (_visIndex + (trackDelta >= 0 ? 1 : -1)) % _visPresets.length;
        if (next < 0) next += _visPresets.length;
    }
    _selectVisPreset(next);
  }

  Future<void> _playQueueIndex(List<Map<String, dynamic>> queue, int index, {bool autoPlay = true, int seekMs = 0, bool expandPlayer = false}) async {
    if (queue.isEmpty || index < 0 || index >= queue.length) return;
    final delta = (_queueIndex >= 0 && index < _queueIndex) ? -1 : 1;
    if (autoPlay && _queueIndex >= 0 && (queue != _queue || index != _queueIndex)) {
      _applyVisAutoAdvance(delta);
    }
    final t = queue[index];
    final path = t['path'] as String;
    final artKey = (t['artUrl'] as String?)?.isNotEmpty == true ? (t['artUrl'] as String) : path;
    final isOnline = path.startsWith('online://') ||
        path.startsWith('audius://') ||
        path.startsWith('saavn://') ||
        path.startsWith('hifi://');
    if (autoPlay) _channel.invokeMethod('requestAudioFocus');
    if (!isOnline) {
      _onlineLoading = false;
      _resolvedOnlineUrl = null;
      _engine.playFile(path);
      if (seekMs > 0) _engine.seekMs(seekMs);
      if (!autoPlay) _engine.pause();
      final nextIdx = (index + 1 < queue.length) ? index + 1 : (_repeatMode == 1 ? 0 : -1);
      final nextPath = nextIdx >= 0 ? queue[nextIdx]['path'] as String : null;
      final nextOnline = nextPath != null &&
          (nextPath.startsWith('online://') ||
              nextPath.startsWith('audius://') ||
              nextPath.startsWith('saavn://') ||
              nextPath.startsWith('hifi://'));
      _engine.setNextFile((_gaplessPlayback && nextPath != null && !nextOnline) ? nextPath : null);
    } else {
      // Stop previous track immediately so it never keeps playing or showing stale seekbar if stream fails
      _onlineLoading = true;
      _resolvedOnlineUrl = null;
      _engine.pause();
      _engine.setNextFile(null);
      _telemetry.resetTrack(durationMs: (t['durationMs'] as num?)?.toInt() ?? 0);
      _waveformBars = const [];
    }
    _scheduleSaveState();
    _autoFetchLyrics(t);

    final cachedArt = AlbumArtCache.instance.getCached(artKey);
    _updateCachedBlurBg(cachedArt);
    setState(() {
      _queue = queue;
      _queueIndex = index;
      _albumArt = cachedArt;
    });
    if (_openPlayerOnTap || expandPlayer) {
      _animateSheet(1.0);
    }
    widget.onArtChanged(cachedArt, _dynamicColors);
    _updateNotification(t, !isOnline && autoPlay);

    if (isOnline) {
      final fbQuery = '${t['title'] ?? ''} ${t['artist'] ?? ''}'.trim();
      _channel.invokeMethod<String>('resolveOnlineAudio', {'videoId': path, 'fallbackQuery': fbQuery}).then((resolved) {
        if (!mounted || _queueIndex != index || (_queue.isEmpty || _queue[index]['path'] != path)) return;
        if (resolved != null && resolved.isNotEmpty) {
          setState(() {
            _onlineLoading = false;
            _resolvedOnlineUrl = resolved;
          });
          _engine.playFile(resolved);
          if (seekMs > 0) _engine.seekMs(seekMs);
          if (!autoPlay) _engine.pause();
          _updateNotification(t, autoPlay);
          compute(_computeWaveInIsolate, resolved).then((bars) {
            if (mounted && _queueIndex == index) {
              setState(() => _waveformBars = bars);
            }
          });
          // Pre-buffer next online track for seamless transitions
          final nextIdx = (index + 1 < queue.length) ? index + 1 : (_repeatMode == 1 ? 0 : -1);
          if (nextIdx >= 0) {
            final nextTrack = queue[nextIdx];
            final nextPath = nextTrack['path'] as String?;
            if (nextPath != null &&
                (nextPath.startsWith('online://') ||
                    nextPath.startsWith('audius://') ||
                    nextPath.startsWith('saavn://') ||
                    nextPath.startsWith('hifi://'))) {
              final nextFb = '${nextTrack['title'] ?? ''} ${nextTrack['artist'] ?? ''}'.trim();
              _channel.invokeMethod('resolveOnlineAudio', {'videoId': nextPath, 'fallbackQuery': nextFb});
            }
          }
        } else {
          setState(() {
            _onlineLoading = false;
            _resolvedOnlineUrl = null;
          });
          _engine.pause();
          _telemetry.resetTrack();
          _updateNotification(t, false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not resolve stream for ${t['title'] ?? 'track'}')),
          );
        }
      });
    } else {
      compute(_computeWaveInIsolate, path).then((bars) {
        if (mounted && _queueIndex == index) {
          setState(() => _waveformBars = bars);
        }
      });
    }

    if (cachedArt == null) {
      AlbumArtCache.instance.load(artKey).then((art) {
        if (mounted && _queueIndex == index) {
          _updateCachedBlurBg(art);
          setState(() => _albumArt = art);
          widget.onArtChanged(art, _dynamicColors);
        }
      });
    }
  }

  Future<void> _updateNotification(Map<String, dynamic> t, bool playing) async {
    try {
      await _channel.invokeMethod('startMediaService', {
        'title': t['title'] ?? 'Melopii',
        'artist': t['artist'] ?? 'Nholm Audio Engine',
        'playing': playing,
        'path': t['path'],
        'artUrl': t['artUrl'],
        'notificationsEnabled': _notificationsEnabled,
        'durationMs': (t['durationMs'] as num?)?.toInt() ?? _telemetry.durationMs,
        'posMs': _telemetry.positionMs,
      });
    } catch (_) {}
  }

  Future<void> _triggerPickNotification() async {
    if (!_picksNotificationsEnabled) return;
    final liked = _visibleLibrary.where((t) => (_ratings[t['path']] ?? 0) >= 4).toList();
    String title = 'Melopii Daily Mix ♪';
    String body = 'Fresh tracks ready to spin in your library, nya-pii!';
    String query = '';
    if (liked.isNotEmpty) {
      liked.shuffle();
      final pick = liked.first;
      title = 'Because you liked "${pick['title']}" ♪';
      body = 'Tap to jump back into ${pick['artist'] ?? 'your favorites'} & similar vibes~';
      query = '${pick['title']} ${pick['artist'] ?? ''}'.trim();
    } else if (_playlists.isNotEmpty) {
      final pl = _playlists.first;
      title = 'Playlist Spotlight: ${pl['name']} ✧';
      body = 'Ready to play ${(pl['paths'] as List?)?.length ?? 0} curated tracks in Melopii!';
    }
    try {
      await _channel.invokeMethod('sendRecommendationNotification', {
        'title': title,
        'body': body,
        'query': query,
      });
    } catch (_) {}
  }

  void _togglePlayPause() {
    if (_queueIndex < 0 && _queue.isNotEmpty) {
      _playQueueIndex(_queue, 0);
      return;
    }
    if (_onlineLoading) return;
    if (_queueIndex >= 0 && _queueIndex < _queue.length) {
      final curPath = _queue[_queueIndex]['path'] as String? ?? '';
      final isCurOnline = curPath.startsWith('online://') ||
          curPath.startsWith('audius://') ||
          curPath.startsWith('saavn://') ||
          curPath.startsWith('hifi://');
      if (isCurOnline && _resolvedOnlineUrl == null) {
        _playQueueIndex(_queue, _queueIndex, autoPlay: true);
        return;
      }
    }
    final nextPlaying = !_telemetry.isPlaying;
    if (_telemetry.isPlaying) {
      _engine.pause();
    } else {
      _channel.invokeMethod('requestAudioFocus');
      _engine.resume();
    }
    if (_queueIndex >= 0 && _queueIndex < _queue.length) {
      _updateNotification(_queue[_queueIndex], nextPlaying);
    }
  }

  void _playNext() {
    if (_queue.isEmpty) return;
    if (_repeatMode == 3 && _queueIndex >= 0) {
      _playQueueIndex(_queue, _queueIndex);
      return;
    }
    int next = _shuffle ? math.Random().nextInt(_queue.length) : _queueIndex + 1;
    if (next >= _queue.length) {
      if (_repeatMode == 1 || _repeatMode == 2) {
        next = 0;
      } else {
        final curPath = (_queueIndex >= 0 && _queueIndex < _queue.length) ? (_queue[_queueIndex]['path'] as String? ?? '') : '';
        if (curPath.startsWith('online://')) {
          final vid = curPath.substring('online://'.length);
          _channel.invokeMethod<List<dynamic>>('getRelatedOnlineTracks', {'videoId': vid, 'limit': 10}).then((raw) {
            if (!mounted || raw == null || raw.isEmpty) {
              _engine.stop();
              return;
            }
            final related = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            final newIdx = _queue.length;
            final updated = [..._queue, ...related];
            _playQueueIndex(updated, newIdx);
          });
          return;
        }
        _engine.stop();
        return;
      }
    }
    _playQueueIndex(_queue, next);
  }

  void _playPrev() {
    if (_queue.isEmpty) return;
    if (_telemetry.positionMs > 3000) {
      _engine.seekMs(0);
      return;
    }
    final prev = (_queueIndex - 1) < 0 ? _queue.length - 1 : _queueIndex - 1;
    _playQueueIndex(_queue, prev);
  }

  Widget _fadeTabPage(int index, Widget child) {
    final bool isCurrent = index == _tab;
    final int? dragNeighbor = _isDraggingTabs
        ? (_dragProgress > 0 ? (_tab > 0 ? _tab - 1 : null) : (_tab < 4 ? _tab + 1 : null))
        : null;
    final bool isSecondary = _isDraggingTabs ? (index == dragNeighbor) : (index == _prevTab);
    final bool visible = isCurrent || isSecondary;

    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: visible,
        child: IgnorePointer(
          ignoring: !isCurrent,
          child: AnimatedBuilder(
            animation: _tabSlideCtrl,
            builder: (ctx, c) {
              final w = MediaQuery.sizeOf(ctx).width;
              double dx = 0.0;
              double opacity = 1.0;

              if (_isDraggingTabs) {
                if (isCurrent) {
                  dx = _dragProgress * w;
                  opacity = (1.0 - _dragProgress.abs() * 0.45).clamp(0.0, 1.0);
                } else if (isSecondary) {
                  final dir = _dragProgress > 0 ? -1.0 : 1.0;
                  dx = (dir + _dragProgress) * w;
                  opacity = (0.55 + _dragProgress.abs() * 0.45).clamp(0.0, 1.0);
                }
              } else if (_prevTab != null && _tabSlideCtrl.isAnimating) {
                final t = Curves.easeOutCubic.transform(_tabSlideCtrl.value);
                if (isCurrent) {
                  dx = _slideDir * w * (1.0 - t);
                  opacity = (0.35 + 0.65 * t).clamp(0.0, 1.0);
                } else if (isSecondary) {
                  dx = -_slideDir * w * t;
                  opacity = (1.0 - t).clamp(0.0, 1.0);
                }
              }

              return Transform.translate(
                offset: Offset(dx, 0),
                child: Opacity(opacity: opacity, child: c),
              );
            },
            child: RepaintBoundary(child: child),
          ),
        ),
      ),
    );
  }

  void _triggerGuideFor(String key) {
    if (_showIntro || _seenGuides.contains(key) || _activeGuideKey == key) return;
    setState(() {
      _activeGuideKey = key;
      _showFirstGuide = true;
    });
  }

  void _switchTab(int idx, {double startProgress = 0.0}) {
    if (idx == _tab) {
      if (idx == 0) _libraryKey.currentState?.resetToRoot();
      return;
    }
    setState(() {
      _prevTab = _tab;
      _slideDir = idx > _tab ? 1 : -1;
      _tab = idx;
      _isDraggingTabs = false;
      _dragProgress = 0.0;
    });
    _tabSlideCtrl.forward(from: startProgress.clamp(0.0, 0.95));
    _triggerGuideFor(switch (idx) { 1 => 'eq', 2 => 'library', 3 => 'ai', 4 => 'settings', _ => 'library' });
  }

  void _openMelopiiAi() {
    if (_sheetCtrl.value > 0.1) _animateSheet(0.0);
    _switchTab(3);
  }

  Future<List<Map<String, dynamic>>> _executeAiAction(AiAgentResult res) async {
    switch (res.action) {
      case 'playback':
        final cmd = res.params['cmd'] as String? ?? '';
        if (cmd == 'pause') _engine.pause();
        if (cmd == 'resume') _engine.resume();
        if (cmd == 'next') _playNext();
        if (cmd == 'prev') _playPrev();
      case 'sleep_timer':
        final mins = (res.params['minutes'] as num?)?.toInt() ?? 30;
        setState(() => _sleepMinutesRemaining = mins);
      case 'set_eq':
        final pName = res.params['preset'] as String?;
        if (pName != null) {
          final match = kSoundWebsPresets.where((p) => p.name.toLowerCase() == pName.toLowerCase());
          if (match.isNotEmpty) {
            setState(() {
              _presetName = match.first.name;
              for (int i = 0; i < 10; i++) _bands[i] = match.first.gains[i];
            });
          }
        }
        setState(() {
          if (res.params['bass'] is num) _bass = (res.params['bass'] as num).toDouble().clamp(0, 100);
          if (res.params['treble'] is num) _treble = (res.params['treble'] as num).toDouble().clamp(0, 100);
          if (res.params['virtualization'] is num) _virtualization = (res.params['virtualization'] as num).toDouble().clamp(0, 100);
          if (res.params['rotation3d'] is num) _rotation3d = (res.params['rotation3d'] as num).toDouble().clamp(0, 100);
          if (res.params['reverbMix'] is num) {
            _reverbMix = (res.params['reverbMix'] as num).toDouble().clamp(0, 100);
            _reverbEnabled = _reverbMix > 0;
          }
          if (res.params['soundBoost'] is bool) _soundBoost = res.params['soundBoost'] as bool;
          if (res.params['soundOptimize'] is bool) _soundOptimize = res.params['soundOptimize'] as bool;
        });
        _applyAllDsp();
        _scheduleSaveState();
      case 'play_query':
      case 'mood_mix':
        final paths = (res.params['paths'] as List<dynamic>?)?.map((e) => e.toString()).toSet() ?? {};
        final hits = paths.isNotEmpty
            ? _visibleLibrary.where((t) => paths.contains(t['path'])).toList()
            : _visibleLibrary.where((t) => (t['title'] as String? ?? '').toLowerCase().contains((res.params['query'] as String? ?? '').toLowerCase())).toList();
        if (hits.isNotEmpty) {
          _playQueueIndex(hits, 0, expandPlayer: true);
        }
        return hits;
      case 'find_hybrid':
        final paths = (res.params['paths'] as List<dynamic>?)?.map((e) => e.toString()).toSet() ?? {};
        final q = res.params['query'] as String? ?? '';
        final localHits = paths.isNotEmpty
            ? _visibleLibrary.where((t) => paths.contains(t['path'])).toList()
            : <Map<String, dynamic>>[];
        final onlineHits = q.isNotEmpty ? await _searchOnlineForAi(q) : <Map<String, dynamic>>[];
        return [...localHits, ...onlineHits];
      case 'stream_query':
        final q = res.params['query'] as String? ?? '';
        if (q.isNotEmpty) {
          return await _playOnlineFromAiQuery(q);
        }
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> _searchOnlineForAi(String q) async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('searchOnlineMusic', {
        'query': q,
        'limit': 12,
        'hl': _languageCode,
        'region': _regionCode,
      });
      final items = (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final ql = q.toLowerCase().trim();
      final tokens = ql.split(RegExp(r'\s+')).where((t) => t.length >= 2).toList();
      final wantsVariant = RegExp(r'\b(remix|cover|sped up|slowed|reverb|8d|nightcore|karaoke|instrumental|live)\b', caseSensitive: false).hasMatch(ql);
      final variantRe = RegExp(r'\b(remix|cover|sped up|slowed|reverb|8d|nightcore|karaoke|instrumental|live|tribute)\b', caseSensitive: false);

      int score(Map<String, dynamic> t) {
        final title = (t['title'] as String? ?? '').toLowerCase();
        final artist = (t['artist'] as String? ?? '').toLowerCase();
        int s = 0;
        if (title == ql) s += 50;
        if (title.startsWith(ql)) s += 25;
        if (title.contains(ql)) s += 16;
        if (artist.contains(ql)) s += 12;
        int matched = 0;
        for (final tok in tokens) {
          if (title.contains(tok) || artist.contains(tok)) matched++;
        }
        if (tokens.isNotEmpty && matched == tokens.length) s += 22;
        if (!wantsVariant && (variantRe.hasMatch(title) || variantRe.hasMatch(artist))) {
          s -= 45;
        }
        return s;
      }

      items.sort((a, b) => score(b).compareTo(score(a)));
      final seen = <String>{};
      final deduped = <Map<String, dynamic>>[];
      for (final t in items) {
        final key = '${(t['title'] as String? ?? '').toLowerCase().trim()}::${(t['artist'] as String? ?? '').toLowerCase().trim()}';
        if (seen.add(key)) deduped.add(t);
      }
      return deduped.take(8).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _playOnlineFromAiQuery(String q) async {
    final list = await _searchOnlineForAi(q);
    if (list.isNotEmpty) {
      _playQueueIndex(list, 0, expandPlayer: true);
    }
    return list;
  }

  void _openAudioInfoSheet() {
    final cur = (_queueIndex >= 0 && _queueIndex < _queue.length) ? _queue[_queueIndex] : null;
    if (cur != null) {
      _openTrackInfoPopup(cur);
      return;
    }
  }

  void _openTrackInfoPopup(Map<String, dynamic> track) {
    final path = track['path'] as String? ?? '';
    final isOnline = path.startsWith('online://') ||
        path.startsWith('audius://') ||
        path.startsWith('saavn://') ||
        path.startsWith('hifi://');
    final ext = isOnline
        ? (path.startsWith('saavn://') ? 'AAC 320k' : (path.startsWith('audius://') ? 'MP3 Stream' : 'Hi-Fi Stream'))
        : (path.contains('.') ? path.split('.').last.toUpperCase() : 'AUDIO');
    final durMs = (track['durationMs'] as num?)?.toInt() ?? 0;
    final durSec = (durMs ~/ 1000).clamp(0, 999999);
    final durStr = '${durSec ~/ 60}:${(durSec % 60).toString().padLeft(2, '0')}';
    final title = track['title'] as String? ?? 'Unknown Track';
    final artist = track['artist'] as String? ?? 'Unknown Artist';
    final album = track['album'] as String? ?? 'Unknown Album';
    final genre = (track['genre'] as String?)?.isNotEmpty == true ? track['genre'] as String : 'Music';
    final cs = Theme.of(context).colorScheme;

    showIosSpringDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(34),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(34),
                gradient: RadialGradient(
                  center: const Alignment(-0.5, -0.7),
                  radius: 1.35,
                  colors: [
                    Color.alphaBlend(cs.primary.withValues(alpha: 0.24), const Color(0xDC14141D)),
                    const Color(0xE6101018),
                  ],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      TrackArtThumbnail(
                        path: (track['artUrl'] as String?)?.isNotEmpty == true ? track['artUrl'] as String : path,
                        size: 74,
                        radius: 20,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                            const SizedBox(height: 3),
                            Text(artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: cs.primary)),
                            Text(album, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: SwTheme.textSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _infoRow('Duration', durStr),
                  _infoRow('Audio Format', ext),
                  _infoRow('Genre', genre),
                  if (_telemetry.sampleRate > 0)
                    _infoRow('Sample Rate', '${(_telemetry.sampleRate / 1000).toStringAsFixed(1)} kHz'),
                  _infoRow('Source', isOnline ? 'Online Stream' : 'Music Library'),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: SubtleSpringTap(
                          onTap: () {
                            Navigator.pop(ctx);
                            _editTagsDialog(track);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.09),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            alignment: Alignment.center,
                            child: const Text('Edit Tags', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SubtleSpringTap(
                          onTap: () {
                            Navigator.pop(ctx);
                            _moveToTrash(track);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            alignment: Alignment.center,
                            child: const Text('Move to Trash', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.redAccent)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _moveToTrash(Map<String, dynamic> track) {
    final p = track['path'] as String?;
    if (p == null || p.isEmpty) return;
    if (_trash.any((e) => e['path'] == p)) return;
    final wasCurrent = (_queueIndex >= 0 && _queueIndex < _queue.length && _queue[_queueIndex]['path'] == p);
    setState(() {
      _trash.insert(0, {
        ...track,
        'deletedAt': DateTime.now().millisecondsSinceEpoch,
      });
      _queue.removeWhere((e) => e['path'] == p);
      if (wasCurrent) {
        _engine.pause();
        _telemetry.resetTrack();
        _queueIndex = _queue.isEmpty ? -1 : _queueIndex.clamp(0, _queue.length - 1);
      } else if (_queueIndex >= _queue.length) {
        _queueIndex = _queue.length - 1;
      }
    });
    _scheduleSaveState();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Moved "${track['title'] ?? 'Track'}" to Recently Deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => _restoreFromTrash(track),
        ),
      ),
    );
  }

  void _restoreFromTrash(Map<String, dynamic> track) {
    final p = track['path'] as String?;
    if (p == null) return;
    setState(() {
      _trash.removeWhere((e) => e['path'] == p);
    });
    _scheduleSaveState();
  }

  void _deleteForever(Map<String, dynamic> track) {
    final p = track['path'] as String?;
    if (p == null) return;
    setState(() {
      _trash.removeWhere((e) => e['path'] == p);
      _library.removeWhere((e) => e['path'] == p);
      _queue.removeWhere((e) => e['path'] == p);
    });
    _scheduleSaveState();
  }

  void _emptyTrash() {
    final paths = _trashPaths;
    setState(() {
      _library.removeWhere((e) => paths.contains(e['path']));
      _queue.removeWhere((e) => paths.contains(e['path']));
      _trash.clear();
    });
    _scheduleSaveState();
  }

  Widget _infoRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: const TextStyle(color: SwTheme.textSecondary, fontSize: 13)),
            Text(v, style: const TextStyle(color: SwTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
          ],
        ),
      );

  void _openSleepTimer() {
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Sleep Timer', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              children: [0, 15, 30, 45, 60].map((m) {
                return ActionChip(
                  label: Text(m == 0 ? 'Off' : '$m min'),
                  onPressed: () {
                    _sleepTimer?.cancel();
                    if (m == 0) {
                      setState(() => _sleepMinutesRemaining = null);
                    } else {
                      setState(() => _sleepMinutesRemaining = m);
                      _sleepTimer = Timer.periodic(const Duration(minutes: 1), (t) {
                        if (!mounted) {
                          t.cancel();
                          return;
                        }
                        final left = (_sleepMinutesRemaining ?? 1) - 1;
                        if (left <= 0) {
                          t.cancel();
                          setState(() => _sleepMinutesRemaining = null);
                          final origVol = _volumePercent;
                          int step = 0;
                          Timer.periodic(const Duration(milliseconds: 500), (fadeTimer) {
                            step++;
                            if (!mounted || step >= 15) {
                              fadeTimer.cancel();
                              _engine.pause();
                              _channel.invokeMethod('setMusicVolume', {'percent': origVol});
                              return;
                            }
                            final v = (origVol * (1.0 - step / 15.0)).clamp(0.0, 100.0);
                            _channel.invokeMethod('setMusicVolume', {'percent': v});
                          });
                        } else {
                          setState(() => _sleepMinutesRemaining = left);
                        }
                      });
                    }
                    Navigator.pop(ctx);
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAutoEqSheet() async {
    List<Map<String, dynamic>> results = [];
    try {
      final res = await _channel.invokeMethod<List<dynamic>>('searchAutoEq', {'query': ''});
      if (res != null) results = res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {}

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: SwTheme.canvas,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.72,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                const Text('AutoEQ Headphone Profiles', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                GlassSurface(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  radius: 16,
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search headphones (Sony, AirPods, Moondrop...)',
                      border: InputBorder.none,
                      icon: Icon(Icons.search_rounded, size: 18),
                    ),
                    onChanged: (q) async {
                      final res = await _channel.invokeMethod<List<dynamic>>('searchAutoEq', {'query': q});
                      if (res != null) {
                        setSheetState(() {
                          results = res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.builder(
                    itemCount: results.length,
                    itemBuilder: (_, i) {
                      final r = results[i];
                      return ListTile(
                        title: Text(r['name'] as String? ?? ''),
                        subtitle: Text(r['meta'] as String? ?? '', style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                        onTap: () async {
                          final gains = await _channel.invokeMethod<List<dynamic>>('decodeAutoEq', {'id': r['id']});
                          if (gains != null && gains.length == 10 && mounted) {
                            setState(() {
                              _presetName = r['name'] as String? ?? 'AutoEQ';
                              for (int b = 0; b < 10; b++) {
                                _bands[b] = (gains[b] as num).toDouble();
                                _engine.setEqBand(b, _bands[b]);
                              }
                            });
                            _syncGlobalDsp();
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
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

  Future<void> _loadUserPresets() async {
    try {
      final list = await _channel.invokeMethod<List<dynamic>>('loadUserPresets');
      if (list != null && mounted) {
        setState(() {
          _userPresets = list.map<EqPreset>((e) {
            final m = Map<String, dynamic>.from(e as Map);
            final bands = (m['bands'] as List<dynamic>).map((v) => (v as num).toDouble()).toList();
            return EqPreset(
              m['name'] as String? ?? 'Custom',
              bands,
            );
          }).toList();
        });
      }
    } catch (_) {}
  }

  void _openSavePresetDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A22),
        title: const Text('Save EQ Preset'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Preset name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isEmpty) return;
              await _channel.invokeMethod('saveUserPreset', {
                'name': name,
                'preamp': _preamp,
                'bands': List<double>.of(_bands),
              });
              setState(() => _presetName = name);
              await _loadUserPresets();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteUserPreset(String name) async {
    await _channel.invokeMethod('deleteUserPreset', {'name': name});
    await _loadUserPresets();
  }

  void _openTempoSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Playback Tempo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  Text('${_tempo.toStringAsFixed(2)}x', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary)),
                ],
              ),
              const SizedBox(height: 12),
              Slider(
                min: 0.5,
                max: 2.0,
                divisions: 30,
                value: _tempo,
                activeColor: Theme.of(context).colorScheme.primary,
                onChanged: (v) {
                  setSheet(() => _tempo = v);
                  setState(() => _tempo = v);
                  _engine.setTempo(v);
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [0.75, 1.0, 1.25, 1.5].map((r) {
                  return TextButton(
                    onPressed: () {
                      setSheet(() => _tempo = r);
                      setState(() => _tempo = r);
                      _engine.setTempo(r);
                    },
                    child: Text('${r}x'),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onGaplessTrackChanged(int index) async {
    if (index < 0 || index >= _queue.length) return;
    final t = _queue[index];
    final path = t['path'] as String;
    final nextIdx = (index + 1 < _queue.length) ? index + 1 : (_repeatMode == 1 ? 0 : -1);
    _engine.setNextFile((_gaplessPlayback && nextIdx >= 0) ? _queue[nextIdx]['path'] as String : null);
    setState(() {
      _queueIndex = index;
      _albumArt = AlbumArtCache.instance.getCached(path);
    });
    _updateNotification(t, true);
    _scheduleSaveState();
    try {
      final art = await AlbumArtCache.instance.load(path);
      final bars = await compute(_computeWaveInIsolate, path);
      if (mounted && _queueIndex == index) {
        setState(() {
          _albumArt = art;
          _waveformBars = bars;
        });
        widget.onArtChanged(art, _dynamicColors);
      }
    } catch (_) {}
  }

  Future<void> _openLyricsSheet([Map<String, dynamic>? target]) async {
    final track = target ?? ((_queueIndex >= 0 && _queueIndex < _queue.length) ? _queue[_queueIndex] : null);
    if (track == null || !mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      isScrollControlled: true,
      builder: (_) => LyricsSheet(
        track: track,
        telemetry: _telemetry,
        onSeek: (ms) => _engine.seekMs(ms),
      ),
    );
  }

  Future<void> _editTagsDialog(Map<String, dynamic> track) async {
    final path = track['path'] as String? ?? '';
    if (path.isEmpty) return;
    final titleCtrl = TextEditingController(text: track['title'] as String? ?? '');
    final artistCtrl = TextEditingController(text: track['artist'] as String? ?? '');
    final albumCtrl = TextEditingController(text: track['album'] as String? ?? '');
    final genreCtrl = TextEditingController(text: track['genre'] as String? ?? '');
    Uint8List? pickedCover;

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlg) => AlertDialog(
          backgroundColor: const Color(0xFF171722),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('Edit Tags & Cover', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    final bytes = await _channel.invokeMethod<Uint8List>('pickCoverImage', {'path': path});
                    if (bytes != null && bytes.isNotEmpty) {
                      setDlg(() => pickedCover = bytes);
                    }
                  },
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: pickedCover != null
                        ? Image.memory(pickedCover!, fit: BoxFit.cover)
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              TrackArtThumbnail(path: path, size: 96, radius: 20),
                              Container(
                                color: Colors.black.withValues(alpha: 0.35),
                                child: const Icon(Icons.add_photo_alternate_rounded, color: Colors.white, size: 28),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
                TextField(controller: artistCtrl, decoration: const InputDecoration(labelText: 'Artist')),
                TextField(controller: albumCtrl, decoration: const InputDecoration(labelText: 'Album')),
                TextField(controller: genreCtrl, decoration: const InputDecoration(labelText: 'Genre')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dlgCtx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final nt = titleCtrl.text.trim();
                final na = artistCtrl.text.trim();
                final nal = albumCtrl.text.trim();
                final ng = genreCtrl.text.trim();
                await _channel.invokeMethod('saveTrackMetadata', {
                  'path': path,
                  'title': nt,
                  'artist': na,
                  'album': nal,
                  'genre': ng,
                });
                AlbumArtCache.instance.clear();
                if (!mounted) return;
                setState(() {
                  for (final list in [_library, _queue]) {
                    for (final item in list) {
                      if (item['path'] == path) {
                        if (nt.isNotEmpty) item['title'] = nt;
                        if (na.isNotEmpty) item['artist'] = na;
                        if (nal.isNotEmpty) item['album'] = nal;
                        if (ng.isNotEmpty) item['genre'] = ng;
                      }
                    }
                  }
                  if (pickedCover != null &&
                      _queueIndex >= 0 &&
                      _queueIndex < _queue.length &&
                      _queue[_queueIndex]['path'] == path) {
                    _albumArt = pickedCover;
                    widget.onArtChanged(pickedCover, _dynamicColors, _customAccentArgb);
                  }
                });
                if (dlgCtx.mounted) Navigator.pop(dlgCtx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _handleTrackAction(Map<String, dynamic> track, String action) {
    switch (action) {
      case 'play_next':
        setState(() {
          if (_queue.isEmpty) {
            _queue = [track];
            _playQueueIndex(_queue, 0);
          } else {
            final insertAt = (_queueIndex + 1).clamp(0, _queue.length);
            _queue.insert(insertAt, track);
          }
        });
      case 'add_queue':
        setState(() {
          if (_queue.isEmpty) {
            _queue = [track];
            _playQueueIndex(_queue, 0);
          } else {
            _queue.add(track);
          }
        });
      case 'add_playlist':
        _addToPlaylistDialog(track);
      case 'lyrics':
        _openLyricsSheet(track);
      case 'toggle_rating':
        final rp = track['path'] as String?;
        if (rp != null) {
          setState(() => _ratings[rp] = (_ratings[rp] ?? 0) > 0 ? 0 : 1);
          _scheduleSaveState();
        }
      case 'info':
        _openTrackInfoPopup(track);
      case 'trash':
        _moveToTrash(track);
      case 'edit_tags':
        _editTagsDialog(track);
      case 'goto_album':
        final alb = track['album'] as String? ?? '';
        final albQueue = _library.where((e) => e['album'] == alb).toList();
        if (albQueue.isNotEmpty) {
          _animateSheet(0.0);
          _switchTab(0);
          _playQueueIndex(albQueue, 0);
        }
      case 'goto_artist':
        final art = track['artist'] as String? ?? '';
        final artQueue = _library.where((e) => e['artist'] == art).toList();
        if (artQueue.isNotEmpty) {
          _animateSheet(0.0);
          _switchTab(0);
          _playQueueIndex(artQueue, 0);
        }
      case 'goto_folder':
        final folder = track['folder'] as String?;
        if (folder != null && folder.isNotEmpty) {
          _animateSheet(0.0);
          _switchTab(0);
          _libraryKey.currentState?.openFolder(folder);
        }
      case 'reload_art':
        final p = track['path'] as String?;
        if (p != null) {
          AlbumArtCache.instance.load(p).then((art) {
            if (mounted && art != null) {
              setState(() => _albumArt = art);
              widget.onArtChanged(art, _dynamicColors);
            }
          });
        }
    }
  }

  Future<void> _autoFetchLyrics(Map<String, dynamic> track) async {
    final path = track['path'] as String?;
    if (path == null) return;
    try {
      final local = await _channel.invokeMethod<String>('getLyrics', {'path': path});
      if (local != null && local.trim().isNotEmpty) return;
      final online = await _channel.invokeMethod<String>('fetchOnlineLyrics', {
        'title': track['title'] ?? '',
        'artist': track['artist'] ?? '',
        'album': track['album'] ?? '',
        'durationSec': ((track['durationMs'] as num?)?.toInt() ?? 0) ~/ 1000,
      });
      if (online != null && online.trim().isNotEmpty) {
        await _channel.invokeMethod('saveLyricsLrc', {'path': path, 'lyrics': online});
      }
    } catch (_) {}
  }

  void _openVisPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: SwTheme.canvas,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.65,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Text('Visualizer Presets (${_visPresets.length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Expanded(
                child: _visPresets.isEmpty
                    ? const Center(child: Text('No external .milk preset packs detected.\nBuilt-in Obsidian Flow active.', textAlign: TextAlign.center, style: TextStyle(color: SwTheme.textSecondary)))
                    : ListView.builder(
                        itemCount: _visPresets.length,
                        itemBuilder: (_, i) {
                          final p = _visPresets[i];
                          return ListTile(
                            title: Text(p['name'] as String? ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(p['packName'] as String? ?? '', style: const TextStyle(fontSize: 12, color: SwTheme.textSecondary)),
                            trailing: i == _visIndex ? Icon(Icons.check_rounded, color: Theme.of(context).colorScheme.primary) : null,
                            onTap: () {
                              _selectVisPreset(i);
                              Navigator.pop(ctx);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _visibleLibrary {
    final trashed = _trashPaths;
    return _library.where((t) {
      if (trashed.contains(t['path'])) return false;
      if (_ignoreShortTracks && ((t['durationMs'] as num?)?.toInt() ?? 0) < 10000) return false;
      final folder = t['folder'] as String? ?? '';
      if (_excludedFolders.contains(folder)) return false;
      return true;
    }).toList();
  }

  List<String> get _allFolders {
    final s = <String>{};
    for (final t in _library) {
      final f = t['folder'] as String? ?? '';
      if (f.isNotEmpty) s.add(f);
    }
    return s.toList()..sort();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currentTrack = (_queueIndex >= 0 && _queueIndex < _queue.length) ? _queue[_queueIndex] : null;
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final dockBottom = (bottomPad - 6.0).clamp(2.0, 28.0);
    final miniBottom = dockBottom + 72.0;

    return Directionality(
      textDirection: MelopiiL10n.isRtl(_languageCode) ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_sheetCtrl.value >= 0.1) {
          _libraryKey.currentState?.restorePlaybackSource();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final r = _libraryKey.currentState?.rectForTrack(currentTrack?['path'] as String?);
            if (r != null) setState(() => _playerMorphOrigin = r);
          });
          _animateSheet(0.0);
          return;
        }
        if (_tab != 2) {
          _switchTab(2);
          return;
        }
        if (_tab == 0 && _libraryKey.currentState?.handleBack() == true) {
          return;
        }
        SystemNavigator.pop();
      },
      child: Scaffold(
        extendBody: true,
        body: Stack(
          children: [
            // 1. Dynamic Album-Art Material Frost Background + 3-Page Smooth View
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 560),
                switchInCurve: Curves.easeInOutCubic,
                switchOutCurve: Curves.easeInOutCubic,
                child: _cachedBlurBg != null
                    ? Stack(
                        key: ValueKey(_cachedBlurKey),
                        fit: StackFit.expand,
                        children: [
                          RawImage(image: _cachedBlurBg, fit: BoxFit.cover),
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color.alphaBlend(cs.primary.withValues(alpha: 0.10), const Color(0xBD0D0D14)),
                                  Color.alphaBlend(cs.secondary.withValues(alpha: 0.08), const Color(0xD80A0A11)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : Container(
                        key: const ValueKey('fallback_bg'),
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0, -0.4),
                            radius: 1.15,
                            colors: [
                              Color.alphaBlend(cs.primary.withValues(alpha: 0.16), SwTheme.canvas),
                              SwTheme.canvas,
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (_) {
                if (_tabSlideCtrl.isAnimating) return;
                setState(() {
                  _isDraggingTabs = true;
                  _dragProgress = 0.0;
                });
              },
              onHorizontalDragUpdate: (d) {
                if (!_isDraggingTabs) return;
                final w = MediaQuery.sizeOf(context).width;
                if (w <= 0) return;
                final minP = _tab == 4 ? 0.0 : -1.0;
                final maxP = _tab == 0 ? 0.0 : 1.0;
                setState(() {
                  _dragProgress = (_dragProgress + (d.primaryDelta ?? 0.0) / w).clamp(minP, maxP);
                });
              },
              onHorizontalDragEnd: (d) {
                if (!_isDraggingTabs) return;
                final vx = d.primaryVelocity ?? 0.0;
                int target = _tab;
                if ((_dragProgress > 0.22 || vx > 320) && _tab > 0) {
                  target = _tab - 1;
                } else if ((_dragProgress < -0.22 || vx < -320) && _tab < 4) {
                  target = _tab + 1;
                }
                if (target != _tab) {
                  _switchTab(target, startProgress: _dragProgress.abs());
                } else {
                  setState(() {
                    _isDraggingTabs = false;
                    _dragProgress = 0.0;
                  });
                }
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                _fadeTabPage(0, LibraryTab(
                    key: _libraryKey,
                    onOpenAi: _openMelopiiAi,
                    onExecuteAiAction: _executeAiAction,
                    tracks: _visibleLibrary,
                    trashTracks: _trash,
                    onRestoreTrash: _restoreFromTrash,
                    onDeleteForever: _deleteForever,
                    onEmptyTrash: _emptyTrash,
                    queue: _queue,
                    playlists: _playlists,
                    ratings: _ratings,
                    currentPath: currentTrack?['path'] as String?,
                    telemetry: _telemetry,
                    discMode: (_visEnabled && _visMode == VisMode.withAlbumArt) || _albumArtStyle == AlbumArtStyle.vinyl,
                    viewStyle: _libraryViewStyle,
                    regionCode: _regionCode,
                    languageCode: _languageCode,
                    onRescan: _scanLibrary,
                    onViewStyleChanged: (s) {
                      setState(() => _libraryViewStyle = s);
                      _scheduleSaveState();
                    },
                    onPlayQueue: (q, idx) => _playQueueIndex(q, idx, expandPlayer: true),
                    onMorphOriginRect: (r) => _playerMorphOrigin = r,
                    onTrackAction: _handleTrackAction,
                    onCreatePlaylist: () => _createPlaylistDialog(),
                    onImportOnlinePlaylist: (name, onlineTracks) {
                      setState(() {
                        _playlists.removeWhere((p) => p['name'] == name);
                        _playlists.insert(0, {
                          'name': name,
                          'paths': onlineTracks.map((e) => e['path'] as String).toList(),
                          'items': onlineTracks,
                        });
                      });
                      _savePlaylists();
                    },
                    onReorderQueue: (oldIdx, newIdx) {
                      setState(() {
                        if (newIdx > oldIdx) newIdx--;
                        final item = _queue.removeAt(oldIdx);
                        _queue.insert(newIdx, item);
                        if (_queueIndex == oldIdx) {
                          _queueIndex = newIdx;
                        } else if (oldIdx < _queueIndex && newIdx >= _queueIndex) {
                          _queueIndex--;
                        } else if (oldIdx > _queueIndex && newIdx <= _queueIndex) {
                          _queueIndex++;
                        }
                      });
                    },
                    onRemoveFromQueue: (idx) {
                      setState(() {
                        if (idx < 0 || idx >= _queue.length) return;
                        _queue.removeAt(idx);
                        if (idx < _queueIndex) {
                          _queueIndex--;
                        } else if (idx == _queueIndex && _queue.isNotEmpty) {
                          _queueIndex = _queueIndex.clamp(0, _queue.length - 1);
                        }
                      });
                    },
                    onSaveQueueAsPlaylist: () {
                      if (_queue.isEmpty) return;
                      final name = 'Queue ${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}';
                      setState(() {
                        _playlists.insert(0, {
                          'name': name,
                          'paths': _queue.map((e) => e['path'] as String).toList(),
                          'items': List<Map<String, dynamic>>.from(_queue),
                        });
                      });
                      _savePlaylists();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Saved queue as "$name"')),
                      );
                    },
                    onDeletePlaylist: (name) {
                      setState(() => _playlists.removeWhere((p) => p['name'] == name));
                      _savePlaylists();
                    },
                  )),
                  _fadeTabPage(1, EqTab(
                    languageCode: _languageCode,
                    telemetry: _telemetry,
                    masterEnabled: _master,
                    presetName: _presetName,
                    preamp: _preamp,
                    bands: _bands,
                    toneEnabled: _toneEnabled,
                    bass: _bass,
                    treble: _treble,
                    balance: _balance,
                    soundstageEnabled: _soundstageEnabled,
                    stereoWidth: _stereoWidth,
                    virtualization: _virtualization,
                    limiterEnabled: _limiterEnabled,
                    limiterThreshold: _limiterThreshold,
                    reverbEnabled: _reverbEnabled,
                    reverbRoom: _reverbRoom,
                    reverbDamping: _reverbDamping,
                    reverbPreDelay: _reverbPreDelay,
                    reverbWidth: _reverbWidth,
                    reverbEchoDecay: _reverbEchoDecay,
                    reverbMix: _reverbMix,
                    rotation3d: _rotation3d,
                    distance3d: _distance3d,
                    pitchSemitones: _pitchSemitones,
                    loudness: _loudness,
                    soundBoost: _soundBoost,
                    soundOptimize: _soundOptimize,
                    volumePercent: _volumePercent,
                    tempo: _tempo,
                    monoEnabled: _monoEnabled,
                    globalDsp: _globalDsp,
                    userPresets: _userPresets,
                    colorfulKnobs: _colorfulKnobs,
                    onTempoChanged: (v) {
                      setState(() => _tempo = v);
                      _engine.setTempo(v);
                      _scheduleSaveState();
                    },
                    onMonoChanged: (v) {
                      setState(() => _monoEnabled = v);
                      _engine.setMono(v);
                      _scheduleSaveState();
                    },
                    onGlobalDspChanged: (v) {
                      setState(() => _globalDsp = v);
                      _syncGlobalDsp();
                    },
                    onMasterChanged: (v) {
                      setState(() => _master = v);
                      _engine.setMasterEnabled(v);
                      _syncGlobalDsp();
                    },
                    onSavePreset: _openSavePresetDialog,
                    onDeleteUserPreset: _deleteUserPreset,
                    onPresetSelected: (p) {
                      setState(() {
                        _presetName = p.name;
                        for (int i = 0; i < 10; i++) {
                          _bands[i] = p.gains[i];
                          _engine.setEqBand(i, p.gains[i]);
                        }
                      });
                      _syncGlobalDsp();
                    },
                    onPreampChanged: (v) {
                      setState(() => _preamp = v);
                      _engine.setPreamp(v);
                      _syncGlobalDsp();
                    },
                    onBandChanged: (i, v) {
                      setState(() {
                        _presetName = 'Custom';
                        _bands[i] = v;
                      });
                      _engine.setEqBand(i, v);
                      _syncGlobalDsp();
                    },
                    onToneEnabledChanged: (v) {
                      setState(() => _toneEnabled = v);
                      _engine.setTone(_bass, _treble, _balance, v);
                    },
                    onBassChanged: (v) {
                      setState(() => _bass = v);
                      _engine.setTone(v, _treble, _balance, _toneEnabled);
                      _syncGlobalDsp();
                    },
                    onTrebleChanged: (v) {
                      setState(() => _treble = v);
                      _engine.setTone(_bass, v, _balance, _toneEnabled);
                    },
                    onBalanceChanged: (v) {
                      setState(() => _balance = v);
                      _engine.setTone(_bass, _treble, v, _toneEnabled);
                    },
                    onSoundstageEnabledChanged: (v) {
                      setState(() => _soundstageEnabled = v);
                      _engine.setSoundstage(_stereoWidth, v);
                      _syncGlobalDsp();
                    },
                    onStereoWidthChanged: (v) {
                      setState(() => _stereoWidth = v);
                      _engine.setSoundstage(v, _soundstageEnabled);
                      _syncGlobalDsp();
                    },
                    onVirtualizationChanged: (v) {
                      setState(() => _virtualization = v);
                      _engine.setVirtualization(v);
                      _scheduleSaveState();
                    },
                    onLimiterEnabledChanged: (v) {
                      setState(() => _limiterEnabled = v);
                      _engine.setLimiter(_limiterThreshold, _limiterRatio, v);
                    },
                    onLimiterThresholdChanged: (v) {
                      setState(() => _limiterThreshold = v);
                      _engine.setLimiter(v, _limiterRatio, _limiterEnabled);
                    },
                    onReverbEnabledChanged: (v) {
                      setState(() => _reverbEnabled = v);
                      _engine.setReverbFull(
                        roomSize: _reverbRoom,
                        damping: _reverbDamping,
                        preDelay: _reverbPreDelay,
                        width: _reverbWidth,
                        echoDecay: _reverbEchoDecay,
                        mix: _reverbMix,
                        enabled: v,
                      );
                      _scheduleSaveState();
                    },
                    onReverbRoomChanged: (v) {
                      setState(() => _reverbRoom = v);
                      _engine.setReverbFull(
                        roomSize: v,
                        damping: _reverbDamping,
                        preDelay: _reverbPreDelay,
                        width: _reverbWidth,
                        echoDecay: _reverbEchoDecay,
                        mix: _reverbMix,
                        enabled: _reverbEnabled,
                      );
                      _scheduleSaveState();
                    },
                    onReverbDampingChanged: (v) {
                      setState(() => _reverbDamping = v);
                      _engine.setReverbFull(
                        roomSize: _reverbRoom,
                        damping: v,
                        preDelay: _reverbPreDelay,
                        width: _reverbWidth,
                        echoDecay: _reverbEchoDecay,
                        mix: _reverbMix,
                        enabled: _reverbEnabled,
                      );
                      _scheduleSaveState();
                    },
                    onReverbPreDelayChanged: (v) {
                      setState(() => _reverbPreDelay = v);
                      _engine.setReverbFull(
                        roomSize: _reverbRoom,
                        damping: _reverbDamping,
                        preDelay: v,
                        width: _reverbWidth,
                        echoDecay: _reverbEchoDecay,
                        mix: _reverbMix,
                        enabled: _reverbEnabled,
                      );
                      _scheduleSaveState();
                    },
                    onReverbWidthChanged: (v) {
                      setState(() => _reverbWidth = v);
                      _engine.setReverbFull(
                        roomSize: _reverbRoom,
                        damping: _reverbDamping,
                        preDelay: _reverbPreDelay,
                        width: v,
                        echoDecay: _reverbEchoDecay,
                        mix: _reverbMix,
                        enabled: _reverbEnabled,
                      );
                      _scheduleSaveState();
                    },
                    onReverbEchoDecayChanged: (v) {
                      setState(() => _reverbEchoDecay = v);
                      _engine.setReverbFull(
                        roomSize: _reverbRoom,
                        damping: _reverbDamping,
                        preDelay: _reverbPreDelay,
                        width: _reverbWidth,
                        echoDecay: v,
                        mix: _reverbMix,
                        enabled: _reverbEnabled,
                      );
                      _scheduleSaveState();
                    },
                    onReverbMixChanged: (v) {
                      setState(() => _reverbMix = v);
                      _engine.setReverbFull(
                        roomSize: _reverbRoom,
                        damping: _reverbDamping,
                        preDelay: _reverbPreDelay,
                        width: _reverbWidth,
                        echoDecay: _reverbEchoDecay,
                        mix: v,
                        enabled: _reverbEnabled,
                      );
                      _scheduleSaveState();
                    },
                    onRotation3dChanged: (v) {
                      setState(() => _rotation3d = v);
                      _engine.set3dAudio(speed: v, distance: _distance3d);
                      _scheduleSaveState();
                    },
                    onDistance3dChanged: (v) {
                      setState(() => _distance3d = v);
                      _engine.set3dAudio(speed: _rotation3d, distance: v);
                      _scheduleSaveState();
                    },
                    onPitchChanged: (v) {
                      setState(() => _pitchSemitones = v);
                      _engine.setAdvancedFx(rotation3d: _rotation3d, pitchSemitones: v, loudness: _loudness);
                      _scheduleSaveState();
                    },
                    onLoudnessChanged: (v) {
                      setState(() => _loudness = v);
                      _engine.setAdvancedFx(rotation3d: _rotation3d, pitchSemitones: _pitchSemitones, loudness: v);
                      _scheduleSaveState();
                    },
                    onSoundBoostChanged: (v) {
                      setState(() => _soundBoost = v);
                      _engine.setSoundModes(soundBoost: v, soundOptimize: _soundOptimize);
                      _scheduleSaveState();
                    },
                    onSoundOptimizeChanged: (v) {
                      setState(() => _soundOptimize = v);
                      _engine.setSoundModes(soundBoost: _soundBoost, soundOptimize: v);
                      _scheduleSaveState();
                    },
                    onResetToneAndVolume: () {
                      setState(() {
                        _bass = 50.0;
                        _treble = 50.0;
                        _volumePercent = 75.0;
                      });
                      _engine.setTone(50.0, 50.0, _balance, _toneEnabled);
                      _channel.invokeMethod('setMusicVolume', {'percent': 75.0});
                      _scheduleSaveState();
                    },
                    onVolumeChanged: (v) {
                      setState(() => _volumePercent = v);
                      _channel.invokeMethod('setMusicVolume', {'percent': v});
                    },
                    onOpenAutoEq: _openAutoEqSheet,
                    onSwipePrevTab: () => _switchTab(0),
                    onSwipeNextTab: () => _switchTab(2),
                  )),
                  _fadeTabPage(2, HomeTab(
                    key: _homeKey,
                    localTracks: _visibleLibrary,
                    playlists: _playlists,
                    ratings: _ratings,
                    currentPath: currentTrack?['path'] as String?,
                    regionCode: _regionCode,
                    languageCode: _languageCode,
                    onOpenAi: _openMelopiiAi,
                    onExecuteAiAction: _executeAiAction,
                    onPlayQueue: (q, idx) => _playQueueIndex(q, idx, expandPlayer: true),
                    onMorphOriginRect: (r) => _playerMorphOrigin = r,
                    onSavePlaylist: (name, onlineTracks) {
                      setState(() {
                        _playlists.removeWhere((p) => p['name'] == name);
                        _playlists.insert(0, {
                          'name': name,
                          'paths': onlineTracks.map((e) => e['path'] as String).toList(),
                          'items': onlineTracks,
                        });
                      });
                      _savePlaylists();
                    },
                    onDownloadPlaylist: (name, items) async {
                      int count = 0;
                      for (final t in items.take(10)) {
                        final path = t['path'] as String? ?? '';
                        final vid = t['videoId'] as String? ?? path.replaceFirst('online://', '');
                        if (vid.isEmpty) continue;
                        final saved = await _channel.invokeMethod<String>('downloadOnlineTrack', {
                          'videoId': vid,
                          'title': t['title'] ?? 'Track',
                          'artist': t['artist'] ?? 'Melopii',
                        });
                        if (saved != null) count++;
                      }
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Downloaded $count tracks from "$name" ♪')),
                        );
                        if (count > 0) _scanLibrary();
                      }
                    },
                  )),
                  _fadeTabPage(3, MelopiiAiTab(
                    library: _visibleLibrary,
                    regionCode: _regionCode,
                    languageCode: _languageCode,
                    bottomInset: currentTrack != null ? miniBottom + 78 : miniBottom + 4,
                    currentPath: currentTrack?['path'] as String?,
                    onExecuteAction: _executeAiAction,
                    onPlayTracks: (tracks, idx) => _playQueueIndex(tracks, idx, expandPlayer: true),
                    onSaveAiPrefs: _scheduleSaveState,
                  )),
                  _fadeTabPage(4, SettingsTab(
                    key: _settingsKey,
                    globalDsp: _globalDsp,
                    themeStyle: _themeStyle,
                    onThemeStyleChanged: (s) {
                      setState(() => _themeStyle = s);
                      widget.onArtChanged(_albumArt, _dynamicColors, _customAccentArgb, s);
                      _scheduleSaveState();
                    },
                    telemetry: _telemetry,
                    onAlbumCornerRadiusChanged: (r) {
                      setState(() => _albumCornerRadius = r);
                      _scheduleSaveState();
                    },
                    notificationsEnabled: _notificationsEnabled,
                    onNotificationsEnabledChanged: (v) {
                      setState(() => _notificationsEnabled = v);
                      _scheduleSaveState();
                      if (!v) {
                        _channel.invokeMethod('stopMediaService');
                      } else if (_queueIndex >= 0 && _queueIndex < _queue.length) {
                        _updateNotification(_queue[_queueIndex], _telemetry.isPlaying);
                      }
                    },
                    picksNotificationsEnabled: _picksNotificationsEnabled,
                    onPicksNotificationsChanged: (v) {
                      setState(() => _picksNotificationsEnabled = v);
                      _scheduleSaveState();
                    },
                    onTriggerPickNotification: _triggerPickNotification,
                    globalMediaFxMode: _globalMediaFxMode,
                    callBooster: _callBooster,
                    ringtoneBooster: _ringtoneBooster,
                    customGlobalBands: _customGlobalBands,
                    customGlobalPreamp: _customGlobalPreamp,
                    customGlobalBass: _customGlobalBass,
                    customGlobalTreble: _customGlobalTreble,
                    customGlobalBalance: _customGlobalBalance,
                    customGlobalVirtualize: _customGlobalVirtualize,
                    customGlobalReverbMix: _customGlobalReverbMix,
                    customGlobalRotation3d: _customGlobalRotation3d,
                    customGlobalPitch: _customGlobalPitch,
                    customGlobalLoudness: _customGlobalLoudness,
                    customGlobalBoost: _customGlobalBoost,
                    customGlobalOptimize: _customGlobalOptimize,
                    smartEngineEnabled: _smartEngineEnabled,
                    smartEngineMode: _smartEngineMode,
                    detectedSourceType: _detectedSourceType,
                    detectedSourceLabel: _detectedSourceLabel,
                    detectedOutputType: _detectedOutputType,
                    detectedOutputLabel: _detectedOutputLabel,
                    detectedDeviceId: _detectedDeviceId,
                    smartCustomProfiles: _smartCustomProfiles,
                    customAccentArgb: _customAccentArgb,
                    widgetStyle: _widgetStyle,
                    widgetCornerRadius: _widgetCornerRadius,
                    widgetOpacity: _widgetOpacity,
                    widgetShowArt: _widgetShowArt,
                    widgetShowProgress: _widgetShowProgress,
                    widgetShowControls: _widgetShowControls,
                    onWidgetConfigChanged: ({
                      String? style,
                      double? cornerRadius,
                      double? opacity,
                      bool? showArt,
                      bool? showProgress,
                      bool? showControls,
                    }) {
                      setState(() {
                        if (style != null) _widgetStyle = style;
                        if (cornerRadius != null) _widgetCornerRadius = cornerRadius;
                        if (opacity != null) _widgetOpacity = opacity;
                        if (showArt != null) _widgetShowArt = showArt;
                        if (showProgress != null) _widgetShowProgress = showProgress;
                        if (showControls != null) _widgetShowControls = showControls;
                      });
                      _syncWidgets();
                    },
                    dvcEnabled: _dvcEnabled,
                    replayGainEnabled: _replayGainEnabled,
                    fadeOnPlayPause: _fadeOnPlayPause,
                    bufferSizeMs: _bufferSizeMs,
                    resamplerQuality: _resamplerQuality,
                    visEnabled: _visEnabled,
                    visOpacity: _visOpacity,
                    launcherIconVisible: _launcherIconVisible,
                    dynamicColors: _dynamicColors,
                    openPlayerOnTap: _openPlayerOnTap,
                    colorfulKnobs: _colorfulKnobs,
                    gaplessPlayback: _gaplessPlayback,
                    resumeOnHeadset: _resumeOnHeadset,
                    resumeOnBluetooth: _resumeOnBluetooth,
                    strictMediaKeys: _strictMediaKeys,
                    keepScreenOn: _keepScreenOn,
                    restorePosition: _restorePosition,
                    monoEnabled: _monoEnabled,
                    crossfadeMs: _crossfadeMs,
                    albumCornerRadius: _albumCornerRadius,
                    seekbarStyle: _seekbarStyle,
                    albumArtStyle: _albumArtStyle,
                    visMode: _visMode,
                    libraryViewStyle: _libraryViewStyle,
                    ignoreShortTracks: _ignoreShortTracks,
                    allFolders: _allFolders,
                    excludedFolders: _excludedFolders,
                    outputDevice: _outputDevice,
                    sampleRate: _telemetry.sampleRate,
                    activeVisName: _visConfig.name,
                    visPresetCount: _visPresets.length,
                    libraryCount: _library.length,
                    sleepMinutesRemaining: _sleepMinutesRemaining,
                    onGlobalDspChanged: (v) {
                      setState(() => _globalDsp = v);
                      _syncGlobalDsp();
                    },
                    onGlobalMediaFxModeChanged: (m) {
                      setState(() {
                        _globalMediaFxMode = m;
                        _globalDsp = m != GlobalMediaFxMode.off;
                      });
                      _syncGlobalDsp();
                    },
                    onCallRingBoostChanged: (v) {
                      setState(() => _callRingBoost = v);
                      _channel.invokeMethod('setDeviceBoosts', {'callBoost': _callBooster, 'ringBoost': _ringtoneBooster});
                    },
                    onCallBoosterChanged: (v) {
                      setState(() => _callBooster = v);
                      _channel.invokeMethod('setDeviceBoosts', {'callBoost': v, 'ringBoost': _ringtoneBooster});
                      _scheduleSaveState();
                    },
                    onRingtoneBoosterChanged: (v) {
                      setState(() => _ringtoneBooster = v);
                      _channel.invokeMethod('setDeviceBoosts', {'callBoost': _callBooster, 'ringBoost': v});
                      _scheduleSaveState();
                    },
                    onCustomGlobalBandChanged: (i, v) {
                      setState(() => _customGlobalBands[i] = v);
                      _syncGlobalDsp();
                    },
                    onCustomGlobalPreampChanged: (v) {
                      setState(() => _customGlobalPreamp = v);
                      _syncGlobalDsp();
                    },
                    onCustomGlobalBassChanged: (v) {
                      setState(() => _customGlobalBass = v);
                      _syncGlobalDsp();
                    },
                    onCustomGlobalTrebleChanged: (v) {
                      setState(() => _customGlobalTreble = v);
                      _syncGlobalDsp();
                    },
                    onCustomGlobalBalanceChanged: (v) => setState(() => _customGlobalBalance = v),
                    onCustomGlobalVirtualizeChanged: (v) {
                      setState(() => _customGlobalVirtualize = v);
                      _syncGlobalDsp();
                    },
                    onCustomGlobalReverbMixChanged: (v) {
                      setState(() => _customGlobalReverbMix = v);
                      _syncGlobalDsp();
                    },
                    onCustomGlobalRotation3dChanged: (v) => setState(() => _customGlobalRotation3d = v),
                    onCustomGlobalPitchChanged: (v) => setState(() => _customGlobalPitch = v),
                    onCustomGlobalLoudnessChanged: (v) {
                      setState(() => _customGlobalLoudness = v);
                      _syncGlobalDsp();
                    },
                    onCustomGlobalBoostChanged: (v) {
                      setState(() => _customGlobalBoost = v);
                      _syncGlobalDsp();
                    },
                    onCustomGlobalOptimizeChanged: (v) => setState(() => _customGlobalOptimize = v),
                    onSmartEngineEnabledChanged: (v) {
                      setState(() => _smartEngineEnabled = v);
                      if (v) _applySmartEngineProfile();
                      _scheduleSaveState();
                    },
                    onSmartEngineModeChanged: (m) {
                      setState(() => _smartEngineMode = m);
                      if (_smartEngineEnabled) _applySmartEngineProfile();
                      _scheduleSaveState();
                    },
                    onSmartCustomProfileChanged: (p) {
                      setState(() => _smartCustomProfiles[p.key] = p);
                      if (_smartEngineEnabled && _smartEngineMode == SmartEngineMode.custom) {
                        _applySmartEngineProfile();
                      }
                      _scheduleSaveState();
                    },
                    onRefreshSmartContext: _refreshSmartAudioContext,
                    onDvcChanged: (v) {
                      setState(() => _dvcEnabled = v);
                      _scheduleSaveState();
                    },
                    onReplayGainChanged: (v) {
                      setState(() => _replayGainEnabled = v);
                      _scheduleSaveState();
                    },
                    onFadeOnPlayPauseChanged: (v) {
                      setState(() => _fadeOnPlayPause = v);
                      _scheduleSaveState();
                    },
                    onBufferSizeChanged: (v) {
                      setState(() => _bufferSizeMs = v);
                      _engine.setBufferMs(v);
                      _scheduleSaveState();
                    },
                    onResamplerQualityChanged: (q) {
                      setState(() => _resamplerQuality = q);
                      _scheduleSaveState();
                    },
                    onVisEnabledChanged: (v) => setState(() => _visEnabled = v),
                    onVisOpacityChanged: (v) => setState(() => _visOpacity = v),
                    onLauncherIconChanged: (v) {
                      setState(() => _launcherIconVisible = v);
                      _channel.invokeMethod('setLauncherIconVisible', {'visible': v});
                    },
                    onDynamicColorsChanged: (v) {
                      setState(() => _dynamicColors = v);
                      widget.onArtChanged(_albumArt, v, _customAccentArgb);
                      _scheduleSaveState();
                    },
                    onCustomAccentChanged: (argb) {
                      setState(() => _customAccentArgb = argb);
                      widget.onArtChanged(_albumArt, _dynamicColors, argb);
                      _scheduleSaveState();
                    },
                    onOpenPlayerOnTapChanged: (v) => setState(() => _openPlayerOnTap = v),
                    onColorfulKnobsChanged: (v) => setState(() => _colorfulKnobs = v),
                    onGaplessChanged: (v) => setState(() => _gaplessPlayback = v),
                    onResumeHeadsetChanged: (v) => setState(() => _resumeOnHeadset = v),
                    onResumeBluetoothChanged: (v) => setState(() => _resumeOnBluetooth = v),
                    onStrictMediaKeysChanged: (v) => setState(() => _strictMediaKeys = v),
                    onKeepScreenOnChanged: (v) {
                      setState(() => _keepScreenOn = v);
                      _channel.invokeMethod('setKeepScreenOn', {'enable': v});
                      _scheduleSaveState();
                    },
                    onRestorePositionChanged: (v) {
                      setState(() => _restorePosition = v);
                      _scheduleSaveState();
                    },
                    onMonoChanged: (v) {
                      setState(() => _monoEnabled = v);
                      _engine.setMono(v);
                      _scheduleSaveState();
                    },
                    onCrossfadeChanged: (v) {
                      setState(() => _crossfadeMs = v);
                      _engine.setCrossfadeMs(v);
                      _scheduleSaveState();
                    },
                    onAlbumCornerChanged: (v) => setState(() => _albumCornerRadius = v),
                    languageCode: _languageCode,
                    regionCode: _regionCode,
                    onOpenAi: _openMelopiiAi,
                    appIconVariant: _appIconVariant,
                    onAppIconVariantChanged: (v) {
                      setState(() => _appIconVariant = v);
                      _channel.invokeMethod('setAppIconVariant', {'variant': v});
                      _scheduleSaveState();
                    },
                    onLanguageChanged: (c) {
                      setState(() => _languageCode = c);
                      _scheduleSaveState();
                    },
                    onRegionChanged: (r) {
                      setState(() => _regionCode = r);
                      _scheduleSaveState();
                    },
                    showSeekButtons: _showSeekButtons,
                    playerControlStyle: _playerControlStyle,
                    onShowSeekButtonsChanged: (v) {
                      setState(() => _showSeekButtons = v);
                      _scheduleSaveState();
                    },
                    onPlayerControlStyleChanged: (s) {
                      setState(() => _playerControlStyle = s);
                      _scheduleSaveState();
                    },
                    onSeekbarStyleChanged: (s) {
                      setState(() => _seekbarStyle = s);
                      _scheduleSaveState();
                    },
                    onAlbumArtStyleChanged: (s) {
                      setState(() => _albumArtStyle = s);
                      _scheduleSaveState();
                    },
                    onVisModeChanged: (m) {
                      setState(() => _visMode = m);
                      _scheduleSaveState();
                    },
                    onLibraryViewStyleChanged: (s) {
                      setState(() => _libraryViewStyle = s);
                      _scheduleSaveState();
                    },
                    onIgnoreShortTracksChanged: (v) {
                      setState(() => _ignoreShortTracks = v);
                      _scheduleSaveState();
                    },
                    onToggleFolderExcluded: (f) {
                      setState(() {
                        if (_excludedFolders.contains(f)) {
                          _excludedFolders.remove(f);
                        } else {
                          _excludedFolders.add(f);
                        }
                      });
                      _scheduleSaveState();
                    },
                    onPickVisPreset: _openVisPicker,
                    onOpenSleepTimer: _openSleepTimer,
                    onRescanLibrary: _scanLibrary,
                    onOpenEqTab: () => _switchTab(1),
                    onOpenAutoEq: _openAutoEqSheet,
                    onResetDefaults: () {
                      setState(() {
                        _master = true;
                        _presetName = 'Nholm Default';
                        _preamp = 0.0;
                        for (int i = 0; i < 10; i++) {
                          _bands[i] = kSoundWebsPresets.first.gains[i];
                        }
                        _bass = 50.0;
                        _treble = 50.0;
                        _balance = 0.0;
                        _stereoWidth = 500.0;
                        _limiterEnabled = true;
                        _limiterThreshold = -1.0;
                        _reverbEnabled = false;
                        _monoEnabled = false;
                        _tempo = 1.0;
                        _colorfulKnobs = true;
                        _dynamicColors = true;
                        _albumCornerRadius = 26.0;
                      });
                      _applyAllDsp();
                      _engine.setTempo(1.0);
                      widget.onArtChanged(_albumArt, true);
                    },
                  )),
                ],
              ),
            ),

            // 2. Dais Dark Sleek Flush 3-Button Navbar (slides smoothly down as Player expands)
            AnimatedBuilder(
              animation: _sheetCtrl,
              builder: (_, child) {
                final p = _sheetCtrl.value.clamp(0.0, 1.0);
                return Positioned(
                  left: 0,
                  right: 0,
                  bottom: -(p * (74.0 + bottomPad + 16.0)),
                  child: Opacity(
                    opacity: (1.0 - p * 2.4).clamp(0.0, 1.0),
                    child: IgnorePointer(ignoring: p > 0.3, child: child),
                  ),
                );
              },
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, 0, 12, dockBottom),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      height: 64.0,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).brightness == Brightness.light
                            ? const Color(0xDCFFFFFF)
                            : Color.alphaBlend(cs.primary.withValues(alpha: 0.12), const Color(0xDC141320)),
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _dockItem(0, Icons.library_music_rounded, 'Library', cs, key: _guideDockLibKey),
                          _dockItem(1, Icons.equalizer_rounded, 'EQ', cs, key: _guideDockEqKey),
                          _dockItem(2, Icons.home_rounded, 'Home', cs),
                          _dockItem(3, Icons.pets_rounded, 'Pii-Pii', cs),
                          _dockItem(4, Icons.tune_rounded, 'Settings', cs, key: _guideDockSetKey),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 3. Continuous 1:1 Morphing Mini-Player <-> Full Player Sheet
            AnimatedBuilder(
              animation: _sheetCtrl,
              builder: (_, __) => MorphingPlayerOverlay(
                progress: _sheetCtrl.value,
                miniBottom: miniBottom,
                morphOriginRect: _playerMorphOrigin,
                currentTrack: currentTrack,
                queue: _queue,
                queueIndex: _queueIndex,
                albumArt: _albumArt,
                telemetry: _telemetry,
                waveformBars: _waveformBars,
                visPreset: _visConfig,
                visPresets: _visPresets,
                visIndex: _visIndex,
                onSelectVisPreset: _selectVisPreset,
                visAutoMode: _visAutoMode,
                onCycleVisAutoMode: () {
                  setState(() {
                    _visAutoMode = VisAutoMode.values[(_visAutoMode.index + 1) % VisAutoMode.values.length];
                  });
                  _scheduleSaveState();
                },
                visEnabled: _visEnabled,
                visOpacity: _visOpacity,
                visMode: _visMode,
                seekbarStyle: _seekbarStyle,
                albumArtStyle: _albumArtStyle,
                eqEnabled: _master,
                shuffle: _shuffle,
                repeatMode: _repeatMode,
                monoEnabled: _monoEnabled,
                tempo: _tempo,
                rating: _ratings[currentTrack?['path']] ?? 0,
                albumCornerRadius: _albumCornerRadius,
                sleepMinutesRemaining: _sleepMinutesRemaining,
                showSeekButtons: _showSeekButtons,
                playerControlStyle: _playerControlStyle,
                isLoading: _onlineLoading,
                onSeekRelative: (deltaMs) {
                  final dur = _telemetry.durationMs;
                  final target = (_telemetry.positionMs + deltaMs).clamp(0, dur > 0 ? dur : 1 << 30);
                  _engine.seekMs(target);
                },
                onDragUpdate: (delta) {
                  if (delta < 0 && _sheetCtrl.value > 0.92 && _playerMorphOrigin == null) {
                    _libraryKey.currentState?.restorePlaybackSource();
                    final r = _libraryKey.currentState?.rectForTrack(currentTrack?['path'] as String?);
                    if (r != null) setState(() => _playerMorphOrigin = r);
                  }
                  _sheetCtrl.value = (_sheetCtrl.value + delta).clamp(0.0, 1.0);
                },
                onDragEnd: (vel) {
                  final v = (vel / 2200.0).clamp(-1.4, 1.4);
                  if (vel > 280) {
                    _animateSheet(1.0, velocity: v.abs());
                  } else if (vel < -280) {
                    _libraryKey.currentState?.restorePlaybackSource();
                    final r = _libraryKey.currentState?.rectForTrack(currentTrack?['path'] as String?);
                    if (r != null) setState(() => _playerMorphOrigin = r);
                    _animateSheet(0.0, velocity: -v.abs());
                  } else {
                    final target = _sheetCtrl.value >= 0.45 ? 1.0 : 0.0;
                    if (target == 0.0) {
                      _libraryKey.currentState?.restorePlaybackSource();
                      final r = _libraryKey.currentState?.rectForTrack(currentTrack?['path'] as String?);
                      if (r != null) setState(() => _playerMorphOrigin = r);
                    }
                    _animateSheet(target, velocity: v * 0.4);
                  }
                },
                onExpand: () {
                  setState(() => _playerMorphOrigin = null);
                  _animateSheet(1.0);
                },
                onCollapse: () {
                  _libraryKey.currentState?.restorePlaybackSource();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    final r = _libraryKey.currentState?.rectForTrack(currentTrack?['path'] as String?);
                    if (r != null) setState(() => _playerMorphOrigin = r);
                  });
                  _animateSheet(0.0);
                },
                onPlayPause: _togglePlayPause,
                onPrev: _playPrev,
                onNext: _playNext,
                onSelectQueueIndex: (idx) => _playQueueIndex(_queue, idx),
                onToggleShuffle: () => setState(() => _shuffle = !_shuffle),
                onToggleRepeat: () => setState(() => _repeatMode = (_repeatMode + 1) % 4),
                onToggleMono: () {
                  setState(() => _monoEnabled = !_monoEnabled);
                  _engine.setMono(_monoEnabled);
                },
                onToggleRating: () {
                  final path = currentTrack?['path'] as String?;
                  if (path == null) return;
                  setState(() => _ratings[path] = (_ratings[path] ?? 0) > 0 ? 0 : 1);
                  _scheduleSaveState();
                },
                onSeek: (ms) => _engine.seekMs(ms),
                onCycleVis: _cycleVisualizer,
                onCycleVisMode: () {
                  setState(() {
                    if (!_visEnabled) {
                      _visEnabled = true;
                      _visMode = VisMode.overshadow;
                    } else if (_visMode == VisMode.overshadow) {
                      _visMode = VisMode.withAlbumArt;
                    } else if (_visMode == VisMode.withAlbumArt) {
                      _visMode = VisMode.fullScreen;
                    } else {
                      _visEnabled = false;
                    }
                  });
                  _scheduleSaveState();
                },
                onOpenSleepTimer: _openSleepTimer,
                onOpenTempo: _openTempoSheet,
                onOpenAudioInfo: _openAudioInfoSheet,
                onOpenEq: () {
                  _animateSheet(0.0);
                  _switchTab(1);
                },
                onZoomOutToFolder: () {
                  _animateSheet(0.0);
                  _switchTab(0);
                  final folder = currentTrack?['folder'] as String?;
                  if (folder != null && folder.isNotEmpty) {
                    _libraryKey.currentState?.openFolder(folder);
                  }
                },
                onTrackAction: _handleTrackAction,
              ),
            ),

            // First-Use Poweramp-Style Interactive Coach Guide
            if (_showFirstGuide)
              _buildFirstUseGuide(cs),

            // Cute Melopii Squishy Jelly Intro Loading Splash
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_showIntro,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  opacity: _showIntro ? 1.0 : 0.0,
                  child: _SquishyJellySplash(primary: cs.primary, secondary: cs.secondary),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _dockItem(
    int index,
    IconData icon,
    String label,
    ColorScheme cs, {
    Key? key,
    Widget Function(bool active)? customIcon,
  }) {
    final active = _tab == index;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final inactiveColor = isLight ? const Color(0x70161622) : const Color(0x75FFFFFF);
    final activeColor = isLight ? cs.primary : Colors.white;
    return Expanded(
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: () => _switchTab(index),
        child: SizedBox(
          height: 64,
          child: Center(
            child: customIcon != null
                ? customIcon(active)
                : AnimatedScale(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    scale: active ? 1.12 : 1.0,
                    child: Icon(
                      icon,
                      size: 27,
                      color: active ? activeColor : inactiveColor,
                      shadows: active
                          ? [Shadow(color: cs.primary.withValues(alpha: 0.55), blurRadius: 12)]
                          : null,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildFirstUseGuide(ColorScheme cs) {
    final size = MediaQuery.of(context).size;
    final topPad = MediaQuery.of(context).padding.top;
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final key = _activeGuideKey ?? (_sheetCtrl.value > 0.7 ? 'player' : switch (_tab) { 1 => 'eq', 2 => 'ai', 3 => 'settings', _ => 'library' });

    // Targeted callout pills: (topY or null, bottomY or null, text, align)
    final List<(double?, double?, String, Alignment)> callouts = switch (key) {
      'eq' => [
          (topPad + 54, null, 'Tap Advanced or swipe left/right for Decks', Alignment.centerRight),
          (topPad + 118, null, 'Tap Presets pill inside the EQ visualizer', Alignment.centerLeft),
          (null, bottomPad + 148, 'Every deck has its own Reset & Power toggle', Alignment.center),
        ],
      'ai' => [
          (topPad + 64, null, 'Tap Tune icon for Gemini, Groq & System AI', Alignment.centerRight),
          (null, bottomPad + 148, 'Ask Melopii AI to play, stream, mix or tune EQ', Alignment.center),
        ],
      'settings' => [
          (topPad + 66, null, 'Device FX & Smart Source per-app profiles', Alignment.center),
          (topPad + 230, null, 'Permissions & Live Home Widget Engine', Alignment.center),
        ],
      'player' => [
          (topPad + 56, null, 'Swipe visualizer pill left/right to switch presets', Alignment.center),
          (size.height * 0.44, null, 'Swipe up for Lyrics • Tap 3-dot for Actions', Alignment.center),
          (null, bottomPad + 128, 'Swipe down anywhere to minimize to playlist', Alignment.center),
        ],
      _ => [
          (topPad + 58, null, 'Tap Search, View Style, or Sort on top bar', Alignment.centerRight),
          (size.height * 0.36, null, 'Tap to play • Long-press to multi-select', Alignment.centerLeft),
          (null, bottomPad + 92, 'Switch Library, Equalizer & Settings', Alignment.center),
        ],
    };

    void dismiss() {
      setState(() {
        _seenGuides.add(key);
        _showFirstGuide = false;
        _activeGuideKey = null;
      });
      _scheduleSaveState();
    }

    Widget featheredPill(String text) {
      return ShaderMask(
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
          stops: [0.0, 0.08, 0.92, 1.0],
        ).createShader(rect),
        blendMode: BlendMode.dstIn,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color.alphaBlend(cs.primary.withValues(alpha: 0.22), const Color(0xB8141422)),
                    const Color(0xB8141422),
                  ],
                ),
              ),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.1,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: dismiss,
        child: Container(
          color: Colors.black.withValues(alpha: 0.56),
          child: Stack(
            children: [
              for (final (topY, botY, label, align) in callouts)
                Positioned(
                  left: 18,
                  right: 18,
                  top: topY,
                  bottom: botY,
                  child: Align(
                    alignment: align,
                    child: featheredPill(label),
                  ),
                ),
              Positioned(
                top: topPad + 12,
                right: 14,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: dismiss,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.close_rounded,
                      size: 28,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SquishyJellySplash extends StatefulWidget {
  final Color primary;
  final Color secondary;

  const _SquishyJellySplash({required this.primary, required this.secondary});

  @override
  State<_SquishyJellySplash> createState() => _SquishyJellySplashState();
}

class _SquishyJellySplashState extends State<_SquishyJellySplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    )..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF33146E),
            Color(0xFF1E0B47),
            Color(0xFF0E0620),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) {
          final v = _ctrl.value;
          // Phase 1 (0.0..0.44): Cat mascot pops in cleanly
          // Phase 2 (0.42..0.72): Cat morphs into M-icon
          // Phase 3 (0.60..1.00): "melopii" cute fluffy bold title reveals underneath
          final catIn = Curves.easeOutBack.transform((v / 0.36).clamp(0.0, 1.0));
          final morphT = Curves.easeInOutCubic.transform(((v - 0.40) / 0.30).clamp(0.0, 1.0));
          final titleT = Curves.easeOutCubic.transform(((v - 0.58) / 0.34).clamp(0.0, 1.0));

          final catOpacity = (1.0 - morphT).clamp(0.0, 1.0);
          final catScale = catIn * (1.0 - morphT * 0.38);
          final iconOpacity = morphT.clamp(0.0, 1.0);
          final iconScale = 0.62 + 0.38 * Curves.easeOutBack.transform(morphT);

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 132,
                height: 132,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFFB388FF).withValues(alpha: 0.34),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    if (catOpacity > 0.01)
                      Opacity(
                        opacity: catOpacity,
                        child: Transform.scale(
                          scale: catScale,
                          child: Image.asset(
                            'assets/melopii_agent.png',
                            width: 108,
                            height: 108,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                          ),
                        ),
                      ),
                    if (iconOpacity > 0.01)
                      Opacity(
                        opacity: iconOpacity,
                        child: Transform.scale(
                          scale: iconScale,
                          child: Image.asset(
                            'assets/ic_tile_melopii.png',
                            width: 88,
                            height: 88,
                            color: Colors.white,
                            colorBlendMode: BlendMode.srcIn,
                            filterQuality: FilterQuality.high,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Opacity(
                opacity: titleT,
                child: Transform.translate(
                  offset: Offset(0, (1.0 - titleT) * 14.0),
                  child: const Text(
                    'melopii',
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.9,
                      color: Colors.white,
                      shadows: [
                        Shadow(color: Color(0x88B388FF), blurRadius: 22),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
