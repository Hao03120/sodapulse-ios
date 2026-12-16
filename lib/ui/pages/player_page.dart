/// SodaPulse iOS — Player page: visualizer stage + lyrics + transport.
library;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../services/native_bridge.dart';
import '../../services/online_source.dart';
import '../widgets/folia_stage.dart';

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  bool _showStage = true;
  String? _lyricTrackId;

  Future<void> _maybeLoadLyrics() async {
    final s = AppState.instance;
    final t = s.currentTrack;
    if (t == null) return;
    if (_lyricTrackId == t.id) return;
    _lyricTrackId = t.id;

    s.setLyricsLoading(true);
    String raw = '';
    if (t.localPath != null) {
      raw = await NativeBridge.instance.readEmbeddedLyric(t.localPath!);
    }
    if (raw.trim().isEmpty) {
      if (t.source == 'netease') {
        raw = await OnlineSource.instance.neteaseLyric(t.id);
      } else if (t.source == 'qq') {
        raw = await OnlineSource.instance.qqLyric(t.id);
      }
    }
    if (!mounted) return;
    s.setLyrics(OnlineSource.instance.parseLyricDocument(raw));
    s.setLyricsLoading(false);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        final track = s.currentTrack;
        // Fire-and-forget lyric fetch when the track changes.
        WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadLyrics());

        return SafeArea(
          child: Column(
            children: [
              // ---- stage ----
              Expanded(
                flex: 5,
                child: GestureDetector(
                  onTap: () => setState(() => _showStage = !_showStage),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_showStage)
                        FoliaStage(config: s.visualizer.toBridgeJson())
                      else
                        const ColoredBox(color: SodaTheme.bg),
                      Positioned(
                        top: 8,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: SodaTheme.glass(radius: 20),
                          child: Text(
                            '${s.visualizer.mode} · ${s.visualizer.intensity}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: SodaTheme.textDim,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ---- lyrics ----
              Expanded(flex: 3, child: _LyricsView(state: s)),

              // ---- track info ----
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track?.title ?? '未播放',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: SodaTheme.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            track == null
                                ? '—'
                                : (track.artist.isEmpty
                                      ? '未知艺人'
                                      : track.artist),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: SodaTheme.textDim,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: track == null
                          ? null
                          : () => s.toggleFavorite(track.id),
                      icon: Icon(
                        track != null && s.isFavorite(track.id)
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: track != null && s.isFavorite(track.id)
                            ? SodaTheme.accent
                            : SodaTheme.textDim,
                      ),
                    ),
                  ],
                ),
              ),

              // ---- progress ----
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Text(
                      _fmt(s.positionMs),
                      style: const TextStyle(
                        fontSize: 10,
                        color: SodaTheme.textDim,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: s.durationMs <= 0
                            ? 0
                            : s.positionMs.clamp(0, s.durationMs).toDouble(),
                        max: s.durationMs <= 0 ? 1 : s.durationMs.toDouble(),
                        onChanged: (v) {
                          s.setPosition(v.toInt());
                          NativeBridge.instance.seek(v.toInt());
                        },
                      ),
                    ),
                    Text(
                      _fmt(s.durationMs),
                      style: const TextStyle(
                        fontSize: 10,
                        color: SodaTheme.textDim,
                      ),
                    ),
                  ],
                ),
              ),

              // ---- transport ----
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: () {
                        s.setShuffle(!s.shuffle);
                      },
                      icon: Icon(
                        Icons.shuffle,
                        size: 20,
                        color: s.shuffle ? SodaTheme.accent : SodaTheme.textDim,
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        s.previous();
                        _loadCurrent();
                      },
                      icon: const Icon(
                        Icons.skip_previous,
                        size: 28,
                        color: SodaTheme.text,
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () {
                        if (s.playing) {
                          NativeBridge.instance.pause();
                          s.setPlaying(false);
                        } else {
                          NativeBridge.instance.play();
                          s.setPlaying(true);
                        }
                      },
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [SodaTheme.accent, SodaTheme.accent2],
                          ),
                        ),
                        child: Icon(
                          s.playing ? Icons.pause : Icons.play_arrow,
                          size: 30,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () {
                        s.next();
                        _loadCurrent();
                      },
                      icon: const Icon(
                        Icons.skip_next,
                        size: 28,
                        color: SodaTheme.text,
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        s.cycleRepeat();
                      },
                      icon: Icon(
                        s.repeatMode == 'one' ? Icons.repeat_one : Icons.repeat,
                        size: 20,
                        color: s.repeatMode == 'off'
                            ? SodaTheme.textDim
                            : SodaTheme.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _loadCurrent() {
    final t = AppState.instance.currentTrack;
    if (t != null) {
      NativeBridge.instance.load(t, url: t.url, path: t.localPath);
      NativeBridge.instance.play();
    }
  }

  String _fmt(int ms) {
    final total = ms ~/ 1000;
    final m = total ~/ 60;
    final sec = total % 60;
    return '$m:${sec.toString().padLeft(2, '0')}';
  }
}

class _LyricsView extends StatelessWidget {
  const _LyricsView({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    if (state.lyricsLoading) {
      return const Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (state.lyrics.isEmpty) {
      return Center(
        child: Text(
          state.currentTrack == null ? '选择歌曲开始播放' : '暂无歌词',
          style: const TextStyle(fontSize: 12, color: SodaTheme.textDim),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
      itemCount: state.lyrics.length,
      itemBuilder: (context, i) {
        final line = state.lyrics[i];
        final active = i == state.lyricIndex;
        final distance = (i - state.lyricIndex).abs();
        final opacity = distance == 0
            ? 1.0
            : distance == 1
            ? 0.55
            : 0.25;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                line.text,
                style: TextStyle(
                  fontSize: 16 * state.lyricsFontScale,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                  color: fade(SodaTheme.text, opacity),
                ),
              ),
              if (state.lyricsTranslation &&
                  line.translation != null &&
                  line.translation!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    line.translation!,
                    style: TextStyle(
                      fontSize: 12 * state.lyricsFontScale,
                      color: fade(SodaTheme.textDim, opacity),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
