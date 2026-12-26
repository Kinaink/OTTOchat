import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'local_prefs.dart';

class ChatBackground {
  String type; // none / color / image
  int colorValue;
  String imagePath;

  ChatBackground({
    this.type = 'none',
    this.colorValue = 0xFFF6F7F9,
    this.imagePath = '',
  });

  Map<String, dynamic> toJson() => {
        'type': type,
        'color': colorValue,
        'image': imagePath,
      };

  static ChatBackground fromJson(Map m) => ChatBackground(
        type: '${m['type'] ?? 'none'}',
        colorValue: (m['color'] is int) ? m['color'] as int : 0xFFF6F7F9,
        imagePath: '${m['image'] ?? ''}',
      );
}

/// 聊天背景设置（按会话 UID 单独保存，互不影响）
class ChatBackgroundStore {
  static final Map<int, ChatBackground> _map = {};
  static bool _loaded = false;
  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static Future<void> load() async {
    if (_loaded) return;
    try {
      final raw = await LocalPrefs.get('chat_bgs');
      if (raw is Map) {
        _map.clear();
        raw.forEach((k, v) {
          final uid = int.tryParse('$k');
          if (uid != null && v is Map) {
            _map[uid] = ChatBackground.fromJson(v);
          }
        });
      }
    } catch (_) {}
    _loaded = true;
    version.value++;
  }

  static Future<void> _save() async {
    await LocalPrefs.set(
      'chat_bgs',
      _map.map((k, v) => MapEntry('$k', v.toJson())),
    );
    version.value++;
  }

  static ChatBackground get(int uid) => _map[uid] ?? ChatBackground();

  static Future<void> setNone(int uid) async {
    _map.remove(uid);
    await _save();
  }

  static Future<void> setColor(int uid, int color) async {
    _map[uid] = ChatBackground(type: 'color', colorValue: color);
    await _save();
  }

  static Future<void> setImage(int uid, String path) async {
    _map[uid] = ChatBackground(type: 'image', imagePath: path);
    await _save();
  }

  static Decoration? decoration(int uid) {
    final bg = _map[uid];
    if (bg == null) return null;
    if (bg.type == 'color') {
      return BoxDecoration(color: Color(bg.colorValue));
    }
    if (bg.type == 'image' && bg.imagePath.isNotEmpty) {
      final f = File(bg.imagePath);
      if (f.existsSync()) {
        return BoxDecoration(
          image: DecorationImage(
            image: FileImage(f),
            fit: BoxFit.cover,
            colorFilter: ColorFilter.mode(
              Colors.white.withValues(alpha: 0.25),
              BlendMode.lighten,
            ),
          ),
        );
      }
    }
    return null;
  }
}

/// 可选纯色背景
const List<int> kChatBgColors = [
  0xFFF6F7F9,
  0xFFEAF2FF,
  0xFFE8F5E9,
  0xFFFFF8E1,
  0xFFFCE4EC,
  0xFFEDE7F6,
  0xFFE0F7FA,
  0xFFFFFFFF,
];
