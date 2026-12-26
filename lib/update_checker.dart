import 'dart:convert';

import 'package:http/http.dart' as http;

/// 当前版本
const String kAppVersion = '5.1.5';

/// 更新检测 JSON 地址（可自行修改为你部署的地址）
const String kUpdateJsonUrl = 'https://ulic.cc/ottochat_update.json';

class UpdateInfo {
  final String version;
  final String url;
  final String notes;
  final bool force;

  const UpdateInfo({
    required this.version,
    required this.url,
    required this.notes,
    required this.force,
  });
}

class UpdateChecker {
  /// 版本比较：remote > current 返回 true
  static bool isNewer(String remote, String current) {
    final r = remote.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final c = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (var i = 0; i < 4; i++) {
      final a = i < r.length ? r[i] : 0;
      final b = i < c.length ? c[i] : 0;
      if (a != b) return a > b;
    }
    return false;
  }

  static Future<UpdateInfo?> fetch() async {
    try {
      final res = await http
          .get(Uri.parse(kUpdateJsonUrl))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final m = jsonDecode(utf8.decode(res.bodyBytes));
      if (m is! Map<String, dynamic>) return null;
      final version = '${m['version'] ?? ''}'.trim();
      if (version.isEmpty) return null;
      return UpdateInfo(
        version: version,
        url: '${m['url'] ?? ''}'.trim(),
        notes: '${m['notes'] ?? m['content'] ?? ''}'.trim(),
        force: m['force'] == true || '${m['force'] ?? ''}' == '1',
      );
    } catch (_) {
      return null;
    }
  }
}
