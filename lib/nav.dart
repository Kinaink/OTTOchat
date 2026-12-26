import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'pages/chat_page.dart';
import 'session.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

const MethodChannel _nativeNav = MethodChannel('ottochat/notification');
int _lastNativeTapId = 0;

/// 注册原生通知点击监听（App 启动时调用一次）
void initNativeNotificationTap() {
  _nativeNav.setMethodCallHandler((call) async {
    if (call.method == 'notificationTap') {
      _handleNativeTap(call.arguments);
    }
    return null;
  });
}

/// 处理原生暂存的点击（冷启动 / 被系统重新拉起 App 时补处理）
Future<void> consumeNativePendingTap() async {
  try {
    final res = await _nativeNav.invokeMethod('consumePendingTap');
    _handleNativeTap(res);
  } catch (_) {}
}

void _handleNativeTap(dynamic args) {
  if (args is! Map) return;
  final id = int.tryParse('${args['id'] ?? 0}') ?? 0;
  final payload = '${args['payload'] ?? ''}';
  if (id <= _lastNativeTapId || payload.isEmpty) return;
  _lastNativeTapId = id;
  handleNotificationPayload(payload);
}

/// 点击通知跳转到对应聊天页
void handleNotificationPayload(String payload) {
  try {
    final m = jsonDecode(payload) as Map<String, dynamic>;
    final uid = int.tryParse('${m['uid'] ?? 0}') ?? 0;
    final name = '${m['name'] ?? ''}';
    if (uid <= 0) {
      // 推送弹窗（非聊天）：有链接就打开
      final url = '${m['url'] ?? ''}';
      if (url.isNotEmpty) {
        launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
      return;
    }
    if (!session.isLoggedIn) return;
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(
      builder: (_) => ChatPage(
        friendUid: uid,
        friendName: name.isEmpty ? 'UID $uid' : name,
        friendAvatar: '',
      ),
    ));
  } catch (_) {}
}
