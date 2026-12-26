import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 登录会话（本地 JSON 文件持久化）
class Session extends ChangeNotifier {
  int uid = 0;
  String token = '';
  String username = '';
  String avatarUrl = '';
  String email = '';

  bool get isLoggedIn => token.isNotEmpty && uid > 0;

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/ottochat_session.json');
  }

  Future<void> load() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        final raw = await f.readAsString();
        if (raw.isNotEmpty) {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          uid = int.tryParse('${m['uid'] ?? 0}') ?? 0;
          token = '${m['token'] ?? ''}';
          username = '${m['username'] ?? ''}';
          avatarUrl = '${m['avatar_url'] ?? ''}';
          email = '${m['email'] ?? ''}';
        }
      }
    } catch (_) {
      // 忽略损坏的本地缓存
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode({
        'uid': uid,
        'token': token,
        'username': username,
        'avatar_url': avatarUrl,
        'email': email,
      }));
    } catch (_) {
      // 写失败不影响当前会话
    }
  }

  Future<void> save(Map<String, dynamic> data) async {
    uid = int.tryParse('${data['uid'] ?? 0}') ?? 0;
    token = '${data['token'] ?? ''}';
    username = '${data['username'] ?? username}';
    avatarUrl = '${data['avatar_url'] ?? avatarUrl}';
    email = '${data['email'] ?? email}';
    await _persist();
    notifyListeners();
  }

  Future<void> updateProfile({String? username, String? avatarUrl}) async {
    if (username != null && username.isNotEmpty) this.username = username;
    if (avatarUrl != null && avatarUrl.isNotEmpty) this.avatarUrl = avatarUrl;
    await _persist();
    notifyListeners();
  }

  Future<void> logout() async {
    uid = 0;
    token = '';
    username = '';
    avatarUrl = '';
    email = '';
    try {
      final f = await _file();
      if (await f.exists()) await f.delete();
    } catch (_) {}
    notifyListeners();
  }
}

final Session session = Session();
