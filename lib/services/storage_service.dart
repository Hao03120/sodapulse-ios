/// SodaPulse iOS — local persistence (JSON files under Documents/).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/models.dart';

class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  Directory? _root;

  Future<Directory> root() async {
    if (_root != null) return _root!;
    Directory dir;
    try {
      final base = await NativeBridgeDocs.documentsDir();
      dir = Directory('$base/sodapulse');
    } catch (_) {
      dir = Directory('${Directory.systemTemp.path}/sodapulse');
    }
    if (!await dir.exists()) await dir.create(recursive: true);
    _root = dir;
    return dir;
  }

  Future<File> _file(String name) async => File('${(await root()).path}/$name');

  Future<void> saveBackup() async {
    final s = AppState.instance;
    final payload = {
      'schema': 'soda_pulse_backup_v1',
      'exportedAtMs': DateTime.now().millisecondsSinceEpoch,
      'favoriteIds': s.favoriteIds,
      'playlists': <List<dynamic>>[],
      'history': [
        for (final t in s.history)
          {
            'trackId': t.id,
            'title': t.title,
            'artist': t.artist,
            'playedAtMs': DateTime.now().millisecondsSinceEpoch,
          },
      ],
      'settings': {
        'visualizer': s.visualizer.toJson(),
        'volume': s.volume,
        'audioQuality': s.audioQuality,
        'eqEnabled': s.eqEnabled,
        'eqBands': [
          for (final b in s.eqBands)
            {'freq': b.freq, 'gain': b.gainDb, 'q': b.q},
        ],
      },
    };
    final f = await _file('backup.json');
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
  }

  Future<Map<String, dynamic>> loadBackup() async {
    try {
      final f = await _file('backup.json');
      if (!await f.exists()) return <String, dynamic>{};
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // ignore corrupt backup
    }
    return <String, dynamic>{};
  }

  Future<void> saveSettings() async {
    final s = AppState.instance;
    final payload = {
      'visualizer': s.visualizer.toJson(),
      'volume': s.volume,
      'audioQuality': s.audioQuality,
      'keepScreenOn': s.keepScreenOn,
      'lyricsTranslation': s.lyricsTranslation,
      'lyricsFontScale': s.lyricsFontScale,
      'eqEnabled': s.eqEnabled,
      'eqBands': [
        for (final b in s.eqBands) {'freq': b.freq, 'gain': b.gainDb, 'q': b.q},
      ],
      'reverbMix': s.reverbMix,
      'compressorAmount': s.compressorAmount,
    };
    final f = await _file('settings.json');
    await f.writeAsString(jsonEncode(payload));
  }

  Future<void> restoreSettings() async {
    try {
      final f = await _file('settings.json');
      if (!await f.exists()) return;
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is! Map) return;
      final s = AppState.instance;
      if (decoded['visualizer'] is Map) {
        s.setVisualizer(
          VisualizerConfig.fromJson(decoded['visualizer'] as Map),
        );
      }
      if (decoded['volume'] is num)
        s.setVolume((decoded['volume'] as num).toDouble());
      if (decoded['audioQuality'] is String) {
        s.setAudioQuality(decoded['audioQuality'] as String);
      }
      if (decoded['keepScreenOn'] is bool) {
        s.setKeepScreenOn(decoded['keepScreenOn'] as bool);
      }
      if (decoded['lyricsTranslation'] is bool) {
        s.setLyricsTranslation(decoded['lyricsTranslation'] as bool);
      }
      if (decoded['lyricsFontScale'] is num) {
        s.setLyricsFontScale((decoded['lyricsFontScale'] as num).toDouble());
      }
      if (decoded['eqEnabled'] is bool) {
        s.setEqEnabled(decoded['eqEnabled'] as bool);
      }
      if (decoded['eqBands'] is List) {
        final bands = decoded['eqBands'] as List;
        for (var i = 0; i < bands.length && i < s.eqBands.length; i++) {
          final b = bands[i];
          if (b is Map && b['gain'] is num) {
            s.setEqBand(i, (b['gain'] as num).toDouble());
          }
        }
      }
      if (decoded['reverbMix'] is num) {
        s.setReverbMix((decoded['reverbMix'] as num).toDouble());
      }
      if (decoded['compressorAmount'] is num) {
        s.setCompressorAmount((decoded['compressorAmount'] as num).toDouble());
      }
    } catch (_) {
      // ignore corrupt settings
    }
  }

  /// Persists the scanned library so the app starts warm.
  Future<void> saveLibrary(List<Track> tracks) async {
    final f = await _file('library.json');
    await f.writeAsString(jsonEncode([for (final t in tracks) t.toJson()]));
  }

  Future<List<Track>> loadLibrary() async {
    try {
      final f = await _file('library.json');
      if (!await f.exists()) return const [];
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is! List) return const [];
      return [
        for (final e in decoded)
          if (e is Map) Track.fromJson(e),
      ];
    } catch (_) {
      return const [];
    }
  }
}

/// Thin alias so this file does not import the bridge directly (avoids a cycle).
class NativeBridgeDocs {
  static const MethodChannel _ch = MethodChannel('sodapulse/native');
  static Future<String> documentsDir() async {
    final res = await _ch.invokeMethod<String>('documentsDir');
    return res ?? Directory.systemTemp.path;
  }
}
