import 'package:flutter/foundation.dart';

import 'local_prefs.dart';

/// 会话备注（本地）
class RemarkStore {
  static Map<String, String> _remarks = {};
  static bool _loaded = false;
  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static Future<void> load() async {
    if (_loaded) return;
    try {
      final raw = await LocalPrefs.get('remarks');
      if (raw is Map) {
        _remarks = raw.map((k, v) => MapEntry('$k', '$v'));
      }
    } catch (_) {}
    _loaded = true;
    version.value++;
  }

  static String get(int uid) => _remarks['$uid'] ?? '';

  static Future<void> set(int uid, String name) async {
    final n = name.trim();
    if (n.isEmpty) {
      _remarks.remove('$uid');
    } else {
      _remarks['$uid'] = n;
    }
    await LocalPrefs.set('remarks', Map<String, dynamic>.from(_remarks));
    version.value++;
  }
}
