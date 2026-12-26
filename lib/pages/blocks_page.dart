import 'package:flutter/material.dart';

import '../api.dart';
import '../chat_block_store.dart';
import '../session.dart';
import '../widgets/avatar.dart';

/// 聊天室黑名单（可解除拉黑）
class BlocksPage extends StatefulWidget {
  const BlocksPage({super.key});

  @override
  State<BlocksPage> createState() => _BlocksPageState();
}

class _BlocksPageState extends State<BlocksPage> {
  final List<Map<String, dynamic>> _list = [];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final res = await Api.chatExchange(session.token);
      final d = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      final token = '${d['chat_token'] ?? ''}';
      final list = await Api.chatBlocks(token);
      ChatBlockStore.applyList(list);
      if (!mounted) return d;
      setState(() {
        _list
          ..clear()
          ..addAll(list);
        _loading = false;
      });
      return d;
    } catch (e) {
      if (!mounted) return {};
      setState(() {
        _error = '$e';
        _loading = false;
      });
      return {};
    }
  }

  Future<void> _unblock(Map<String, dynamic> b) async {
    final uid = int.tryParse('${b['uid'] ?? 0}') ?? 0;
    if (uid <= 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('解除拉黑'),
        content: Text('确定解除对 UID $uid 的拉黑吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('解除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res = await Api.chatExchange(session.token);
      final d = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      final token = '${d['chat_token'] ?? ''}';
      await ChatBlockStore.unblock(token, uid);
      if (!mounted) return;
      setState(() => _list.removeWhere((e) => '${e['uid']}' == '$uid'));
      showToast(context, '已解除拉黑');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('聊天室黑名单'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '刷新',
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error.isNotEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error, style: const TextStyle(color: Colors.grey)),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _load,
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : _list.isEmpty
                  ? const EmptyView('黑名单是空的')
                  : ListView.separated(
                      itemCount: _list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final b = _list[i];
                        final uid = int.tryParse('${b['uid'] ?? 0}') ?? 0;
                        final name = '${b['username'] ?? b['user_name'] ?? ''}';
                        final avatar = '${b['avatar_url'] ?? ''}';
                        return ListTile(
                          leading: Avatar(
                            url: avatar,
                            name: name,
                            uid: uid,
                            size: 40,
                          ),
                          title: Text(
                            name.isEmpty ? 'UID $uid' : name,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                          subtitle: Text('UID $uid',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade500)),
                          trailing: OutlinedButton(
                            onPressed: () => _unblock(b),
                            child: const Text('解除'),
                          ),
                        );
                      },
                    ),
    );
  }
}
