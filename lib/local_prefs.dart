import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 本地配置（会话置顶等），存 JSON 文件
class LocalPrefs {
  static Map<String, dynamic> _data = {};
  static bool _loaded = false;

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/ottochat_prefs.json');
  }

  static Future<void> _ensure() async {
    if (_loaded) return;
    try {
      final f = await _file();
      if (await f.exists()) {
        final raw = await f.readAsString();
        if (raw.isNotEmpty) {
          final m = jsonDecode(raw);
          if (m is Map<String, dynamic>) _data = m;
        }
      }
    } catch (_) {}
    _loaded = true;
  }

  static Future<void> _save() async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode(_data));
    } catch (_) {}
  }

  static Future<dynamic> get(String key) async {
    await _ensure();
    return _data[key];
  }

  static Future<void> set(String key, dynamic value) async {
    await _ensure();
    _data[key] = value;
    await _save();
  }

  static Future<List<int>> pinnedUids(int uid) async {
    await _ensure();
    final list = _data['pins_$uid'];
    if (list is List) {
      return list
          .map((e) => int.tryParse('$e') ?? 0)
          .where((e) => e > 0)
          .toList();
    }
    return [];
  }

  static Future<void> savePinnedUids(int uid, List<int> pins) async {
    await _ensure();
    _data['pins_$uid'] = pins;
    await _save();
  }
}
