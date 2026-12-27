import 'dart:io';

import 'package:flutter/material.dart';
import '../image_source.dart';

import '../api.dart';
import '../avatar_store.dart';
import '../app_colors.dart';
import '../emoji_api.dart';
import '../emoji_store.dart';
import '../widgets/avatar.dart';
import 'image_preview_page.dart';
import '../widgets/net_image.dart';

/// 表情市场：在线表情图集（下载到本地「在线表情」）+ 我的发布管理
class EmojiMarketPage extends StatefulWidget {
  const EmojiMarketPage({super.key});

  @override
  State<EmojiMarketPage> createState() => _EmojiMarketPageState();
}

class _EmojiMarketPageState extends State<EmojiMarketPage> {
  int _tab = 0; // 0 市场 / 1 我的发布
  bool _loading = true;
  String _error = '';
  String _query = '';
  List<Map<String, dynamic>> _market = [];
  List<Map<String, dynamic>> _mine = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    EmojiStore.load();
    EmojiStore.version.addListener(_onEmojiChanged);
    _load();
  }

  @override
  void dispose() {
    EmojiStore.version.removeListener(_onEmojiChanged);
    super.dispose();
  }

  void _onEmojiChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    if (mounted) setState(() {
      _loading = _tab == 0 ? _market.isEmpty : _mine.isEmpty;
      _error = '';
    });
    try {
      if (_tab == 0) {
        final list = await EmojiApi.list(q: _query);
        if (mounted) setState(() => _market = list);
      } else {
        final list = await EmojiApi.mine();
        if (mounted) setState(() => _mine = list);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download(Map<String, dynamic> item) async {
    final id = int.tryParse('${item['id'] ?? 0}') ?? 0;
    if (id <= 0 || _busy) return;
    if (EmojiStore.hasPack(id)) {
      await EmojiStore.removePack(id);
      if (mounted) showToast(context, '已从在线表情移除');
      return;
    }
    setState(() => _busy = true);
    try {
      final pack = await EmojiApi.get(id);
      if (pack.stickers.isEmpty) {
        if (mounted) showToast(context, '该图集暂无表情');
      } else {
        await EmojiStore.addPack(pack);
        if (mounted) showToast(context, '已下载到在线表情');
      }
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePublish(Map<String, dynamic> item) async {
    final id = int.tryParse('${item['id'] ?? 0}') ?? 0;
    if (id <= 0) return;
    final published = '${item['published'] ?? 1}' == '1';
    try {
      await EmojiApi.update(id: id, published: !published);
      if (mounted) {
        showToast(context, published ? '已下架' : '已发布');
        _load();
      }
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final id = int.tryParse('${item['id'] ?? 0}') ?? 0;
    if (id <= 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除图集'),
        content: const Text('删除后其他人将无法再下载，确定删除？'),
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
    if (ok != true) return;
    try {
      await EmojiApi.delete(id);
      await EmojiStore.removePack(id);
      if (mounted) {
        showToast(context, '已删除');
        _load();
      }
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _EmojiPackEditPage(item: item),
      ),
    );
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('表情市场'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: _tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add),
              label: const Text('发布图集'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                _chip('市场', 0),
                const SizedBox(width: 8),
                _chip('我的发布', 1),
              ],
            ),
          ),
          if (_tab == 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
              child: TextField(
                onChanged: (v) => _query = v,
                onSubmitted: (_) => _load(),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '搜索表情图集',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 18),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    onPressed: _load,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: AppColors.divider),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: AppColors.divider),
                  ),
                ),
              ),
            ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _chip(String label, int index) {
    final sel = _tab == index;
    return GestureDetector(
      onTap: () {
        if (_tab == index) return;
        setState(() => _tab = index);
        _load();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: sel ? AppColors.primary : AppColors.primaryTint,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: sel ? Colors.white : AppColors.primary,
            fontWeight: sel ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(_error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey)),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: const Text('重试')),
          ],
        ),
      );
    }
    final list = _tab == 0 ? _market : _mine;
    if (list.isEmpty) {
      return Center(
        child: Text(
          _tab == 0 ? '还没有人发布表情图集' : '你还没有发布过图集',
          style: const TextStyle(color: Colors.grey, fontSize: 13),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 90),
        itemCount: list.length,
        separatorBuilder: (_, __) =>
            const Divider(height: 1, indent: 16, color: AppColors.divider),
        itemBuilder: (context, i) => _tab == 0
            ? _marketTile(list[i])
            : _mineTile(list[i]),
      ),
    );
  }

  String _coverOf(Map<String, dynamic> item) {
    final cover = '${item['cover'] ?? ''}'.trim();
    if (cover.isNotEmpty) return cover;
    final stickers = item['stickers'];
    if (stickers is List && stickers.isNotEmpty) {
      final first = stickers.first;
      if (first is Map) return '${first['url'] ?? ''}';
      return '$first';
    }
    return '';
  }

  Widget _cover(String url) {
    if (url.isEmpty) {
      return Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: AppColors.placeholder,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.emoji_emotions_outlined,
            color: AppColors.textSub),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: NetImage(url: url, width: 58, height: 58, cacheWidth: 180),
    );
  }

  Widget _marketTile(Map<String, dynamic> item) {
    final id = int.tryParse('${item['id'] ?? 0}') ?? 0;
    final title = '${item['title'] ?? '未命名'}';
    final desc = '${item['description'] ?? ''}';
    final author = '${item['author_name'] ?? ''}'.isNotEmpty
        ? '${item['author_name']}'
        : 'UID ${item['uid'] ?? '?'}';
    final count = item['stickers_count'] ?? item['count'] ?? 0;
    final downloaded = EmojiStore.hasPack(id);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openDetail(item),
      child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        children: [
          _cover(_coverOf(item)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                if (desc.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(desc,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSub)),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text('$count 张 · $author',
                      style: TextStyle(
                          fontSize: 11, color: Colors.grey.shade500)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          downloaded
              ? OutlinedButton(
                  onPressed: _busy ? null : () => _download(item),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(64, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    side: const BorderSide(color: AppColors.divider),
                  ),
                  child: const Text('已下载',
                      style: TextStyle(
                          fontSize: 12, color: AppColors.textSub)),
                )
              : FilledButton(
                  onPressed: _busy ? null : () => _download(item),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(64, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('下载', style: TextStyle(fontSize: 12)),
                ),
        ],
      ),
      ),
    );
  }

  Future<void> _openDetail(Map<String, dynamic> item) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EmojiPackDetailPage(item: item),
      ),
    );
  }

  Widget _mineTile(Map<String, dynamic> item) {
    final published = '${item['published'] ?? 1}' == '1';
    final title = '${item['title'] ?? '未命名'}';
    final count = item['stickers_count'] ?? item['count'] ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      child: Row(
        children: [
          _cover(_coverOf(item)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '$count 张 · ${published ? '已发布' : '草稿（未公开）'}',
                    style: TextStyle(
                        fontSize: 11,
                        color: published
                            ? AppColors.primary
                            : Colors.orange.shade600),
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'edit') _edit(item);
              if (v == 'publish') _togglePublish(item);
              if (v == 'delete') _delete(item);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('编辑')),
              PopupMenuItem(
                  value: 'publish',
                  child: Text(published ? '下架' : '发布')),
              const PopupMenuItem(
                  value: 'delete',
                  child: Text('删除', style: TextStyle(color: Colors.redAccent))),
            ],
          ),
        ],
      ),
    );
  }
}

