import 'package:flutter/foundation.dart';

/// 全局未读/新消息提示
class UnreadStore {
  static final ValueNotifier<int> total = ValueNotifier<int>(0);
  static final ValueNotifier<int> alert = ValueNotifier<int>(0);
  /// 某个会话已被读完的信号（uid）
  static final ValueNotifier<int> read = ValueNotifier<int>(0);
  static int _lastTotal = 0;
  static String lastTitle = '';
  static String lastBody = '';
  static int lastUid = 0;
  static String lastAvatar = '';

  static void update(int unread,
      {String? title, String? body, int? uid, String? avatar}) {
    if (unread > _lastTotal) {
      if (title != null && title.isNotEmpty) lastTitle = title;
      if (body != null) lastBody = body;
      if (uid != null && uid > 0) lastUid = uid;
      if (avatar != null) lastAvatar = avatar;
      alert.value++;
    }
    _lastTotal = unread;
    total.value = unread;
  }

  /// 读完某个会话，立刻通知列表和角标清零
  static void markConversationRead(int uid) {
    if (uid > 0) read.value = uid;
  }

  static void setTotal(int unread) {
    _lastTotal = unread;
    total.value = unread;
  }

  static void reset() {
    _lastTotal = 0;
    total.value = 0;
    lastTitle = '';
    lastBody = '';
    lastUid = 0;
    lastAvatar = '';
  }
}
