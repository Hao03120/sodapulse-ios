/// SodaPulse iOS — online music sources (NetEase / QQ / Qishui Luna).
///
/// Endpoints mirror the ones recovered from the Android build's libapp.so.
library;

import 'dart:convert';
import 'dart:io';

import '../core/models.dart';
import 'lyric_parser.dart';

class OnlineSource {
  OnlineSource._();
  static final OnlineSource instance = OnlineSource._();

  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 12)
    ..userAgent =
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 '
        '(KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';

  static const Map<String, String> _neteaseHeaders = {
    'Referer': 'https://music.163.com/',
    'Origin': 'https://music.163.com',
  };

  Future<Map<String, dynamic>> _getJson(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    try {
      final req = await _http.getUrl(Uri.parse(url));
      headers.forEach(req.headers.set);
      final res = await req.close();
      final body = await res.transform(utf8.decoder).join();
      if (body.isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return {'data': decoded};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String url,
    Map<String, dynamic> payload, {
    Map<String, String> headers = const {},
  }) async {
    try {
      final req = await _http.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      headers.forEach(req.headers.set);
      req.write(jsonEncode(payload));
      final res = await req.close();
      final body = await res.transform(utf8.decoder).join();
      if (body.isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return {'data': decoded};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  // ---------------- NetEase ----------------

  Future<List<Track>> searchNetease(String keyword, {int limit = 30}) async {
    final url =
        'https://music.163.com/api/cloudsearch/pc?s=${Uri.encodeComponent(keyword)}'
        '&type=1&limit=$limit&offset=0';
    final data = await _getJson(url, headers: _neteaseHeaders);
    final result = data['result'];
    if (result is! Map) return const [];
    final songs = result['songs'];
    if (songs is! List) return const [];
    return [
      for (final s in songs)
        if (s is Map)
          Track(
            id: 'wy_${s['id']}',
            title: '${s['name'] ?? ''}',
            artist: _joinArtists(s['ar'] ?? s['artists']),
            album: _albumName(s['al'] ?? s['album']),
            source: 'netease',
            coverUrl: _albumCover(s['al'] ?? s['album']),
            durationMs: (s['dt'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  Future<List<Track>> neteasePlaylist(String playlistId) async {
    final url = 'https://music.163.com/api/v6/playlist/detail?id=$playlistId';
    final data = await _getJson(url, headers: _neteaseHeaders);
    final pl = data['playlist'];
    if (pl is! Map) return const [];
    final tracks = pl['tracks'];
    if (tracks is! List) return const [];
    return [
      for (final s in tracks)
        if (s is Map)
          Track(
            id: 'wy_${s['id']}',
            title: '${s['name'] ?? ''}',
            artist: _joinArtists(s['ar'] ?? s['artists']),
            album: _albumName(s['al'] ?? s['album']),
            source: 'netease',
            coverUrl: _albumCover(s['al'] ?? s['album']),
            durationMs: (s['dt'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  Future<String> neteaseLyric(String id) async {
    final songId = id.replaceFirst('wy_', '');
    final url =
        'https://music.163.com/api/song/lyric?id=$songId&lv=-1&kv=-1&tv=-1';
    final data = await _getJson(url, headers: _neteaseHeaders);
    final lrc = data['lrc'];
    if (lrc is Map) return '${lrc['lyric'] ?? ''}';
    return '';
  }

  Future<String?> neteaseStreamUrl(String id) async {
    final songId = id.replaceFirst('wy_', '');
    // Public outer-url endpoint; falls back to null when the track is VIP-only.
    final url = 'https://music.163.com/song/media/outer/url?id=$songId.mp3';
    try {
      final req = await _http.getUrl(Uri.parse(url));
      _neteaseHeaders.forEach(req.headers.set);
      req.followRedirects = false;
      final res = await req.close();
      final location = res.headers.value(HttpHeaders.locationHeader);
      await res.drain<void>();
      if (location != null && location.isNotEmpty) return location;
      if (res.statusCode == 200) return url;
    } catch (_) {
      // ignore
    }
    return null;
  }

  // ---------------- QQ Music ----------------

  Future<List<Track>> searchQq(String keyword, {int limit = 30}) async {
    final url =
        'https://c.y.qq.com/soso/fcgi-bin/client_search_cp'
        '?w=${Uri.encodeComponent(keyword)}&format=json&p=1&n=$limit';
    final data = await _getJson(
      url,
      headers: {'Referer': 'https://y.qq.com/', 'User-Agent': _http.userAgent},
    );
    final dataMap = data['data'];
    if (dataMap is! Map) return const [];
    final song = dataMap['song'];
    if (song is! Map) return const [];
    final list = song['list'];
    if (list is! List) return const [];
    return [
      for (final s in list)
        if (s is Map)
          Track(
            id: 'qq_${s['songmid'] ?? s['songid']}',
            title: '${s['songname'] ?? ''}',
            artist: _joinQqSingers(s['singer']),
            album: '${s['albumname'] ?? ''}',
            source: 'qq',
            durationMs: ((s['interval'] as num?)?.toInt() ?? 0) * 1000,
          ),
    ];
  }

  Future<String> qqLyric(String id) async {
    final mid = id.replaceFirst('qq_', '');
    final url =
        'https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg'
        '?songmid=$mid&format=json&nobase64=1';
    final data = await _getJson(
      url,
      headers: {'Referer': 'https://y.qq.com/', 'User-Agent': _http.userAgent},
    );
    return '${data['lyric'] ?? ''}';
  }

  // ---------------- Qishui / Luna ----------------

  /// Qishui endpoints observed in the Android build:
  ///   https://api.qishui.com  /luna/pc/feed/mode, /luna/pc/me/collection/media,
  ///   /luna/pc/playlist/detail, /luna/me/playlist/recommend
  Future<List<Track>> qishuiFeed() async {
    final data = await _getJson(
      'https://api.qishui.com/luna/pc/feed/mode',
      headers: {
        'User-Agent': 'LunaPC/3.8.0(467160162)',
        'Accept': 'application/json',
      },
    );
    return _tracksFromQishui(data);
  }

  Future<List<Track>> qishuiSearch(String keyword) async {
    final data = await _getJson(
      'https://api.qishui.com/luna/pc/feed/song-tab?keyword=${Uri.encodeComponent(keyword)}',
      headers: {
        'User-Agent': 'LunaPC/3.8.0(467160162)',
        'Accept': 'application/json',
      },
    );
    return _tracksFromQishui(data);
  }

  Future<List<Track>> _tracksFromQishui(Map<String, dynamic> data) async {
    final out = <Track>[];
    void walk(dynamic node) {
      if (node is Map) {
        final id = node['id'] ?? node['track_id'] ?? node['media_id'];
        final title = node['title'] ?? node['name'];
        if (id != null && title is String && title.isNotEmpty) {
          out.add(
            Track(
              id: 'qs_$id',
              title: title,
              artist: '${node['artist'] ?? node['singer'] ?? ''}',
              album: '${node['album'] ?? ''}',
              source: 'qishui',
              coverUrl: node['cover'] as String?,
              durationMs: (node['duration'] as num?)?.toInt() ?? 0,
            ),
          );
        }
        for (final v in node.values) {
          walk(v);
        }
      } else if (node is List) {
        for (final v in node) {
          walk(v);
        }
      }
    }

    walk(data);
    return out.take(40).toList();
  }

  // ---------------- helpers ----------------

  String _joinArtists(dynamic ar) {
    if (ar is List) {
      return ar
          .map((e) => e is Map ? '${e['name'] ?? ''}' : '')
          .where((e) => e.isNotEmpty)
          .join(' / ');
    }
    return '';
  }

  String _joinQqSingers(dynamic singer) {
    if (singer is List) {
      return singer
          .map((e) => e is Map ? '${e['name'] ?? ''}' : '')
          .where((e) => e.isNotEmpty)
          .join(' / ');
    }
    return '';
  }

  String _albumName(dynamic al) => al is Map ? '${al['name'] ?? ''}' : '';
  String? _albumCover(dynamic al) => al is Map ? al['picUrl'] as String? : null;

  /// Resolves a lyric document into parsed lines (LRC or TTML).
  List<LyricLine> parseLyricDocument(String raw) {
    if (raw.trimLeft().startsWith('<')) return LyricParser.parseTtml(raw);
    return LyricParser.parseLrc(raw);
  }
}
