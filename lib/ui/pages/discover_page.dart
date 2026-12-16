/// SodaPulse iOS — Discover: local library + online search.
library;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/native_bridge.dart';
import '../../services/online_source.dart';
import '../../services/storage_service.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final _searchCtrl = TextEditingController();
  String _source = 'netease';
  List<Track> _results = const [];
  bool _searching = false;
  bool _scanning = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() => _scanning = true);
    final tracks = await NativeBridge.instance.scanLocalLibrary();
    if (!mounted) return;
    final s = AppState.instance;
    s.setLibrary(tracks);
    await StorageService.instance.saveLibrary(tracks);
    if (tracks.isNotEmpty && s.queue.isEmpty) {
      s.playQueue(tracks, 0);
    }
    setState(() => _scanning = false);
  }

  Future<void> _search() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _results = const [];
    });
    final src = OnlineSource.instance;
    List<Track> list;
    if (_source == 'netease') {
      list = await src.searchNetease(q);
    } else if (_source == 'qq') {
      list = await src.searchQq(q);
    } else {
      list = await src.qishuiSearch(q);
    }
    if (!mounted) return;
    setState(() {
      _results = list;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        return SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    const Text(
                      'SodaPulse',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: SodaTheme.text,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '扫描本地音乐',
                      onPressed: _scanning ? null : _scan,
                      icon: _scanning
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.folder_open_outlined,
                              color: SodaTheme.textDim,
                            ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        decoration: const InputDecoration(
                          hintText: '搜索歌曲 / 歌手',
                          prefixIcon: Icon(Icons.search, size: 18),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PopupMenuButton<String>(
                      initialValue: _source,
                      onSelected: (v) => setState(() => _source = v),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'netease', child: Text('网易云')),
                        PopupMenuItem(value: 'qq', child: Text('QQ音乐')),
                        PopupMenuItem(value: 'qishui', child: Text('汽水音乐')),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        decoration: SodaTheme.glass(radius: 12),
                        child: Text(
                          _sourceLabel(_source),
                          style: const TextStyle(
                            fontSize: 12,
                            color: SodaTheme.text,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _searching
                    ? const Center(child: CircularProgressIndicator())
                    : _results.isNotEmpty
                    ? _onlineList(s)
                    : _localList(s),
              ),
            ],
          ),
        );
      },
    );
  }

  String _sourceLabel(String s) => switch (s) {
    'netease' => '网易云',
    'qq' => 'QQ',
    'qishui' => '汽水',
    _ => s,
  };

  Widget _localList(AppState s) {
    if (s.library.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.library_music_outlined,
              size: 44,
              color: SodaTheme.textDim,
            ),
            const SizedBox(height: 10),
            const Text('本地曲库为空', style: TextStyle(color: SodaTheme.textDim)),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _scan,
              style: FilledButton.styleFrom(backgroundColor: SodaTheme.accent),
              child: const Text('扫描本地音乐'),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
      itemCount: s.library.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final t = s.library[i];
        return ListTile(
          dense: true,
          leading: const Icon(Icons.music_note, color: SodaTheme.textDim),
          title: Text(
            t.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, color: SodaTheme.text),
          ),
          subtitle: Text(
            t.artist.isEmpty ? '未知艺人' : t.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: SodaTheme.textDim),
          ),
          onTap: () {
            s.playQueue(s.library, i);
            NativeBridge.instance.load(t, path: t.localPath);
            NativeBridge.instance.play();
          },
        );
      },
    );
  }

  Widget _onlineList(AppState s) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
      itemCount: _results.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final t = _results[i];
        return ListTile(
          dense: true,
          leading: const Icon(Icons.cloud_outlined, color: SodaTheme.textDim),
          title: Text(
            t.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, color: SodaTheme.text),
          ),
          subtitle: Text(
            '${t.artist} · ${t.source}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: SodaTheme.textDim),
          ),
          onTap: () async {
            s.playQueue(_results, i);
            final url = t.source == 'netease'
                ? await OnlineSource.instance.neteaseStreamUrl(t.id)
                : null;
            if (url != null) {
              await NativeBridge.instance.load(t, url: url);
              await NativeBridge.instance.play();
            }
          },
        );
      },
    );
  }
}
