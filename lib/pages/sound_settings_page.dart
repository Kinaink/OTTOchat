import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../sound_store.dart';

/// 提示音设置（参考网页版：开关 + 选择提示音 + 试听）
class SoundSettingsPage extends StatelessWidget {
  const SoundSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('提示音设置')),
      body: ValueListenableBuilder<int>(
        valueListenable: SoundStore.version,
        builder: (context, _, __) {
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              SwitchListTile(
                title: const Text('新消息提示音'),
                subtitle: Text(
                  SoundStore.enabled ? '有新消息时播放提示音' : '已关闭',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSub),
                ),
                value: SoundStore.enabled,
                onChanged: (v) => SoundStore.setEnabled(v),
              ),
              SwitchListTile(
                title: const Text('震动提醒'),
                subtitle: Text(
                  SoundStore.vibrate ? '收到新消息时震动' : '已关闭',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSub),
                ),
                value: SoundStore.vibrate,
                onChanged: (v) => SoundStore.setVibrate(v),
              ),
              const Divider(height: 1, indent: 16),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Text('选择提示音',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textSub)),
              ),
              for (final s in kSoundItems)
                ListTile(
                  dense: true,
                  leading: Icon(
                    SoundStore.selectedAsset == s.asset
                        ? Icons.check_circle
                        : Icons.circle_outlined,
                    color: SoundStore.selectedAsset == s.asset
                        ? AppColors.primary
                        : AppColors.greyAction,
                    size: 20,
                  ),
                  title: Text(s.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: SoundStore.selectedAsset == s.asset
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: SoundStore.selectedAsset == s.asset
                            ? AppColors.primary
                            : AppColors.textMain,
                      )),
                  trailing: IconButton(
                    tooltip: '试听',
                    icon: const Icon(Icons.volume_up_outlined,
                        color: AppColors.greyAction, size: 20),
                    onPressed: () => SoundStore.preview(s.asset),
                  ),
                  onTap: () {
                    SoundStore.setSelection(s.asset);
                    SoundStore.preview(s.asset);
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}
