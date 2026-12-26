import 'package:flutter/foundation.dart';

/// 当前底部页面索引（0 消息 / 1 动态 / 2 我的）
class HomeTab {
  static final ValueNotifier<int> index = ValueNotifier<int>(0);
}

/// App 是否在前台（前台时不再弹系统通知，避免刚打开又弹一遍）
class AppState {
  static bool foreground = true;
}
