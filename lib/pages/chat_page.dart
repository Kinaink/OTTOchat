import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../app_colors.dart';
import '../avatar_store.dart';
import '../chat_background_store.dart';
import '../markdown_utils.dart';
import '../models.dart';
import '../notification_service.dart';
import '../remark_store.dart';
import '../self_profile.dart';
import '../session.dart';
import '../unread_store.dart';
import '../widgets/avatar.dart';
import '../widgets/sticker_panel.dart';
import 'emoji_market_page.dart';
import '../widgets/net_image.dart';
import 'chat_background_page.dart';
import 'image_preview_page.dart';

class ChatPage extends StatefulWidget {
  final int friendUid;
  final String friendName;
  final String friendAvatar;

  const ChatPage({
    super.key,
    required this.friendUid,
    required this.friendName,
    required this.friendAvatar,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  final List<ImMessage> _messages = []; // 时间升序
  final List<ImMessage> _pendingNew = []; // 不在底部时暂存的新消息
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _loading = true;
  bool _sending = false;
  bool _loadingOlder = false;
  bool _polling = false;
  bool _hasMore = true;
  int _offset = 0;
  String _error = '';
  Timer? _timer;
  bool _showJump = false;
  bool _uploading = false;
  bool _showStickers = false;
  late String _friendName;
  late String _friendAvatar;
  final Set<int> _newMsgIds = {};

  int get _myUid => session.uid;

  String get _displayName {
    final remark = RemarkStore.get(widget.friendUid);
    if (remark.isNotEmpty) return remark;
    return _friendName.isEmpty ? 'UID ${widget.friendUid}' : _friendName;
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _friendName = widget.friendName;
    _friendAvatar = widget.friendAvatar;
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addObserver(this);
    ChatBackgroundStore.load();
    RemarkStore.load();
    ChatBackgroundStore.version.addListener(_onStoreChanged);
    RemarkStore.version.addListener(_onStoreChanged);
    SelfProfile.refresh();
    _resolveFriend();
    _refresh(reset: true);
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      final ls = WidgetsBinding.instance.lifecycleState;
      if (ls != null && ls != AppLifecycleState.resumed) return;
      _poll();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _poll();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    ChatBackgroundStore.version.removeListener(_onStoreChanged);
    RemarkStore.version.removeListener(_onStoreChanged);
    _scroll.removeListener(_onScroll);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _openBackgroundSettings() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatBackgroundPage(uid: widget.friendUid),
    ));
  }

