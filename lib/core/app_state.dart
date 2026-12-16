/// SodaPulse iOS — global app state (ChangeNotifier, no external deps).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'models.dart';
import '../services/storage_service.dart';

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  // ---- library ----
  final List<Track> library = <Track>[];
  final List<Track> queue = <Track>[];
  final List<Track> history = <Track>[];
  final List<String> favoriteIds = <String>[];

  int currentIndex = 0;
  bool playing = false;
  int positionMs = 0;
  int durationMs = 0;
  double volume = 1.0;
  bool shuffle = false;
  String repeatMode = 'off'; // off | all | one

  // ---- eq / effects ----
  List<EqBand> eqBands = const [
    EqBand(freq: 31),
    EqBand(freq: 62),
    EqBand(freq: 125),
    EqBand(freq: 250),
    EqBand(freq: 500),
    EqBand(freq: 1000),
    EqBand(freq: 2000),
    EqBand(freq: 4000),
    EqBand(freq: 8000),
    EqBand(freq: 16000),
  ];
  bool eqEnabled = false;
  double reverbMix = 0.0;
  double compressorAmount = 0.0;

  // ---- stage ----
  VisualizerConfig visualizer = const VisualizerConfig();
  double bass = 0, lowMid = 0, mid = 0, vocal = 0, treble = 0, power = 0;
  List<int> spectrum = List<int>.filled(32, 0);

  // ---- lyrics ----
  List<LyricLine> lyrics = const [];
  int lyricIndex = 0;
  bool lyricsLoading = false;

  // ---- account ----
  bool isLoggedIn = false;
  bool isVip = false;
  String userName = '';
  String userId = '';
  String avatarUrl = '';

  // ---- settings ----
  bool keepScreenOn = true;
  bool lyricsTranslation = true;
  double lyricsFontScale = 1.0;
  String audioQuality = 'flac';
  String outputDevice = 'system';

  // ---- downloads ----
  final Map<String, double> downloadProgress = <String, double>{};

  Track? get currentTrack {
    if (queue.isEmpty) return null;
    if (currentIndex < 0 || currentIndex >= queue.length) return null;
    return queue[currentIndex];
  }

  bool isFavorite(String id) => favoriteIds.contains(id);

  void toggleFavorite(String id) {
    if (favoriteIds.contains(id)) {
      favoriteIds.remove(id);
    } else {
      favoriteIds.add(id);
    }
    notifyListeners();
  }

  void setLibrary(List<Track> tracks) {
    library
      ..clear()
      ..addAll(tracks);
    notifyListeners();
  }

  void playQueue(List<Track> tracks, int index) {
    queue
      ..clear()
      ..addAll(tracks);
    currentIndex = index.clamp(0, tracks.isEmpty ? 0 : tracks.length - 1);
    playing = tracks.isNotEmpty;
    positionMs = 0;
    notifyListeners();
  }

  void setCurrentIndex(int index) {
    if (queue.isEmpty) return;
    currentIndex = index.clamp(0, queue.length - 1);
    positionMs = 0;
    notifyListeners();
  }

  void next() {
    if (queue.isEmpty) return;
    if (shuffle) {
      var n = currentIndex;
      while (queue.length > 1 && n == currentIndex) {
        n = DateTime.now().microsecond % queue.length;
      }
      currentIndex = n;
    } else if (repeatMode == 'one') {
      // keep index
    } else {
      currentIndex = (currentIndex + 1) % queue.length;
    }
    positionMs = 0;
    notifyListeners();
  }

  void previous() {
    if (queue.isEmpty) return;
    if (positionMs > 3000) {
      positionMs = 0;
    } else {
      currentIndex = (currentIndex - 1 + queue.length) % queue.length;
    }
    notifyListeners();
  }

  void setPlaying(bool v) {
    playing = v;
    notifyListeners();
  }

  void setPosition(int ms) {
    positionMs = ms;
    _updateLyricIndex();
    notifyListeners();
  }

  void setDuration(int ms) {
    durationMs = ms;
    notifyListeners();
  }

  void setVolume(double v) {
    volume = v.clamp(0.0, 1.0);
    notifyListeners();
  }

  void setShuffle(bool v) {
    shuffle = v;
    notifyListeners();
  }

  void cycleRepeat() {
    repeatMode = switch (repeatMode) {
      'off' => 'all',
      'all' => 'one',
      _ => 'off',
    };
    notifyListeners();
  }

  void setEqEnabled(bool v) {
    eqEnabled = v;
    notifyListeners();
  }

  void setEqBand(int i, double gainDb) {
    if (i < 0 || i >= eqBands.length) return;
    eqBands = List<EqBand>.of(eqBands)
      ..[i] = eqBands[i].copyWith(gainDb: gainDb);
    notifyListeners();
  }

  void resetEq() {
    eqBands = [for (final b in eqBands) b.copyWith(gainDb: 0)];
    notifyListeners();
  }

  void setReverbMix(double v) {
    reverbMix = v.clamp(0.0, 1.0);
    notifyListeners();
  }

  void setCompressorAmount(double v) {
    compressorAmount = v.clamp(0.0, 1.0);
    notifyListeners();
  }

  void setVisualizer(VisualizerConfig c) {
    visualizer = c;
    notifyListeners();
  }

  void updateSpectrum(
    List<int> bands,
    double p,
    double b,
    double lm,
    double m,
    double v,
    double t,
  ) {
    if (bands.length == 32) spectrum = List<int>.of(bands);
    power = p;
    bass = b;
    lowMid = lm;
    mid = m;
    vocal = v;
    treble = t;
    notifyListeners();
  }

  void setLyrics(List<LyricLine> lines) {
    lyrics = lines;
    lyricIndex = 0;
    notifyListeners();
  }

  void setLyricsLoading(bool v) {
    lyricsLoading = v;
    notifyListeners();
  }

  void _updateLyricIndex() {
    if (lyrics.isEmpty) return;
    var idx = 0;
    for (var i = 0; i < lyrics.length; i++) {
      if (lyrics[i].timeMs <= positionMs) {
        idx = i;
      } else {
        break;
      }
    }
    lyricIndex = idx;
  }

  void setAccount({
    required bool loggedIn,
    required bool vip,
    String name = '',
    String uid = '',
    String avatar = '',
  }) {
    isLoggedIn = loggedIn;
    isVip = vip;
    userName = name;
    userId = uid;
    avatarUrl = avatar;
    notifyListeners();
  }

  void setKeepScreenOn(bool v) {
    keepScreenOn = v;
    notifyListeners();
  }

  void setLyricsTranslation(bool v) {
    lyricsTranslation = v;
    notifyListeners();
  }

  void setLyricsFontScale(double v) {
    lyricsFontScale = v.clamp(0.6, 2.0);
    notifyListeners();
  }

  void setAudioQuality(String q) {
    audioQuality = q;
    notifyListeners();
  }

  void setOutputDevice(String d) {
    outputDevice = d;
    notifyListeners();
  }

  void setDownloadProgress(String id, double p) {
    if (p >= 1.0) {
      downloadProgress.remove(id);
    } else {
      downloadProgress[id] = p;
    }
    notifyListeners();
  }

  void addHistory(Track t) {
    history.removeWhere((e) => e.id == t.id);
    history.insert(0, t);
    if (history.length > 200) history.removeRange(200, history.length);
    notifyListeners();
  }

  /// Drives the lyric clock locally when no native position callback arrives.
  Timer? _clock;
  void startClock() {
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (playing && durationMs > 0) {
        positionMs += 200;
        if (positionMs >= durationMs) {
          if (repeatMode == 'one') {
            positionMs = 0;
          } else {
            next();
          }
        }
        _updateLyricIndex();
        notifyListeners();
      }
    });
  }

  void stopClock() {
    _clock?.cancel();
    _clock = null;
  }

  /// Restores persisted library and starts the lyric clock.
  Future<void> bootstrap() async {
    try {
      final saved = await StorageService.instance.loadLibrary();
      if (saved.isNotEmpty) {
        library
          ..clear()
          ..addAll(saved);
        queue
          ..clear()
          ..addAll(saved);
        currentIndex = 0;
        durationMs = saved.first.durationMs;
      }
    } catch (_) {
      // first launch: no library yet
    }
    startClock();
    notifyListeners();
  }
}
