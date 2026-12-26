import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'local_prefs.dart';
import 'notification_service.dart';
import 'session.dart';
import 'sound_store.dart';

/// 简易推送客户端：每 5 秒向自建 PHP 后台查询是否有推送，
/// 有则用系统通知弹窗展示（类似闲鱼的活动消息弹窗）。
///
/// 后台接口（见 backend/api.php）：
///   GET  api.php?action=poll&uid=..&token=..
///   POST api.php  {action:'register', uid, token}
class PushService {
  static const String baseUrl = 'https://ulic.cc/core/api.php';

  static Timer? _timer;
  static bool _polling = false;
  static bool _registering = false;
  static int _seen = 0;
  static int _seenUid = -1;
  static bool _started = false;

  static void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _poll());
    _started = true;
    _register();
    _poll();
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
    _started = false;
  }

  static Future<void> _register() async {
    if (_registering || !session.isLoggedIn) return;
    _registering = true;
    try {
      await http
          .post(
            Uri.parse(baseUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'action': 'register',
              'uid': session.uid,
              'token': session.token,
            }),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
    } finally {
      _registering = false;
    }
  }

  static Future<void> _poll() async {
    if (_polling || !session.isLoggedIn) return;
    _polling = true;
    try {
      final uid = session.uid;
      if (_seenUid != uid) {
        _seenUid = uid;
        final v = await LocalPrefs.get('push_seen_$uid');
        _seen = v is int ? v : 0;
      }
      final uri = Uri.parse(baseUrl).replace(queryParameters: {
        'action': 'poll',
        'uid': '$uid',
        'token': session.token,
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return;
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is! Map) return;
      final data = j['data'];
      if (data is! List) return;
      for (final raw in data) {
        if (raw is! Map) continue;
        final id = int.tryParse('${raw['id'] ?? 0}') ?? 0;
        if (id <= _seen) continue;
        _seen = id;
        final title = '${raw['title'] ?? 'OTTOchat'}';
        final body = '${raw['body'] ?? raw['content'] ?? ''}';
        final url = '${raw['url'] ?? ''}';
        await AppNotifications.showPush(
          id: id,
          title: title,
          body: body,
          url: url,
        );
        SoundStore.play();
        if (SoundStore.vibrate) HapticFeedback.vibrate();
      }
      if (_seen > 0) await LocalPrefs.set('push_seen_$uid', _seen);
      // 首次启动注册一次设备
      if (!_started) _register();
    } catch (_) {
    } finally {
      _polling = false;
    }
  }
}
