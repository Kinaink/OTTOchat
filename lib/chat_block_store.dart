import 'package:flutter/foundation.dart';

import 'api.dart';

/// 聊天室拉黑名单全局共享（聊天室与"我的-黑名单"页面共用，立即生效）
class ChatBlockStore {
  static final Set<int> _blocked = {};
  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static bool isBlocked(int uid) => _blocked.contains(uid);

  static Set<int> get blocked => Set.unmodifiable(_blocked);

  static void applyList(List<Map<String, dynamic>> list) {
    _blocked.clear();
    for (final b in list) {
      final uid = int.tryParse('${b['uid'] ?? 0}') ?? 0;
      if (uid > 0) _blocked.add(uid);
    }
    version.value++;
  }

  static Future<void> refresh(String chatToken) async {
    try {
      final list = await Api.chatBlocks(chatToken);
      applyList(list);
    } catch (_) {}
  }

  static Future<void> block(String chatToken, int uid) async {
    await Api.chatBlock(chatToken, uid);
    _blocked.add(uid);
    version.value++;
  }

  static Future<void> unblock(String chatToken, int uid) async {
    await Api.chatUnblock(chatToken, uid);
    _blocked.remove(uid);
    version.value++;
  }
}
