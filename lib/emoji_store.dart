import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'local_prefs.dart';
import 'session.dart';

/// 表情包图集（来自表情市场 API，或本地保存的图集）
class EmojiPack {
  final int id;
  final String title;
  final String desc;
  final int authorUid;
  final String authorName;
  final List<String> stickers;
  final String updatedAt;

  const EmojiPack({
    required this.id,
    required this.title,
    required this.desc,
    required this.authorUid,
    required this.authorName,
    required this.stickers,
    required this.updatedAt,
  });

  factory EmojiPack.fromJson(Map<String, dynamic> j) {
    final raw = (j['stickers'] as List?) ?? const [];
    final list = <String>[];
    for (final e in raw) {
      if (e is Map) {
        final u = '${e['url'] ?? ''}'.trim();
        if (u.isNotEmpty) list.add(u);
      } else {
        final u = '$e'.trim();
        if (u.isNotEmpty) list.add(u);
      }
    }
    return EmojiPack(
      id: int.tryParse('${j['id'] ?? 0}') ?? 0,
      title: '${j['title'] ?? ''}'.trim(),
      desc: '${j['description'] ?? j['desc'] ?? ''}'.trim(),
      authorUid: int.tryParse('${j['uid'] ?? j['author_uid'] ?? 0}') ?? 0,
      authorName: '${j['author_name'] ?? j['username'] ?? ''}'.trim(),
      stickers: list,
      updatedAt: '${j['updated_at'] ?? j['updated'] ?? ''}',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': desc,
        'uid': authorUid,
        'author_name': authorName,
        'stickers': stickers,
        'updated_at': updatedAt,
      };
}

/// 本地表情 + 已下载的在线表情图集（按用户分别保存）
class EmojiStore {
  static final ValueNotifier<int> version = ValueNotifier<int>(0);
  static List<String> _local = [];
  static List<EmojiPack> _packs = [];
  static int _loadedUid = -1;
  static Future<void>? _loading;

  static List<String> get local => List.unmodifiable(_local);
  static List<EmojiPack> get packs => List.unmodifiable(_packs);

  static String _key(int uid) => 'emoji_${uid}';

  static Future<void> load() async {
    if (!session.isLoggedIn) return;
    final uid = session.uid;
    if (_loadedUid == uid && _loading == null) return;
    if (_loading != null) return _loading;
    _loading = () async {
      try {
        final raw = await LocalPrefs.get(_key(uid));
        if (raw is String && raw.isNotEmpty) {
          final m = jsonDecode(raw);
          if (m is Map<String, dynamic>) {
            _local = ((m['local'] as List?) ?? const [])
                .map((e) => '$e'.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            _packs = ((m['packs'] as List?) ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(EmojiPack.fromJson)
                .where((p) => p.id > 0 && p.stickers.isNotEmpty)
                .toList();
          }
        } else {
          _local = [];
          _packs = [];
        }
      } catch (_) {
        _local = [];
        _packs = [];
      }
      _loadedUid = uid;
      _loading = null;
      version.value++;
    }();
    return _loading;
  }

  static Future<void> _persist() async {
    if (!session.isLoggedIn) return;
    try {
      await LocalPrefs.set(
        _key(session.uid),
        jsonEncode({
          'local': _local,
          'packs': _packs.map((p) => p.toJson()).toList(),
        }),
      );
    } catch (_) {}
    version.value++;
  }

  static Future<void> addLocal(String url) async {
    await load();
    if (url.isEmpty || _local.contains(url)) return;
    _local.insert(0, url);
    await _persist();
  }

  static Future<void> removeLocal(String url) async {
    await load();
    if (_local.remove(url)) await _persist();
  }

  static bool hasPack(int id) => _packs.any((p) => p.id == id);

  static Future<void> addPack(EmojiPack p) async {
    await load();
    _packs.removeWhere((e) => e.id == p.id);
    _packs.insert(0, p);
    await _persist();
  }

  static Future<void> removePack(int id) async {
    await load();
    _packs.removeWhere((e) => e.id == id);
    await _persist();
  }

  /// 用户切换/退出时清空内存数据
  static void reset() {
    _local = [];
    _packs = [];
    _loadedUid = -1;
    _loading = null;
    version.value++;
  }
}
