/// SodaPulse iOS — data models.
library;

class Track {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String source; // local | netease | qq | qishui | plugin
  final String? url; // remote stream url
  final String? localPath;
  final String? coverUrl;
  final int durationMs;
  final String quality; // 128k | 320k | flac | hires | atmos | master

  const Track({
    required this.id,
    required this.title,
    this.artist = '',
    this.album = '',
    this.source = 'local',
    this.url,
    this.localPath,
    this.coverUrl,
    this.durationMs = 0,
    this.quality = '320k',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'album': album,
    'source': source,
    'url': url,
    'localPath': localPath,
    'coverUrl': coverUrl,
    'durationMs': durationMs,
    'quality': quality,
  };

  static Track fromJson(Map<dynamic, dynamic> m) => Track(
    id: '${m['id'] ?? ''}',
    title: '${m['title'] ?? ''}',
    artist: '${m['artist'] ?? ''}',
    album: '${m['album'] ?? ''}',
    source: '${m['source'] ?? 'local'}',
    url: m['url'] as String?,
    localPath: m['localPath'] as String?,
    coverUrl: m['coverUrl'] as String?,
    durationMs: (m['durationMs'] as num?)?.toInt() ?? 0,
    quality: '${m['quality'] ?? '320k'}',
  );
}

class LyricWord {
  final String text;
  final int startMs;
  final int durationMs;

  const LyricWord(this.text, this.startMs, this.durationMs);
}

class LyricLine {
  final int timeMs;
  final String text;
  final String? translation;
  final List<LyricWord> words;

  const LyricLine({
    required this.timeMs,
    required this.text,
    this.translation,
    this.words = const [],
  });
}

class EqBand {
  final double freq;
  final double gainDb;
  final double q;

  const EqBand({required this.freq, this.gainDb = 0, this.q = 1.0});

  EqBand copyWith({double? gainDb}) =>
      EqBand(freq: freq, gainDb: gainDb ?? this.gainDb, q: q);
}

class VisualizerConfig {
  final String mode;
  final String background;
  final String intensity; // calm | normal | chaotic
  final String themeMode; // day | night | system
  final double fontScale;
  final bool showTranslation;

  const VisualizerConfig({
    this.mode = 'sonnet',
    this.background = 'sonnet',
    this.intensity = 'normal',
    this.themeMode = 'system',
    this.fontScale = 1.0,
    this.showTranslation = true,
  });

  VisualizerConfig copyWith({
    String? mode,
    String? background,
    String? intensity,
    String? themeMode,
    double? fontScale,
    bool? showTranslation,
  }) => VisualizerConfig(
    mode: mode ?? this.mode,
    background: background ?? this.background,
    intensity: intensity ?? this.intensity,
    themeMode: themeMode ?? this.themeMode,
    fontScale: fontScale ?? this.fontScale,
    showTranslation: showTranslation ?? this.showTranslation,
  );

  Map<String, dynamic> toBridgeJson() => {
    'mode': mode,
    'background': background,
    'intensity': intensity,
    'themeMode': themeMode,
    'fontScale': fontScale,
    'showTranslation': showTranslation,
  };

  Map<String, dynamic> toJson() => toBridgeJson();

  static VisualizerConfig fromJson(Map<dynamic, dynamic> m) => VisualizerConfig(
    mode: '${m['mode'] ?? 'sonnet'}',
    background: '${m['background'] ?? 'sonnet'}',
    intensity: '${m['intensity'] ?? 'normal'}',
    themeMode: '${m['themeMode'] ?? 'system'}',
    fontScale: (m['fontScale'] as num?)?.toDouble() ?? 1.0,
    showTranslation: (m['showTranslation'] as bool?) ?? true,
  );
}

/// Visualizer modes shipped by folia_web (mirrors the bundle's own table).
const List<String> kVisualizerModes = [
  'sonnet',
  'tempera',
  'lumiere',
  'hanabi',
  'machi',
  'monet',
  'nebbia',
  'diorama',
  'partita',
  'pendolo',
  'claddagh',
  'cappella',
  'cadenza',
  'tilt',
  'fume',
  'shell',
  'still',
  'metaphor',
  'wave-light',
  'spectrum',
];
