import 'api.dart';
import 'session.dart';

/// 刷新自己的资料（新的头像签名链接、昵称），进入页面/回前台时调用
class SelfProfile {
  static Future<void> refresh() async {
    if (!session.isLoggedIn) return;
    try {
      final res = await Api.profile();
      final d = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      await session.updateProfile(
        username: '${d['username'] ?? d['user_name'] ?? ''}',
        avatarUrl: '${d['avatar_url'] ?? ''}',
      );
    } catch (_) {}
  }
}
