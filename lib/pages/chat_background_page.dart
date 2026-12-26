import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../app_colors.dart';
import '../chat_background_store.dart';

/// 聊天背景设置：纯色 / 本地图片
class ChatBackgroundPage extends StatefulWidget {
  final int uid;

  const ChatBackgroundPage({super.key, required this.uid});

  @override
  State<ChatBackgroundPage> createState() => _ChatBackgroundPageState();
}

class _ChatBackgroundPageState extends State<ChatBackgroundPage> {
  bool _picking = false;

  Future<void> _pickImage() async {
    if (_picking) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 90,
    );
    if (picked == null) return;
    setState(() => _picking = true);
    try {
      final dir = await getApplicationDocumentsDirectory();
      final target = File(
          '${dir.path}/chat_bg_${widget.uid}_${DateTime.now().millisecondsSinceEpoch}.img');
      await File(picked.path).copy(target.path);
      await ChatBackgroundStore.setImage(widget.uid, target.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('设置失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('聊天背景')),
      body: ValueListenableBuilder<int>(
        valueListenable: ChatBackgroundStore.version,
        builder: (context, _, __) {
          final deco = ChatBackgroundStore.decoration(widget.uid);
          final bg = ChatBackgroundStore.get(widget.uid);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 200,
                  width: double.infinity,
                  decoration: deco ??
                      const BoxDecoration(color: AppColors.bg),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text('消息气泡预览',
                          style: TextStyle(fontSize: 13)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text('纯色背景',
                  style:
                      TextStyle(fontSize: 13, color: AppColors.textSub)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final c in kChatBgColors)
                    GestureDetector(
                      onTap: () => ChatBackgroundStore.setColor(widget.uid, c),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: bg.type == 'color' && bg.colorValue == c
                                ? AppColors.primary
                                : const Color(0xFFE0E0E0),
                            width:
                                bg.type == 'color' && bg.colorValue == c
                                    ? 2.5
                                    : 1,
                          ),
                        ),
                        child: (bg.type == 'color' && bg.colorValue == c)
                            ? const Icon(Icons.check,
                                size: 18, color: AppColors.primary)
                            : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _picking ? null : _pickImage,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(_picking ? '处理中…' : '从相册选择图片'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: () => ChatBackgroundStore.setNone(widget.uid),
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('恢复默认背景'),
                ),
              ),
              const SizedBox(height: 12),
              const Text('背景仅对当前这个聊天生效，保存在本机，不会影响其他聊天，也不会上传。',
                  style:
                      TextStyle(fontSize: 12, color: AppColors.textSub)),
            ],
          );
        },
      ),
    );
  }
}
