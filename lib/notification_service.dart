import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'sound_store.dart';

typedef NotificationTapCallback = void Function(String payload);

/// Android 原生通知（新消息提醒 + 点击跳转）
class AppNotifications {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _inited = false;
  static const String channelId = 'messages';
  static const String channelIdNoVibrate = 'messages_no_vibrate';
  static NotificationTapCallback? _onTap;
  static String? _pendingPayload;
  static String? _tmpDir;

  static Future<void> init({NotificationTapCallback? onTap}) async {
    _onTap = onTap;
    if (_inited) return;
    try {
      const android = AndroidInitializationSettings('ic_stat_otto');
      await _plugin.initialize(
        settings: const InitializationSettings(android: android),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            _onTap?.call(payload);
          }
        },
      );
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      try {
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            channelId,
            '消息通知',
            description: '新消息提醒',
            importance: Importance.high,
            playSound: false,
            enableVibration: true,
          ),
        );
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            channelIdNoVibrate,
            '消息通知（不震动）',
            description: '新消息提醒（关闭震动时使用）',
            importance: Importance.high,
            playSound: false,
            enableVibration: false,
          ),
        );
      } catch (_) {}
      try {
        await androidPlugin?.requestNotificationsPermission();
      } catch (_) {}
     // 冷启动：App 是被通知点开的，记录 payload 等首页加载后处理
      try {
        _tmpDir = (await getTemporaryDirectory()).path;
      } catch (_) {}
      try {
        final launch = await _plugin.getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp == true) {
          final p = launch?.notificationResponse?.payload;
          if (p != null && p.isNotEmpty) _pendingPayload = p;
        }
      } catch (_) {}
    } catch (_) {}
    _inited = true;
  }

  /// 重新申请通知权限（确保 Activity 已就绪时调用）
  static Future<void> requestPermission() async {
    try {
      await init();
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
    } catch (_) {}
  }

  static String? consumePendingPayload() {
    final p = _pendingPayload;
    _pendingPayload = null;
    return p;
  }

  /// 只看本地是否已有头像缓存（同步判断，不阻塞通知弹出）
  static String? _cachedAvatarPath(String url) {
    if (url.isEmpty || _tmpDir == null) return null;
    try {
      final name = 'notif_avatar_${url.split('?').first.hashCode}.img';
      final f = File('$_tmpDir/$name');
      if (f.existsSync() && f.lengthSync() > 100) return f.path;
    } catch (_) {}
    return null;
  }

  /// 公告：提前下载头像缓存（会话列表轮询时调用，保证首次通知就有头像）
  static void prefetchAvatar(String url) => _prefetchAvatar(url);

  /// 立即下载头像（最多等 2.5 秒），用于通知首次展示时带上头像
  static Future<String?> _downloadAvatarNow(String url) async {
    if (url.isEmpty || _tmpDir == null) return null;
    try {
      final name = 'notif_avatar_${url.split('?').first.hashCode}.img';
      final path = '$_tmpDir/$name';
      final f = File(path);
      if (f.existsSync() && f.lengthSync() > 100) return path;
      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(milliseconds: 2500));
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        await f.writeAsBytes(res.bodyBytes, flush: true);
        return path;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> cancel(int id) async {
    await init();
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  static Future<void> cancelAll() async {
    await init();
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }

  /// 后台静默下载头像供下次通知使用，不阻塞本次通知
  static void _prefetchAvatar(String url) {
    if (url.isEmpty || _tmpDir == null) return;
    final name = 'notif_avatar_${url.split('?').first.hashCode}.img';
    final path = '$_tmpDir/$name';
    final f = File(path);
    try {
      if (f.existsSync() && f.lengthSync() > 100) return;
    } catch (_) {}
    http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 8))
        .then((res) async {
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        await f.writeAsBytes(res.bodyBytes, flush: true);
      }
    }).catchError((_) {});
  }

  static Future<void> showNewMessage(
    String title,
    String body, {
    int number = 0,
    int uid = 0,
    String avatarUrl = '',
    String name = '',
  }) async {
    await init();
    try {
      // 首次通知也带头像：未缓存则快速下载（最多等 2.5 秒），失败再后台补
      String? avatarPath;
      if (avatarUrl.isNotEmpty) {
        avatarPath = _cachedAvatarPath(avatarUrl);
        if (avatarPath == null) {
          avatarPath = await _downloadAvatarNow(avatarUrl);
        }
        if (avatarPath == null) _prefetchAvatar(avatarUrl);
      }
      final payload = uid > 0
          ? jsonEncode({'uid': uid, 'name': name})
          : null;
      final useVibrate = SoundStore.vibrate;
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          useVibrate ? channelId : channelIdNoVibrate,
          useVibrate ? '消息通知' : '消息通知（不震动）',
          channelDescription: '新消息提醒',
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.public,
          playSound: false,
          enableVibration: useVibrate,
          icon: 'ic_stat_otto',
          largeIcon:
              avatarPath != null ? FilePathAndroidBitmap(avatarPath) : null,
          styleInformation: BigTextStyleInformation(body),
          category: AndroidNotificationCategory.message,
          number: number,
          onlyAlertOnce: false,
          autoCancel: true,
        ),
      );
      await _plugin.show(
        id: uid > 0 ? uid : DateTime.now().millisecondsSinceEpoch ~/ 1000 % 100000,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload,
      );
    } catch (_) {}
  }

  /// 后台推送（公告/活动弹窗），点击可打开链接
  static Future<void> showPush({
    required int id,
    required String title,
    required String body,
    String url = '',
  }) async {
    await init();
    try {
      final useVibrate = SoundStore.vibrate;
      await _plugin.show(
        id: 1000000 + (id % 1000000),
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            useVibrate ? channelId : channelIdNoVibrate,
            useVibrate ? '消息通知' : '消息通知（不震动）',
            channelDescription: '新消息提醒',
            importance: Importance.high,
            priority: Priority.high,
            visibility: NotificationVisibility.public,
            playSound: false,
            enableVibration: useVibrate,
            icon: 'ic_stat_otto',
            styleInformation: BigTextStyleInformation(body),
            category: AndroidNotificationCategory.message,
            autoCancel: true,
          ),
        ),
        payload: jsonEncode(url.isNotEmpty ? {'url': url} : {'push': id}),
      );
    } catch (_) {}
  }
}