  Future<void> _resolveFriend() async {
    if (_friendName.isNotEmpty && !_friendName.startsWith('UID ')) return;
    final info = await AvatarStore.fetch(widget.friendUid);
    if (!mounted || info == null) return;
    if (info.username.isNotEmpty) {
      setState(() {
        _friendName = info.username;
        if (info.avatarUrl.isNotEmpty) _friendAvatar = info.avatarUrl;
      });
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    // reverse 列表：pixels=0 是最底（最新）
    if (p.pixels <= 60 && _pendingNew.isNotEmpty) {
      _flushPending();
    }
    // 接近最顶（更早消息）时预加载，避免到顶才拉
    if (_hasMore &&
        !_loadingOlder &&
        !_loading &&
        p.maxScrollExtent - p.pixels <= 600) {
      _loadOlder();
    }
    final show = p.pixels > 700;
    if (show != _showJump && mounted) {
      setState(() => _showJump = show);
    }
  }

  Future<void> _refresh({bool reset = false}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }
    try {
      final res = await Api.conversationMessages(
          widget.friendUid, reset ? 0 : _offset, 12);
      final data = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      final list = (data['message_list'] as List?) ?? const [];
      final page = list
          .whereType<Map<String, dynamic>>()
          .map(ImMessage.fromJson)
          .toList()
          .reversed
          .toList();
      if (!mounted) return;
      if (reset) {
        setState(() {
          _messages
            ..clear()
            ..addAll(page);
          _pendingNew.clear();
          _offset = page.length;
          _hasMore = page.length >= 12;
          _loading = false;
        });
        _markRead();
        _jumpToBottom();
      } else {
        _mergeLatest(page);
      }
    } catch (e) {
      if (!mounted) return;
      if (reset) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  /// 合并"最新一页"：在底部直接追加，否则先暂存并提示
  void _mergeLatest(List<ImMessage> page) {
    final known = _messages.map((e) => e.msgId).toSet();
    final fresh = <ImMessage>[];
    var changed = false;
    for (final m in page) {
      // 真实消息到达后，移除对应的本地"发送中"乐观消息
      if (m.msgId > 0) {
        final li = _messages.indexWhere((e) =>
            e.msgId < 0 && e.sender == m.sender && e.content == m.content);
        if (li >= 0) {
          _messages.removeAt(li);
          changed = true;
        }
      }
      final idx = _messages.indexWhere((e) => e.msgId == m.msgId);
      if (idx >= 0) {
        final old = _messages[idx];
        if (old.isRead != m.isRead ||
            old.content != m.content ||
            old.time != m.time) {
          _messages[idx] = m; // 只更新有变化的消息，避免无谓重建
          changed = true;
        }
      } else if (m.msgId > 0 && !known.contains(m.msgId)) {
        fresh.add(m);
      }
    }
    if (fresh.isEmpty) {
      if (changed && mounted) setState(() {});
      return;
    }
    final atBottom = !_scroll.hasClients || _scroll.position.pixels <= 80;
    for (final m in fresh) {
      _newMsgIds.add(m.msgId);
    }
    setState(() {
      if (atBottom) {
        _messages.addAll(fresh);
      } else {
        _pendingNew.addAll(fresh);
      }
    });
    _markRead();
    if (atBottom) _animateToBottom();
  }

  void _flushPending() {
    if (_pendingNew.isEmpty || !mounted) return;
    for (final m in _pendingNew) {
      _newMsgIds.add(m.msgId);
    }
    setState(() {
      _messages.addAll(_pendingNew);
      _pendingNew.clear();
    });
    _markRead();
    _animateToBottom();
  }

  Future<void> _loadOlder() async {
    if (!_hasMore || _loadingOlder || _loading) return;
    _loadingOlder = true;
    if (mounted) setState(() {});
    try {
      final res =
          await Api.conversationMessages(widget.friendUid, _offset, 12);
      final data = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      final list = (data['message_list'] as List?) ?? const [];
      final older = list
          .whereType<Map<String, dynamic>>()
          .map(ImMessage.fromJson)
          .toList()
          .reversed
          .toList();
      _offset += older.length;
      _hasMore = older.length >= 12;
      final existingIds = _messages.map((e) => e.msgId).toSet();
      final fresh = older.where((m) => !existingIds.contains(m.msgId)).toList();
      if (fresh.isNotEmpty && mounted) {
        // reverse 列表：向更早端插入不会影响当前滚动位置
        setState(() {
          _messages.insertAll(0, fresh);
        });
      } else if (mounted) {
        setState(() {});
      }
    } catch (_) {
    } finally {
      _loadingOlder = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _poll() async {
    if (_loading || _polling) return;
    _polling = true;
    try {
      final res = await Api.conversationMessages(widget.friendUid, 0, 12);
      final data = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      final list = (data['message_list'] as List?) ?? const [];
      final page = list
          .whereType<Map<String, dynamic>>()
          .map(ImMessage.fromJson)
          .toList()
          .reversed
          .toList();
      if (!mounted) return;
      _mergeLatest(page);
    } catch (_) {
    } finally {
      _polling = false;
    }
  }

  void _markRead() {
    // 只在 App 前台时标记已读，后台保留未读和通知
    final ls = WidgetsBinding.instance.lifecycleState;
    if (ls != null && ls != AppLifecycleState.resumed) return;
    var marked = false;
    for (final m in [..._messages, ..._pendingNew]) {
      if (m.sender == widget.friendUid && m.isRead != 1 && m.msgId > 0) {
        marked = true;
        Api.readMessage(m.msgId).then((_) {}, onError: (_) {});
      }
    }
    // 清掉这个会话的系统通知并立刻更新红点/角标
    AppNotifications.cancel(widget.friendUid);
    UnreadStore.markConversationRead(widget.friendUid);
    if (!marked) {
      // 没有未读消息时也清一次（比如从通知进入）
    }
  }

  void _jumpToBottom() {
    if (_scroll.hasClients) {
      _scroll.jumpTo(0); // reverse 列表：0 = 最底
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _animateToBottom() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    if (text.length > 222) {
      showToast(context, '消息不能超过 222 字');
      return;
    }
    _input.clear();
    await _sendContent(text);
  }

  Future<void> _sendContent(String text) async {
    if (text.isEmpty || _sending) return;
    if (text.length > 222) {
      showToast(context, '消息不能超过 222 字');
      return;
    }
    _sending = true;
    final local = ImMessage(
      msgId: -DateTime.now().millisecondsSinceEpoch,
      sender: _myUid,
      receiver: widget.friendUid,
      content: text,
      time: '发送中…',
      isRead: 0,
      senderName: session.username,
      senderAvatarUrl: session.avatarUrl,
      receiverName: _friendName,
      receiverAvatarUrl: _friendAvatar,
    );
    _newMsgIds.add(local.msgId);
    setState(() {
      _messages.add(local);
    });
    _animateToBottom();
    try {
      await Api.sendMessage(widget.friendUid, text);
      _sending = false;
      _poll();
    } catch (e) {
      setState(() {
        _messages.removeWhere((m) => m.msgId == local.msgId);
      });
      _input.text = text;
      if (mounted) showToast(context, '$e');
      _sending = false;
    }
  }

  Future<void> _openMarket() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EmojiMarketPage()),
    );
  }

  Future<void> _pickImage() async {
    if (_uploading) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final url = await Api.uploadImage(File(picked.path));
      await _sendContent('![]($url)');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _showMessageMenu(ImMessage m) async {
    final mine = m.sender == _myUid;
    final canRecall = mine && m.msgId > 0;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('复制'),
              onTap: () => Navigator.pop(ctx, 'copy'),
            ),
            if (canRecall)
              ListTile(
                leading: const Icon(Icons.undo, color: Colors.redAccent),
                title: const Text('撤回',
                    style: TextStyle(color: Colors.redAccent)),
                onTap: () => Navigator.pop(ctx, 'recall'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'copy') {
      final text = stripImages(m.content).isNotEmpty
          ? m.content
          : m.content;
      Clipboard.setData(ClipboardData(text: text));
      showToast(context, '已复制');
    } else if (action == 'recall') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('撤回消息'),
          content: const Text('确定撤回这条消息？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('撤回'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      try {
        await Api.deleteImMessage(m.msgId);
        if (!mounted) return;
        setState(
            () => _messages.removeWhere((e) => e.msgId == m.msgId));
        showToast(context, '已撤回');
      } catch (e) {
        if (mounted) showToast(context, '$e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _displayName;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Column(
          children: [
            Text(title, style: const TextStyle(fontSize: 16)),
            Text('UID ${widget.friendUid}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: _openBackgroundSettings,
              child: Container(
                decoration: ChatBackgroundStore.decoration(widget.friendUid) ??
                    const BoxDecoration(color: AppColors.bg),
                child: Stack(
              children: [
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error.isNotEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_error,
                                    style:
                                        const TextStyle(color: Colors.grey)),
                                const SizedBox(height: 12),
                                OutlinedButton(
                                  onPressed: () => _refresh(reset: true),
                                  child: const Text('重试'),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            reverse: true,
                            physics:
                                const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 12),
                            itemCount: _messages.length +
                                (_loadingOlder ? 1 : 0),
                            itemBuilder: (context, i) {
                              if (_loadingOlder && i == _messages.length) {
                                return const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Center(
                                    child: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    ),
                                  ),
                                );
                              }
                              final m =
                                  _messages[_messages.length - 1 - i];
                              return GestureDetector(
                                onLongPress: () => _showMessageMenu(m),
                                onDoubleTap: () {
                                  Clipboard.setData(
                                      ClipboardData(text: m.content));
                                  showToast(context, '已复制');
                                },
                                child: _MessageRow(
                                  message: m,
                                  mine: m.sender == _myUid,
                                  animateIn: _newMsgIds.contains(m.msgId),
                                  onAnimated: () {
                                    _newMsgIds.remove(m.msgId);
                                  },
                                ),
                              );
                            },
                          ),
                if (_pendingNew.isNotEmpty)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 10,
                    child: Center(
                      child: GestureDetector(
                        onTap: _flushPending,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              )
                            ],
                          ),
                          child: Text(
                            '${_pendingNew.length} 条新消息',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                    right: 12,
                    bottom: 12,
                    child: IgnorePointer(
                      ignoring: !_showJump,
                      child: AnimatedScale(
                        scale: _showJump ? 1 : 0.6,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        child: AnimatedOpacity(
                          opacity: _showJump ? 1 : 0,
                          duration: const Duration(milliseconds: 150),
                          child: GestureDetector(
                            onTap: () {
                              _flushPending();
                              _animateToBottom();
                            },
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        Colors.black.withValues(alpha: 0.15),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  )
                                ],
                              ),
                              child: const Icon(Icons.keyboard_arrow_down,
                                  color: AppColors.primary),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: _showStickers
                ? StickerPanel(
                    onPick: (url) => _sendContent('![]($url)'),
                    onOpenMarket: _openMarket,
                  )
                : const SizedBox(width: double.infinity),
          ),
          _ComposeBar(
            controller: _input,
            onSend: _send,
            onPickImage: _pickImage,
            uploading: _uploading,
            stickersOpen: _showStickers,
            onToggleStickers: () {
              FocusScope.of(context).unfocus();
              setState(() => _showStickers = !_showStickers);
            },
          ),
        ],
      ),
    );
  }
}

class _ComposeBar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onPickImage;
  final bool uploading;
  final bool stickersOpen;
  final VoidCallback onToggleStickers;

  const _ComposeBar({
    required this.controller,
    required this.onSend,
    required this.onPickImage,
    required this.uploading,
    required this.stickersOpen,
    required this.onToggleStickers,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: '表情',
              onPressed: onToggleStickers,
              icon: Icon(
                stickersOpen
                    ? Icons.keyboard_outlined
                    : Icons.emoji_emotions_outlined,
                color: stickersOpen ? AppColors.primary : Colors.grey.shade600,
              ),
            ),
            IconButton(
              tooltip: '发送图片',
              onPressed: uploading ? null : onPickImage,
              icon: uploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.image_outlined, color: Colors.grey.shade600),
            ),
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: const InputDecoration(
                  hintText: '发消息…',
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: onSend,
              icon: const Icon(Icons.send, size: 20),
              tooltip: '发送',
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageRow extends StatelessWidget {
  final ImMessage message;
  final bool mine;
  final bool animateIn;
  final VoidCallback? onAnimated;

  const _MessageRow({
    required this.message,
    required this.mine,
    this.animateIn = false,
    this.onAnimated,
  });

  @override
  Widget build(BuildContext context) {
    final name = mine
        ? (message.senderName.isNotEmpty
            ? message.senderName
            : session.username)
        : (message.senderName.isNotEmpty ? message.senderName : '');
    final images = extractImages(message.content);
    final text = images.isEmpty ? message.content : stripImages(message.content);

    final avatarWidget = Avatar(
      url: mine ? session.avatarUrl : message.senderAvatarUrl,
      name: mine ? session.username : name,
      uid: mine ? session.uid : message.sender,
      size: 36,
    );

    final children = <Widget>[];
    if (images.isNotEmpty || text.trim().isNotEmpty) {
      children.add(Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.68,
        ),
        padding: images.isNotEmpty
            ? const EdgeInsets.all(5)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: mine ? AppColors.primarySoft : Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (images.isNotEmpty)
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  for (final url in images)
                    GestureDetector(
                      onTap: () => openImageGallery(context, images,
                          initialIndex: images.indexOf(url)),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: NetImage(
                          url: url,
                          width: 150,
                          height: 150,
                          cacheWidth: 450,
                        ),
                      ),
                    ),
                ],
              ),
            if (images.isNotEmpty && text.trim().isNotEmpty)
              const SizedBox(height: 5),
            if (text.trim().isNotEmpty)
              Padding(
                padding: images.isNotEmpty
                    ? const EdgeInsets.symmetric(horizontal: 6, vertical: 4)
                    : EdgeInsets.zero,
                child: Text(
                  text,
                  style: const TextStyle(fontSize: 15, height: 1.35),
                ),
              ),
          ],
        ),
      ));
    }

    Widget row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mine) avatarWidget,
          if (!mine) const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment:
                  mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                ...children,
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      message.time,
                      style:
                          TextStyle(fontSize: 10, color: Colors.grey.shade400),
                    ),
                    if (mine) ...[
                      const SizedBox(width: 3),
                      Icon(
                        message.msgId < 0
                            ? Icons.schedule
                            : (message.isRead == 1
                                ? Icons.done_all
                                : Icons.done),
                        size: 12,
                        color: message.msgId > 0 && message.isRead == 1
                            ? AppColors.primary
                            : Colors.grey.shade400,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (mine) const SizedBox(width: 8),
          if (mine) avatarWidget,
        ],
      ),
    );

    if (!animateIn) return row;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      onEnd: onAnimated,
      builder: (context, t, child) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 12),
            child: Transform.scale(
              scale: 0.94 + 0.06 * t,
              alignment:
                  mine ? Alignment.centerRight : Alignment.centerLeft,
              child: child,
            ),
          ),
        );
      },
      child: row,
    );
  }
}
