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
class AvatarStore {
  static final Map<int, UserBrief> _cache = {};
  static final Map<int, Future<UserBrief?>> _pending = {};

  static UserBrief? peek(int uid) => _cache[uid];

  static Future<UserBrief?> fetch(int uid) {
    if (uid <= 0) return Future.value(null);
    final cached = _cache[uid];
    if (cached != null) return Future.value(cached);
    return _pending.putIfAbsent(uid, () async {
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
      } catch (_) {
        return null;
      } finally {
        _pending.remove(uid);
      }
    });
  }
}
