import 'dart:async';

import 'api.dart';

class UserBrief {
  final int uid;
  final String username;
  final String avatarUrl;

  const UserBrief({
    required this.uid,
    required this.username,
    required this.avatarUrl,
  });
}

/// 用户资料缓存：头像/昵称缺失时用 GET /api/user/{uid} 兜底（同网页版）
/// 注意：签名头像 URL 会过期，失败时调用方应使用 force:true 取新链接。
class AvatarStore {
  static final Map<int, UserBrief> _cache = {};
  static final Map<int, Future<UserBrief?>> _pending = {};

  // 限制并发，避免启动时几十个 /api/user 请求同时发出被限流
  static int _active = 0;
  static final List<Completer<void>> _waiters = [];
  static const int _maxConcurrent = 4;

  static UserBrief? peek(int uid) => _cache[uid];

  static Future<void> _acquire() async {
    if (_active < _maxConcurrent) {
      _active++;
      return;
    }
    final c = Completer<void>();
    _waiters.add(c);
    await c.future;
  }

  static void _release() {
    _active--;
    if (_active < _maxConcurrent && _waiters.isNotEmpty) {
      final c = _waiters.removeAt(0);
      c.complete();
    }
  }

  /// [force] 绕过本地缓存，重新请求最新头像链接（不长期复用旧签名 URL）
  static Future<UserBrief?> fetch(int uid, {bool force = false}) {
    if (uid <= 0) return Future.value(null);
    if (!force) {
      final cached = _cache[uid];
      if (cached != null) return Future.value(cached);
    }
    final existing = _pending[uid];
    if (existing != null) return existing;
    final f = () async {
      try {
        await _acquire();
        try {
          final d = await Api.getUser(uid);
          final info = UserBrief(
            uid: uid,
            username: '${d['username'] ?? d['user_name'] ?? ''}'.trim(),
            avatarUrl: '${d['avatar_url'] ?? ''}'.trim(),
          );
          if (info.avatarUrl.isNotEmpty || info.username.isNotEmpty) {
            _cache[uid] = info;
          }
          return info;
        } finally {
          _release();
        }
      } catch (_) {
        return null;
      } finally {
        _pending.remove(uid);
      }
    }();
    _pending[uid] = f;
    return f;
  }
}
