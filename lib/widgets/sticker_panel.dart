import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../app_colors.dart';
import '../emoji_store.dart';
import 'avatar.dart' show showToast;
import 'net_image.dart';

/// 表情面板：我的（本地上传）+ 在线（从表情市场下载的图集）
class StickerPanel extends StatefulWidget {
  final ValueChanged<String> onPick;
  final VoidCallback? onOpenMarket;

  const StickerPanel({super.key, required this.onPick, this.onOpenMarket});

  @override
  State<StickerPanel> createState() => _StickerPanelState();
}

class _StickerPanelState extends State<StickerPanel> {
  int _tab = 0;
  int _packIndex = 0;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    EmojiStore.load();
    EmojiStore.version.addListener(_onChange);
  }

  @override
  void dispose() {
    EmojiStore.version.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _addLocal() async {
    if (_uploading) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 85,
    );
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final url = await Api.uploadImage(File(picked.path));
      await EmojiStore.addLocal(url);
      if (mounted) showToast(context, '已添加到我的表情');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _removeLocal(String url) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除表情'),
        content: const Text('从「我的表情」中移除这张表情？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (ok == true) await EmojiStore.removeLocal(url);
  }

  Widget _stickerTile(String url, {VoidCallback? onLongPress}) {
    return GestureDetector(
      onTap: () => widget.onPick(url),
      onLongPress: onLongPress,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: NetImage(
          url: url,
          fit: BoxFit.cover,
          cacheWidth: 240,
        ),
      ),
    );
  }

  Widget _grid(List<String> urls, {bool showAdd = false, bool local = false}) {
    final count = urls.length + (showAdd ? 1 : 0);
    if (count == 0) {
      return Center(
        child: Text(
          local ? '还没有本地表情，点 + 添加' : '还没有在线表情，去表情市场下载',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(10),
      itemCount: count,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemBuilder: (context, i) {
        if (showAdd && i == 0) {
          return GestureDetector(
            onTap: _addLocal,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.placeholder,
                borderRadius: BorderRadius.circular(10),
              ),
              child: _uploading
                  ? const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : const Icon(Icons.add, color: AppColors.textSub),
            ),
          );
        }
        final url = urls[showAdd ? i - 1 : i];
        return _stickerTile(
          url,
          onLongPress: local ? () => _removeLocal(url) : null,
        );
      },
    );
  }

  Widget _onlineTab() {
    final packs = EmojiStore.packs;
    if (packs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('还没有下载在线表情',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: widget.onOpenMarket,
              child: const Text('去表情市场'),
            ),
          ],
        ),
      );
    }
    if (_packIndex >= packs.length) _packIndex = packs.length - 1;
    final pack = packs[_packIndex];
    return Column(
      children: [
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            itemCount: packs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, i) {
              final sel = i == _packIndex;
              return GestureDetector(
                onTap: () => setState(() => _packIndex = i),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: sel ? AppColors.primaryTint : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: sel
                            ? AppColors.primary.withValues(alpha: 0.4)
                            : AppColors.divider),
                  ),
                  child: Text(
                    packs[i].title.isEmpty ? '图集' : packs[i].title,
                    style: TextStyle(
                        fontSize: 12,
                        color: sel ? AppColors.primary : AppColors.textSub),
                  ),
                ),
              );
            },
          ),
        ),
        Expanded(child: _grid(pack.stickers)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 250,
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                const SizedBox(width: 10),
                _tabButton('我的', 0),
                const SizedBox(width: 6),
                _tabButton('在线', 1),
                const Spacer(),
                TextButton.icon(
                  onPressed: widget.onOpenMarket,
                  icon: const Icon(Icons.storefront_outlined, size: 16),
                  label: const Text('表情市场', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0
                ? _grid(EmojiStore.local, showAdd: true, local: true)
                : _onlineTab(),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final sel = _tab == index;
    return GestureDetector(
      onTap: () => setState(() => _tab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: sel ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: sel ? FontWeight.w600 : FontWeight.normal,
            color: sel ? Colors.white : AppColors.textSub,
          ),
        ),
      ),
    );
  }
}
