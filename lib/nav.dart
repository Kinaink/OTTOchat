import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'pages/chat_page.dart';
import 'session.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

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
