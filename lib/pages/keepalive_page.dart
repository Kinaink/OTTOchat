import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../keepalive.dart';

/// 后台保活设置引导
class KeepAlivePage extends StatefulWidget {
  const KeepAlivePage({super.key});

  @override
  State<KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<KeepAlivePage>
    with WidgetsBindingObserver {
  bool _ignoring = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final v = await KeepAliveHelper.isIgnoringBatteryOptimizations();
    if (!mounted) return;
    setState(() {
      _ignoring = v;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('后台保活')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  _ignoring
                      ? Icons.verified_user_outlined
                      : Icons.battery_alert_outlined,
                  color: _ignoring ? AppColors.primary : AppColors.greyAction,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _loading
                        ? '正在检测…'
                        : (_ignoring ? '已加入电池无限制白名单' : '尚未设置电池无限制'),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: AppColors.greyAction),
                  onPressed: _refresh,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('如何让消息更及时',
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600)),
                SizedBox(height: 10),
                Text('1. 将本应用的电池策略设为「无限制」，避免系统在后台冻结网络。',
                    style: TextStyle(
                        fontSize: 13, height: 1.6, color: AppColors.textMain)),
                Text('2. 在系统设置里允许本应用「自启动」「后台运行」。',
                    style: TextStyle(
                        fontSize: 13, height: 1.6, color: AppColors.textMain)),
                Text('3. 允许通知，并开启「悬浮通知」「锁屏通知」，这样新消息才能弹出顶部横幅。',
                    style: TextStyle(
                        fontSize: 13, height: 1.6, color: AppColors.textMain)),
                Text('4. 应用启动后会自动开启常驻通知「OTTOchat 正在后台接收消息」，可在通知栏点「停止」结束。',
                    style: TextStyle(
                        fontSize: 13, height: 1.6, color: AppColors.textMain)),
                SizedBox(height: 8),
                Text('说明：应用会保持每 2 秒检查一次新消息，及时性优先；如耗电偏高可在系统里自行调整电池策略。',
                    style:
                        TextStyle(fontSize: 12, height: 1.5, color: AppColors.textSub)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 46,
            child: FilledButton(
              onPressed: _ignoring
                  ? null
                  : () async {
                      await KeepAliveHelper.requestIgnoreBatteryOptimizations();
                      await Future.delayed(const Duration(milliseconds: 600));
                      if (mounted) _refresh();
                    },
              child: Text(_ignoring ? '已设置' : '去设置电池无限制'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 46,
            child: OutlinedButton(
              onPressed: () async {
                await KeepAliveHelper.openAppSettings();
              },
              child: const Text('打开应用设置（自启动/后台运行）'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 46,
            child: OutlinedButton(
              onPressed: () async {
                await KeepAliveHelper.openNotificationSettings();
              },
              child: const Text('打开系统通知设置（开启悬浮通知）'),
            ),
          ),
        ],
      ),
    );
  }
}
