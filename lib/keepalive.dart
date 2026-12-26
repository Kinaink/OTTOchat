import 'package:flutter/services.dart';

/// 安卓后台保活相关（电池优化白名单、应用设置）
class KeepAliveHelper {
  static const MethodChannel _channel =
      MethodChannel('ottochat/keepalive');

  static Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      final r = await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations');
      return r ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestIgnoreBatteryOptimizations() async {
    try {
      final r = await _channel
          .invokeMethod<bool>('requestIgnoreBatteryOptimizations');
      return r ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openAppSettings() async {
    try {
      final r = await _channel.invokeMethod<bool>('openAppSettings');
      return r ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 启动常驻通知保活服务
  static Future<bool> startKeepAlive() async {
    try {
      final r = await _channel.invokeMethod<bool>('startKeepAlive');
      return r ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> stopKeepAlive() async {
    try {
      final r = await _channel.invokeMethod<bool>('stopKeepAlive');
      return r ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 打开本应用的系统通知设置（悬浮通知/锁屏通知等）
  static Future<bool> openNotificationSettings() async {
    try {
      final r = await _channel.invokeMethod<bool>('openNotificationSettings');
      return r ?? false;
    } catch (_) {
      return false;
    }
  }
}
