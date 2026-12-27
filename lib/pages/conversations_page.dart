import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../app_colors.dart';
import '../home_tab.dart';
import '../local_prefs.dart';
import '../remark_store.dart';
import '../models.dart';
import '../notification_service.dart';
import '../session.dart';
import '../unread_store.dart';
import '../widgets/avatar.dart';
import '../widgets/top_toast.dart';
import 'chat_page.dart';
import 'chatroom_page.dart';
import 'conversation_search_page.dart';

class ConversationsPage extends StatefulWidget {
  const ConversationsPage({super.key});

  @override
  State<ConversationsPage> createState() => _ConversationsPageState();
}

class _ConversationsPageState extends State<ConversationsPage>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final List<Conversation> _items = [];
  List<int> _pins = [];
  bool _loading = true;
  bool _loadingMore = false;
  int _prefetchOffset = 0;
  bool _prefetching = false;
  bool _prefetchHasMore = true;
  String _error = '';
  final _scroll = ScrollController();
  Timer? _pollTimer;
  bool _polling = false;

  @override
  void initState() {
    super.initState();
    RemarkStore.load();
    RemarkStore.version.addListener(_onRemarkChanged);
    UnreadStore.read.addListener(_onReadSignal);
    HomeTab.index.addListener(_onTabChanged);
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _startPolling(const Duration(seconds: 2));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 回到前台立刻刷新一次，避免等待下一次定时
      _silentPoll();
      _startPolling(const Duration(seconds: 2));
    }
  }

  void _startPolling(Duration d) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(d, (_) {
      _silentPoll();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HomeTab.index.removeListener(_onTabChanged);
    UnreadStore.read.removeListener(_onReadSignal);
    RemarkStore.version.removeListener(_onRemarkChanged);
    _pollTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// 静默轮询：每 2 秒拉最新会话列表，更新未读/最后消息
  Future<void> _silentPoll() async {
    if (_loading || _loadingMore || _polling) return;
    _polling = true;
    try {
      final res = await Api.conversations(offset: 0, num: 12);
      final data = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      final list = ((data['user_list'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Conversation.fromJson)
          .toList();
      if (!mounted) return;
      var changed = false;
      String newTitle = '';
      String newBody = '';
      int newUid = 0;
      String newAvatar = '';
      for (final c in list) {
        if (c.avatarUrl.isNotEmpty) AppNotifications.prefetchAvatar(c.avatarUrl);
        final idx = _items.indexWhere((e) => e.uid == c.uid);
        if (idx >= 0) {
          final old = _items[idx];
          // 完整比较（签名链接会过期）：轮询拿到新链接也要保存，头像才能自动恢复
          final sameAvatar = old.avatarUrl == c.avatarUrl;
          if (old.lastMessage != c.lastMessage ||
              old.lastTime != c.lastTime ||
              old.unread != c.unread ||
              old.username != c.username ||
              !sameAvatar) {
            _items[idx] = c;
            changed = true;
          }
          if (c.unread > old.unread) {
            newTitle = _convName(c);
            newBody = c.lastMessage;
            newUid = c.uid;
            newAvatar = c.avatarUrl;
          }
        } else {
          _items.insert(0, c);
          changed = true;
          if (c.unread > 0) {
            newTitle = _convName(c);
            newBody = c.lastMessage;
            newUid = c.uid;
            newAvatar = c.avatarUrl;
          }
        }
      }
      final totalUnread = _items.fold<int>(0, (a, b) => a + b.unread);
      if (newUid > 0) {
        UnreadStore.update(totalUnread,
            title: newTitle, body: newBody, uid: newUid, avatar: newAvatar);
      } else {
        UnreadStore.setTotal(totalUnread);
      }
      if (changed) _setStateIfVisible();
      // 后台静默预加载下一组 12 个（不用滑到底，置顶会话也能及时出现）
      _prefetchMore();
    } catch (_) {
    } finally {
      _polling = false;
    }
  }

  /// 置顶会话可能在第 2 页以后：后台连续取几组直到拿到置顶会话
  Future<void> _ensurePinsLoaded() async {
    var guard = 0;
    while (guard < 12) {
      final missing = _pins.any((u) => !_items.any((e) => e.uid == u));
      if (!missing || !_prefetchHasMore) break;
      await _prefetchMore();
      guard++;
    }
  }

  /// 后台静默预加载下一组 12 个会话
  Future<void> _prefetchMore() async {
    if (_prefetching || !_prefetchHasMore) return;
    _prefetching = true;
    try {
      final res =
          await Api.conversations(offset: _prefetchOffset, num: 12);
      final data = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      final list = ((data['user_list'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Conversation.fromJson)
          .toList();
      if (!mounted) return;
      var changed = false;
      for (final c in list) {
        if (!_items.any((e) => e.uid == c.uid)) {
          _items.add(c);
          changed = true;
        }
      }
      _prefetchOffset += list.length;
      _prefetchHasMore = list.length >= 12;
      if (changed) {
        final totalUnread = _items.fold<int>(0, (a, b) => a + b.unread);
        UnreadStore.setTotal(totalUnread);
        _setStateIfVisible();
      }
    } catch (_) {
    } finally {
      _prefetching = false;
    }
  }

  Future<void> _newChat() async {
    final ctrl = TextEditingController();
    final uid = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('发起聊天'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(labelText: '对方 UID'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('开始'),
          ),
        ],
      ),
    );
    if (uid == null || uid.isEmpty || !mounted) return;
    final n = int.tryParse(uid);
    if (n == null || n <= 0) {
      showToast(context, 'UID 无效');
      return;
    }
    if (n == session.uid) {
      showToast(context, '不能和自己聊天');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatPage(
        friendUid: n,
        friendName: 'UID $n',
        friendAvatar: '',
      ),
    ));
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      _pins = await LocalPrefs.pinnedUids(session.uid);
      final res = await Api.conversations(offset: 0, num: 12);
      final data = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      final list = (data['user_list'] as List?) ?? const [];
      final convs = list
          .whereType<Map<String, dynamic>>()
          .map(Conversation.fromJson)
          .toList();
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(convs);
        _loading = false;
      });
      _prefetchOffset = convs.length;
      _prefetchHasMore = convs.length >= 12;
      UnreadStore.update(
          _items.fold<int>(0, (a, b) => a + b.unread));
      _ensurePinsLoaded();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  void _onRemarkChanged() {
    if (mounted) setState(() {});
  }

  void _onTabChanged() {
    // 切回消息页时补一次刷新绘制
    if (HomeTab.index.value == 0 && mounted) setState(() {});
  }

  void _setStateIfVisible() {
    if (mounted && HomeTab.index.value == 0) setState(() {});
  }

  void _onReadSignal() {
    final uid = UnreadStore.read.value;
    if (uid > 0) _clearUnread(uid);
  }

  /// 本地立刻清掉某个会话的未读，让红点和角标马上消失
  void _clearUnread(int uid) {
    // 取消这个会话的系统通知（角标也会随之消失）
    AppNotifications.cancel(uid);
    final idx = _items.indexWhere((e) => e.uid == uid);
    if (idx < 0) return;
    final old = _items[idx];
    if (old.unread == 0) return;
    _items[idx] = Conversation(
      uid: old.uid,
      username: old.username,
      avatarUrl: old.avatarUrl,
      lastMessage: old.lastMessage,
      lastTime: old.lastTime,
      unread: 0,
    );
    final total = _items.fold<int>(0, (a, b) => a + b.unread);
    UnreadStore.setTotal(total);
    if (total == 0) AppNotifications.cancelAll();
    _setStateIfVisible();
  }

  String _convName(Conversation c) {
    final r = RemarkStore.get(c.uid);
    if (r.isNotEmpty) return r;
    return c.username.isEmpty ? 'UID ${c.uid}' : c.username;
  }

  String _baseUrl(String u) => u.split('?').first;

  List<Conversation> get _sorted {
    final pinned = <Conversation>[];
    final unread = <Conversation>[];
    final rest = <Conversation>[];
    for (final c in _items) {
      if (_pins.contains(c.uid)) {
        pinned.add(c);
      } else if (c.unread > 0) {
        // 有新消息（红点）的会话排到最上面，不用往下滑找
        unread.add(c);
      } else {
        rest.add(c);
      }
    }
    pinned.sort((a, b) =>
        _pins.indexOf(a.uid).compareTo(_pins.indexOf(b.uid)));
    int byTime(Conversation a, Conversation b) =>
        b.lastTime.compareTo(a.lastTime);
    unread.sort(byTime);
    rest.sort(byTime);
    return [...pinned, ...unread, ...rest];
  }

  Future<void> _togglePin(Conversation c) async {
    final pins = List<int>.from(_pins);
    final wasPinned = pins.contains(c.uid);
    if (wasPinned) {
      pins.remove(c.uid);
    } else {
      pins.insert(0, c.uid);
    }
    await LocalPrefs.savePinnedUids(session.uid, pins);
    if (!mounted) return;
    setState(() => _pins = pins);
    showTopToast(wasPinned ? '已取消置顶' : '已置顶');
  }

  Future<void> _editRemark(Conversation c) async {
    final ctrl = TextEditingController(text: RemarkStore.get(c.uid));
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('修改备注（${c.username.isEmpty ? 'UID ${c.uid}' : c.username}）'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '备注名',
            hintText: '留空则取消备注',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (name == null || !mounted) return;
    await RemarkStore.set(c.uid, name);
    if (mounted) showTopToast(name.isEmpty ? '已取消备注' : '备注已保存');
  }

  void _showConvMenu(Conversation c) {
    final pinned = _pins.contains(c.uid);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
              title: Text(pinned ? '取消置顶' : '置顶聊天'),
              onTap: () {
                Navigator.pop(ctx);
                _togglePin(c);
              },
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('修改备注'),
              onTap: () {
                Navigator.pop(ctx);
                _editRemark(c);
              },
            ),
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('发消息'),
              onTap: () {
                Navigator.pop(ctx);
                _openChat(c);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openChat(Conversation c) {
    _clearUnread(c.uid);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatPage(
        friendUid: c.uid,
        friendName: c.username,
        friendAvatar: c.avatarUrl,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _sorted;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.edit_square, color: AppColors.greyAction),
          tooltip: '发起聊天',
          onPressed: _newChat,
        ),
        title: const Text('消息'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: '搜索联系人',
            onPressed: () {
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) =>
                    ConversationSearchPage(items: List.of(_items)),
              ));
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '刷新',
            onPressed: _refresh,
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
                        onPressed: _refresh,
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.separated(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 100),
                    itemCount:
                        1 + (items.isEmpty ? 1 : items.length) +
                            (_prefetchHasMore ? 1 : 0),
                    separatorBuilder: (_, __) => const Divider(
                        height: 1, indent: 16, color: Color(0xFFF3F3F3)),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        // 聊天室：固定置顶，不可取消
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 2),
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: AppColors.primaryTint,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.public,
                                color: AppColors.primary),
                          ),
                          title: Row(
                            children: const [
                              Text('聊天室',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500)),
                              Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(Icons.push_pin,
                                    size: 14, color: AppColors.primary),
                              ),
                            ],
                          ),
                          subtitle: Text('OTTOhub 全站在线聊天',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 13, color: Colors.grey.shade600)),
                          onTap: () {
                            Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => const ChatroomPage()));
                          },
                        );
                      }
                      if (items.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 80),
                          child: EmptyView('暂无会话'),
                        );
                      }
                      final ci = i - 1;
                      if (ci >= items.length) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        );
                      }
                      final c = items[ci];
                      final pinned = _pins.contains(c.uid);
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 2),
                        leading: Avatar(
                            url: c.avatarUrl, name: c.username, uid: c.uid),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _convName(c),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                            ),
                            if (pinned)
                              const Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(Icons.push_pin,
                                    size: 14, color: AppColors.primary),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          c.lastMessage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13, color: Colors.grey.shade600),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _shortTime(c.lastTime),
                              style: TextStyle(
                                  fontSize: 11, color: Colors.grey.shade400),
                            ),
                            const SizedBox(height: 4),
                            if (c.unread > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  c.unread > 99 ? '99+' : '${c.unread}',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 11),
                                ),
                              )
                            else
                              const SizedBox(height: 16),
                          ],
                        ),
                        onTap: () => _openChat(c),
                        onLongPress: () => _showConvMenu(c),
                      );
                    },
                  ),
                ),
    );
  }

  String _shortTime(String t) {
    if (t.isEmpty) return '';
    if (t.length >= 16) return t.substring(5, 16);
    return t;
  }
}
