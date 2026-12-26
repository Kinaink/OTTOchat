import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'local_prefs.dart';

class SoundItem {
  final String asset;
  final String name;

  const SoundItem(this.asset, this.name);
}

/// 提示音列表（来自网页版 assets/wav/manifest.json）
const List<SoundItem> kSoundItems = [
  SoundItem('assets/wav/dudu.wav', '嘟嘟嘟（默认）'),
  SoundItem('assets/wav/bing.wav', '冰'),
  SoundItem('assets/wav/fengming.wav', '凤鸣'),
  SoundItem('assets/wav/yi.wav', '咦'),
  SoundItem('assets/wav/wao.wav', '哇袄'),
  SoundItem('assets/wav/ai.wav', '哎'),
  SoundItem('assets/wav/a.wav', '啊'),
  SoundItem('assets/wav/aha.wav', '啊哈'),
  SoundItem('assets/wav/weiwei.wav', '喂喂喂'),
  SoundItem('assets/wav/bao.wav', '爆'),
];

class SoundStore {
  static bool enabled = true;
  static bool vibrate = true;
  static String selectedAsset = 'assets/wav/dudu.wav';
  static final ValueNotifier<int> version = ValueNotifier<int>(0);
  static final AudioPlayer _player = AudioPlayer();

  static Future<void> load() async {
    try {
      final e = await LocalPrefs.get('sound_enabled');
      if (e is bool) enabled = e;
      final v = await LocalPrefs.get('sound_vibrate');
      if (v is bool) vibrate = v;
      final sel = await LocalPrefs.get('sound_selection');
      if (sel is String && kSoundItems.any((s) => s.asset == sel)) {
        selectedAsset = sel;
      }
    } catch (_) {}
    notify();
  }

  static void notify() => version.value++;

  static Future<void> setEnabled(bool v) async {
    enabled = v;
    await LocalPrefs.set('sound_enabled', v);
    notify();
  }

  static Future<void> setVibrate(bool v) async {
    vibrate = v;
    await LocalPrefs.set('sound_vibrate', v);
    notify();
  }

  static Future<void> setSelection(String asset) async {
    selectedAsset = asset;
    await LocalPrefs.set('sound_selection', asset);
    notify();
  }

  /// 试听指定音效
  static Future<void> preview(String asset) async {
    try {
      final path = asset.replaceFirst('assets/', '');
      await _player.stop();
      await _player.play(AssetSource(path));
    } catch (_) {}
  }

  /// 新消息提示音
  static Future<void> play() async {
    if (!enabled) return;
    await preview(selectedAsset);
  }
}
