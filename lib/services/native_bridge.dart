/// SodaPulse iOS — bridge to the Swift native layer.
///
/// One MethodChannel + one EventChannel; no third-party plugins, so the iOS
/// build needs no CocoaPods step.
library;

import 'dart:async';

import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/models.dart';

class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  static const MethodChannel _ch = MethodChannel('sodapulse/native');
  static const EventChannel _events = EventChannel('sodapulse/events');

  StreamSubscription<dynamic>? _sub;
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    _sub = _events.receiveBroadcastStream().listen(_onEvent);
  }

  void _onEvent(dynamic raw) {
    if (raw is! Map) return;
    final type = '${raw['type'] ?? ''}';
    final state = AppState.instance;
    switch (type) {
      case 'position':
        state.setPosition((raw['positionMs'] as num?)?.toInt() ?? 0);
        break;
      case 'duration':
        state.setDuration((raw['durationMs'] as num?)?.toInt() ?? 0);
        break;
      case 'playing':
        state.setPlaying(raw['playing'] == true);
        break;
      case 'completed':
        state.next();
        break;
      case 'spectrum':
        final bands = raw['bands'];
        final list = <int>[];
        if (bands is List) {
          for (final b in bands) {
            list.add((b as num).toInt().clamp(0, 255));
          }
        }
        state.updateSpectrum(
          list,
          (raw['power'] as num?)?.toDouble() ?? 0,
          (raw['bass'] as num?)?.toDouble() ?? 0,
          (raw['lowMid'] as num?)?.toDouble() ?? 0,
          (raw['mid'] as num?)?.toDouble() ?? 0,
          (raw['vocal'] as num?)?.toDouble() ?? 0,
          (raw['treble'] as num?)?.toDouble() ?? 0,
        );
        break;
      case 'error':
        // Surface the message in the log stream only; playback state unchanged.
        break;
    }
  }

  // ---- audio transport ----
  Future<void> load(Track t, {String? url, String? path}) async {
    await _invoke('load', {
      'id': t.id,
      'title': t.title,
      'artist': t.artist,
      'album': t.album,
      'url': url ?? t.url,
      'path': path ?? t.localPath,
      'durationMs': t.durationMs,
    });
  }

  Future<void> play() => _invoke('play', const {});
  Future<void> pause() => _invoke('pause', const {});
  Future<void> stop() => _invoke('stop', const {});
  Future<void> seek(int ms) => _invoke('seek', {'positionMs': ms});
  Future<void> setVolume(double v) => _invoke('setVolume', {'volume': v});
  Future<void> setRate(double r) => _invoke('setRate', {'rate': r});

  Future<void> setEq(List<EqBand> bands, bool enabled) => _invoke('setEq', {
    'enabled': enabled,
    'bands': [
      for (final b in bands) {'freq': b.freq, 'gain': b.gainDb, 'q': b.q},
    ],
  });

  Future<void> setReverb(double mix) => _invoke('setReverb', {'mix': mix});
  Future<void> setCompressor(double amount) =>
      _invoke('setCompressor', {'amount': amount});

  Future<void> startSpectrum() => _invoke('startSpectrum', const {});
  Future<void> stopSpectrum() => _invoke('stopSpectrum', const {});
  Future<void> setKeepScreenOn(bool on) =>
      _invoke('setKeepScreenOn', {'enabled': on});

  // ---- media library ----
  Future<List<Track>> scanLocalLibrary() async {
    final res = await _invoke('scanLocalLibrary', const {});
    final out = <Track>[];
    if (res is List) {
      for (final item in res) {
        if (item is Map) out.add(Track.fromJson(item));
      }
    }
    return out;
  }

  Future<String> pickFiles() async {
    final res = await _invoke('pickFiles', const {});
    return '$res';
  }

  // ---- lyrics ----
  Future<String> readEmbeddedLyric(String path) async {
    final res = await _invoke('readEmbeddedLyric', {'path': path});
    return '${res ?? ''}';
  }

  Future<void> updateNowPlaying(Track t, {bool playing = true}) =>
      _invoke('updateNowPlaying', {
        'id': t.id,
        'title': t.title,
        'artist': t.artist,
        'album': t.album,
        'durationMs': t.durationMs,
        'playing': playing,
      });

  // ---- storage / cache ----
  Future<String> cacheDir() async => '${await _invoke('cacheDir', const {})}';
  Future<String> documentsDir() async =>
      '${await _invoke('documentsDir', const {})}';

  Future<bool> download(String url, String destPath) async {
    final res = await _invoke('download', {'url': url, 'dest': destPath});
    return res == true;
  }

  Future<void> cancelDownload(String url) =>
      _invoke('cancelDownload', {'url': url});

  // ---- web stage ----
  Future<void> setStageConfig(Map<String, dynamic> config) =>
      _invoke('setStageConfig', config);

  Future<String> webStageUrl() async =>
      '${await _invoke('webStageUrl', const {})}';

  Future<void> _invoke(String method, Map<String, dynamic> args) async {
    try {
      await _ch.invokeMethod(method, args);
    } on MissingPluginException {
      // Running on a host without the native layer (tests / desktop preview).
    } on PlatformException {
      // Native side reports its own error state through the event channel.
    }
  }
}