/// 发布 / 编辑图集
class _EmojiPackEditPage extends StatefulWidget {
  final Map<String, dynamic>? item;

  const _EmojiPackEditPage({this.item});

  @override
  State<_EmojiPackEditPage> createState() => _EmojiPackEditPageState();
}

class _EmojiPackEditPageState extends State<_EmojiPackEditPage> {
  late final TextEditingController _title;
  late final TextEditingController _desc;
  final List<String> _stickers = [];
  bool _published = true;
  bool _saving = false;
  bool _uploading = false;
  int _uploadDone = 0;
  int _uploadTotal = 0;

  bool get _editing => widget.item != null;
  int get _id => int.tryParse('${widget.item?['id'] ?? 0}') ?? 0;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _title = TextEditingController(text: '${item?['title'] ?? ''}');
    _desc =
        TextEditingController(text: '${item?['description'] ?? ''}');
    _published = '${item?['published'] ?? 1}' == '1';
    final stickers = item?['stickers'];
    if (stickers is List) {
      for (final e in stickers) {
        if (e is Map) {
          final u = '${e['url'] ?? ''}'.trim();
          if (u.isNotEmpty) _stickers.add(u);
        } else {
          final u = '$e'.trim();
          if (u.isNotEmpty) _stickers.add(u);
        }
      }
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_uploading) return;
    final picked = await pickImagePaths(multiple: true);
    if (picked.isEmpty) return;
    setState(() {
      _uploading = true;
      _uploadDone = 0;
      _uploadTotal = picked.length;
    });
    try {
      for (final f in picked) {
        try {
          final url = await Api.uploadImage(File(f));
          if (!_stickers.contains(url)) _stickers.add(url);
        } catch (_) {}
        if (mounted) setState(() => _uploadDone++);
      }
      if (mounted) {
        final failed = _uploadTotal - _uploadDone;
        showToast(context, '已上传 ${_uploadDone - failed} 张');
      }
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
          _uploadDone = 0;
          _uploadTotal = 0;
        });
      }
    }
  }

  Future<void> _addFromLocal() async {
    await EmojiStore.load();
    final local = EmojiStore.local;
    if (!mounted) return;
    if (local.isEmpty) {
      showToast(context, '本地表情为空，先在聊天表情面板添加');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: 300,
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: local.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemBuilder: (context, i) {
              final url = local[i];
              final added = _stickers.contains(url);
              return GestureDetector(
                onTap: () {
                  if (!added) {
                    setState(() => _stickers.add(url));
                  }
                  Navigator.pop(ctx);
                },
                child: Opacity(
                  opacity: added ? 0.4 : 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: NetImage(url: url, cacheWidth: 240),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _title.text.trim();
    if (title.isEmpty) {
      showToast(context, '请填写图集标题');
      return;
    }
    if (_stickers.isEmpty) {
      showToast(context, '请至少添加一张表情图片');
      return;
    }
    setState(() => _saving = true);
    try {
      if (_editing) {
        await EmojiApi.update(
          id: _id,
          title: title,
          desc: _desc.text.trim(),
          stickers: List.of(_stickers),
          published: _published,
        );
      } else {
        await EmojiApi.create(
          title: title,
          desc: _desc.text.trim(),
          stickers: List.of(_stickers),
          published: _published,
        );
      }
      if (!mounted) return;
      showToast(context, _editing ? '已保存' : '图集已发布');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(_editing ? '编辑图集' : '发布图集'),
        actions: [
          TextButton(
            onPressed: _saving || _uploading ? null : _save,
            child: Text(_saving ? '保存中…' : '保存'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          TextField(
            controller: _title,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: '图集标题',
              hintText: '比如：猫猫表情包',
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _desc,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: '描述（可空）',
              hintText: '简单介绍一下这个图集',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('表情图片',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              Text('${_stickers.length} 张',
                  style:
                      const TextStyle(fontSize: 12, color: AppColors.textSub)),
              const Spacer(),
              if (_uploading)
                Text('上传中 $_uploadDone/$_uploadTotal',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _stickers.length +
                (_uploading ? 1 : 0) +
                (_uploading ? 0 : 2),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemBuilder: (context, i) {
              final addCount = _uploading ? 1 : 2;
              if (i >= _stickers.length) {
                final ai = i - _stickers.length;
                if (ai == 0 && _uploading) {
                  return Container(
                    decoration: BoxDecoration(
                      color: AppColors.placeholder,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final addIndex = _uploading ? ai : ai;
                if (addIndex == addCount - 1) {
                  return _addTile('从本地表情', Icons.emoji_emotions_outlined,
                      _addFromLocal);
                }
                return _addTile('上传图片', Icons.add_photo_alternate_outlined,
                    _pickImages);
              }
              final url = _stickers[i];
              return Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: NetImage(url: url, cacheWidth: 240),
                    ),
                  ),
                  Positioned(
                    right: 2,
                    top: 2,
                    child: GestureDetector(
                      onTap: () => setState(() => _stickers.removeAt(i)),
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(2),
                        child: const Icon(Icons.close,
                            size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('发布到表情市场'),
            subtitle: Text(
              _published ? '其他人可以在表情市场看到并下载' : '仅自己可见（草稿）',
              style: const TextStyle(fontSize: 12, color: AppColors.textSub),
            ),
            value: _published,
            onChanged: (v) => setState(() => _published = v),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _saving || _uploading ? null : _save,
            child: Text(_saving ? '保存中…' : (_editing ? '保存修改' : '发布')),
          ),
        ],
      ),
    );
  }

  Widget _addTile(String label, IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.primaryTint,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppColors.primary, size: 22),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(
                    fontSize: 10, color: AppColors.primary)),
          ],
        ),
      ),
    );
  }
}

/// 图集详情：查看包含的表情、发布者头像与名称，可下载/移除
class EmojiPackDetailPage extends StatefulWidget {
  final Map<String, dynamic> item;

  const EmojiPackDetailPage({super.key, required this.item});

  @override
  State<EmojiPackDetailPage> createState() => _EmojiPackDetailPageState();
}

class _EmojiPackDetailPageState extends State<EmojiPackDetailPage> {
  bool _loading = true;
  String _error = '';
  EmojiPack? _pack;
  String _resolvedName = '';

  int get _id => int.tryParse('${widget.item['id'] ?? 0}') ?? 0;

  @override
  void initState() {
    super.initState();
    EmojiStore.load();
    EmojiStore.version.addListener(_onStore);
    _load();
  }

  @override
  void dispose() {
    EmojiStore.version.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    if (mounted) setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final pack = await EmojiApi.get(_id);
      // 旧图集可能没存作者昵称：向用户接口查一次
      var resolved = '';
      if (pack.authorName.isEmpty && pack.authorUid > 0) {
        final info = await AvatarStore.fetch(pack.authorUid);
        resolved = info?.username ?? '';
      }
      if (mounted) {
        setState(() {
          _pack = pack;
          _resolvedName = resolved;
        });
      }
    } catch (e) {
      if (!mounted) return;
      // 兜底：市场列表里已带部分信息，仍然显示发布者与封面
      final stickers = widget.item['stickers'];
      if (stickers is List && stickers.isNotEmpty) {
        final list = <String>[];
        for (final s in stickers) {
          final u = s is Map ? '${s['url'] ?? ''}' : '$s';
          if (u.trim().isNotEmpty) list.add(u.trim());
        }
        setState(() {
          _pack = EmojiPack(
            id: _id,
            title: '${widget.item['title'] ?? ''}',
            desc: '${widget.item['description'] ?? ''}',
            authorUid: int.tryParse('${widget.item['uid'] ?? 0}') ?? 0,
            authorName: '${widget.item['author_name'] ?? ''}',
            stickers: list,
            updatedAt: '${widget.item['updated_at'] ?? ''}',
          );
          _error = '';
        });
      } else {
        setState(() => _error = '$e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _authorName() {
    final pack = _pack;
    final fromPack = pack?.authorName ?? '';
    if (fromPack.isNotEmpty) return fromPack;
    final fromItem = '${widget.item['author_name'] ?? ''}'.trim();
    if (fromItem.isNotEmpty) return fromItem;
    if (_resolvedName.isNotEmpty) return _resolvedName;
    final uid = pack?.authorUid ?? int.tryParse('${widget.item['uid'] ?? 0}') ?? 0;
    return uid > 0 ? 'UID $uid' : '未知用户';
  }

  int _authorUid() {
    return _pack?.authorUid ??
        int.tryParse('${widget.item['uid'] ?? 0}') ??
        0;
  }

  String _timeText() {
    final raw = '${_pack?.updatedAt ?? widget.item['updated_at'] ?? ''}'.trim();
    final ts = int.tryParse(raw);
    if (ts == null) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(
      ts > 1000000000000 ? ts : ts * 1000,
    );
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _download() async {
    final pack = _pack;
    if (pack == null || _id <= 0) return;
    if (EmojiStore.hasPack(_id)) {
      await EmojiStore.removePack(_id);
      if (mounted) showToast(context, '已从在线表情移除');
      return;
    }
    if (pack.stickers.isEmpty) {
      showToast(context, '该图集暂无表情');
      return;
    }
    await EmojiStore.addPack(pack);
    if (mounted) showToast(context, '已下载到在线表情');
  }

  @override
  Widget build(BuildContext context) {
    final pack = _pack;
    final author = _authorName();
    final uid = _authorUid();
    final stickers = pack?.stickers ?? const <String>[];
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('图集详情')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error.isNotEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(_error,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.grey)),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                          onPressed: _load, child: const Text('重试')),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
                  children: [
                    Row(
                      children: [
                        Avatar(
                          url: '',
                          name: author,
                          uid: uid,
                          size: 42,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(author,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text('发布者 · UID $uid',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSub)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(pack?.title.isNotEmpty == true
                            ? pack!.title
                            : '${widget.item['title'] ?? '未命名'}',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    if ((pack?.desc ?? '').isNotEmpty)
                      Text(pack!.desc,
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.textSub)),
                    const SizedBox(height: 8),
                    Text(
                      [
                        '${stickers.length} 张表情',
                        if (_timeText().isNotEmpty) '更新于 ${_timeText()}',
                      ].join(' · '),
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey.shade500),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: EmojiStore.hasPack(_id)
                              ? OutlinedButton.icon(
                                  onPressed: _download,
                                  icon: const Icon(Icons.check, size: 18),
                                  label: const Text('已下载（点击移除）'),
                                )
                              : FilledButton.icon(
                                  onPressed: stickers.isEmpty
                                      ? null
                                      : _download,
                                  icon: const Icon(
                                      Icons.download_outlined,
                                      size: 18),
                                  label: const Text('下载到在线表情'),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (stickers.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Text('该图集还没有表情图片',
                              style: TextStyle(
                                  fontSize: 13, color: Colors.grey)),
                        ),
                      )
                    else
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: stickers.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                        itemBuilder: (context, i) {
                          final url = stickers[i];
                          return GestureDetector(
                            onTap: () => openImageGallery(context, stickers,
                                initialIndex: i),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: NetImage(
                                url: url,
                                cacheWidth: 240,
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
    );
  }
}
