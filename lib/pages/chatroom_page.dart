import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../image_source.dart';

import '../api.dart';
import '../chat_background_store.dart';
import '../app_colors.dart';
import '../chat_block_store.dart';
import '../markdown_utils.dart';
import '../models.dart';
import '../session.dart';
import '../widgets/avatar.dart';
import '../widgets/sticker_panel.dart';
import 'emoji_market_page.dart';
import '../widgets/net_image.dart';
import '../widgets/markdown_text.dart';
import 'chat_background_page.dart';
import 'image_preview_page.dart';

class ChatroomPage extends StatefulWidget {
  const ChatroomPage({super.key});

  @override
  State<ChatroomPage> createState() => _ChatroomPageState();
}

class _ChatroomPageState extends State<ChatroomPage> {
  final List<ChatroomMessage> _messages = [];
  final List<ChatroomMessage> _pendingNew = [];
  final _input = TextEditingController();
  final _scroll = ScrollController();

  WebSocketChannel? _ws;
  StreamSubscription? _wsSub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  String _chatToken = '';
  int _myUid = 0;
  static const int _roomBgId = -1000;
  bool _isAdmin = false;
  bool _connected = false;
  bool _loading = true;
  bool _loadingOlder = false;
  bool _hasMore = true;
  int _oldestId = 0;
  String _statusText = '连接中…';
  ChatroomMessage? _replyTo;
  bool _visible = true;
  bool _showJump = false;
  bool _uploading = false;
  bool _showStickers = false;
  Set<int> _lastBlocked = {};
  final Map<int, GlobalKey> _msgKeys = {};
  int _highlightId = 0;
  Timer? _highlightTimer;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    ChatBlockStore.version.addListener(_onBlocksChanged);
    ChatBackgroundStore.load();
    ChatBackgroundStore.version.addListener(_onBgChanged);
    _init();
  }

  void _onBgChanged() {
    if (mounted) setState(() {});
  }

  void _onBlocksChanged() {
    if (!mounted) return;
    final cur = ChatBlockStore.blocked;
    if (setEquals(cur, _lastBlocked)) return;
    _lastBlocked = Set<int>.from(cur);
    // 拉黑/解除后立即生效：重新拉取消息，列表按最新黑名单过滤
    if (_visible) {
      _loadHistory(reset: true);
    }
  }

  @override
  void dispose() {
    _visible = false;
    ChatBackgroundStore.version.removeListener(_onBgChanged);
    ChatBlockStore.version.removeListener(_onBlocksChanged);
    _scroll.removeListener(_onScroll);
    _highlightTimer?.cancel();
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _wsSub?.cancel();
    _ws?.sink.close();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    // reverse 列表：pixels=0 是最底（最新）
    if (p.pixels <= 60 && _pendingNew.isNotEmpty) _flushPendingNew();
    if (_hasMore &&
        !_loadingOlder &&
        !_loading &&
        p.maxScrollExtent - p.pixels <= 600) {
      _loadHistory();
    }
    final show = p.pixels > 700;
    if (show != _showJump && mounted) {
      setState(() => _showJump = show);
    }
  }

  GlobalKey _keyFor(int id) => _msgKeys.putIfAbsent(id, () => GlobalKey());

  /// 点击引用回复：滚动到原消息并高亮
  Future<void> _jumpToMessage(int id) async {
    if (id <= 0) return;
    var tries = 0;
    while (!_messages.any((m) => m.id == id) && _hasMore && tries < 8) {
      tries++;
      await _loadHistory();
      if (!mounted) return;
    }
    final idx = _messages.indexWhere((m) => m.id == id);
    if (idx < 0) {
      if (mounted) showToast(context, '原消息未在已加载的记录中');
      return;
    }
    _highlightId = id;
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _highlightId = 0);
    });
    if (mounted) setState(() {});
    if (!_scroll.hasClients) return;
    final revIndex = _messages.length - 1 - idx;
    final max = _scroll.position.maxScrollExtent;
    await _scroll.animateTo(
      (revIndex * 76.0).clamp(0.0, max),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
    if (!mounted) return;
    for (var i = 0; i < 10; i++) {
      final ctx = _msgKeys[id]?.currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
        );
        if (mounted) setState(() => _highlightId = id);
        return;
      }
      if (!_scroll.hasClients) break;
      final p = _scroll.position;
      final want = revIndex * 76.0;
      final step = want > p.pixels ? 220.0 : -220.0;
      final next = (p.pixels + step).clamp(0.0, p.maxScrollExtent);
      if (next == p.pixels) break;
      await _scroll.animateTo(next,
          duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
      await Future.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
    }
  }

  void _flushPendingNew() {
    if (_pendingNew.isEmpty || !mounted) return;
    setState(() {
      _messages.addAll(_pendingNew);
      _pendingNew.clear();
    });
    _sortMessages();
    _scrollToBottom();
  }

  void _sortMessages() {
    _messages.sort((a, b) {
      if (a.isLocal != b.isLocal) return a.isLocal ? 1 : -1;
      return a.id.compareTo(b.id);
    });
  }

  Future<void> _init() async {
    setState(() {
      _loading = true;
      _statusText = '连接中…';
    });
    try {
      final res = await Api.chatExchange(session.token);
      final d = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      _chatToken = '${d['chat_token'] ?? ''}';
      _myUid = int.tryParse('${d['uid'] ?? 0}') ?? 0;
      _isAdmin = '${d['is_admin'] ?? 0}' == '1';
      await ChatBlockStore.refresh(_chatToken);
      _lastBlocked = Set<int>.from(ChatBlockStore.blocked);
      await _loadHistory(reset: true);
      if (_visible) _connect();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _statusText = '连接失败：$e';
      });
    }
  }

  Future<void> _loadHistory({bool reset = false}) async {
    if (!reset && (_loadingOlder || !_hasMore)) return;
    if (!reset) setState(() => _loadingOlder = true);
    try {
      final list = await Api.chatMessages(
        limit: 50,
        beforeId: reset ? null : _oldestId,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _messages
            ..clear()
            ..addAll(list);
          _pendingNew.clear();
          _loading = false;
          _hasMore = list.length >= 50;
        } else {
          final existing = _messages.map((e) => e.id).toSet();
          final older = list.where((m) => !existing.contains(m.id)).toList();
          // reverse 列表：插入更早端不影响当前滚动位置
          _messages.insertAll(0, older);
          _hasMore = list.length >= 50;
          _loadingOlder = false;
        }
        _messages.removeWhere(
            (m) => !m.isLocal && m.uid != _myUid && ChatBlockStore.isBlocked(m.uid));
        _sortMessages();
        final ids = _messages
            .where((m) => !m.isLocal && m.id > 0)
            .map((e) => e.id);
        _oldestId = ids.isEmpty ? 0 : ids.reduce((a, b) => a < b ? a : b);
      });
      if (reset) _scrollToBottom(jump: true);
    } catch (e) {
      if (mounted) {
        setState(() => _loadingOlder = false);
        showToast(context, '加载历史消息失败');
      }
    }
  }

  void _connect() {
    _wsSub?.cancel();
    _ws?.sink.close();
    try {
      final url =
          '${Api.chatWsUrl}?room=main&token=${Uri.encodeQueryComponent(_chatToken)}';
      final ws = WebSocketChannel.connect(Uri.parse(url));
      _ws = ws;
      _wsSub = ws.stream.listen(
        (event) {
          try {
            final raw = jsonDecode('$event');
            if (raw is Map<String, dynamic>) _handleEvent(raw);
          } catch (_) {}
        },
        onDone: () {
          if (!mounted) return;
          setState(() {
            _connected = false;
            _statusText = '已断开，重连中…';
          });
          _scheduleReconnect();
        },
        onError: (_) {
          if (!mounted) return;
          setState(() {
            _connected = false;
            _statusText = '已断开，重连中…';
          });
          _scheduleReconnect();
        },
      );
      setState(() {
        _connected = true;
        _statusText = '已连接';
      });
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _ws?.sink.add(jsonEncode({'type': 'ping'}));
        } catch (_) {}
      });
    } catch (_) {
      setState(() => _statusText = '连接失败');
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (!_visible) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted || !_visible) return;
      _connect();
    });
  }

  void _handleEvent(Map<String, dynamic> raw) {
    final type = '${raw['type'] ?? raw['event'] ?? ''}'.toLowerCase();
    if (type == 'pong' || type == 'ping') return;
    if (type == 'error') {
      final msg = '${(raw['data'] is Map ? (raw['data'] as Map)['message'] : raw['message']) ?? 'system_error'}';
      if (!msg.contains('unknown') && !msg.contains('未知')) {
        if (mounted) showToast(context, translateError(msg));
      }
      return;
    }
    final payload = raw['data'] is Map<String, dynamic>
        ? raw['data'] as Map<String, dynamic>
        : raw;
    if (type == 'message' ||
        type == 'chat' ||
        type == 'new_message' ||
        type == 'room_message' ||
        (type.isEmpty && payload['id'] != null)) {
      final m = ChatroomMessage.fromJson(payload);
      if (m.id == 0) return;
      if (m.uid != _myUid && ChatBlockStore.isBlocked(m.uid)) return;
      final atBottom = !_scroll.hasClients || _scroll.position.pixels <= 80;
      setState(() {
        // 用真实消息替换乐观本地消息
        if (m.uid == _myUid) {
          final li = _messages.indexWhere((e) =>
              e.isLocal && e.uid == m.uid && e.content == m.content);
          if (li >= 0) _messages.removeAt(li);
        }
        final idx = _messages.indexWhere((e) => e.id == m.id);
        if (idx >= 0) {
          _messages[idx] = m;
        } else if (atBottom) {
          _messages.add(m);
        } else {
          _pendingNew.add(m);
        }
        _sortMessages();
        if (_oldestId == 0 || (m.id < _oldestId)) _oldestId = m.id;
      });
      if (atBottom) _scrollToBottom();
    } else if (type == 'message_deleted' || type == 'delete') {
      final id = int.tryParse('${payload['id'] ?? ''}');
      if (id != null) {
        setState(() => _messages.removeWhere((e) => e.id == id));
      }
    }
  }

  void _scrollToBottom({bool jump = false}) {
    void act() {
      if (!_scroll.hasClients) return;
      if (jump) {
        _scroll.jumpTo(0); // reverse 列表：0 = 最底
      } else {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    }

    if (_scroll.hasClients) {
      act();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => act());
    WidgetsBinding.instance.scheduleFrame();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    if (text.length > 300) {
      showToast(context, '消息不能超过 300 字');
      return;
    }
    _sendContent(text);
    _input.clear();
  }

  void _sendContent(String content) {
    if (content.isEmpty) return;
    if (content.length > 300) {
      showToast(context, '消息不能超过 300 字');
      return;
    }
    if (_chatToken.isEmpty) {
      showToast(context, '登录后才能发言');
      return;
    }
    if (!_connected || _ws == null) {
      showToast(context, '尚未连接，请稍候');
      _connect();
      return;
    }
    final payload = <String, dynamic>{
      'type': 'message',
      'content': content,
    };
    if (_replyTo != null && _replyTo!.id > 0) {
      payload['reply_to'] = _replyTo!.id;
    }
    final local = ChatroomMessage(
      id: -DateTime.now().millisecondsSinceEpoch,
      uid: _myUid,
      username: session.username,
      content: content,
      createdAt: '发送中…',
      isLocal: true,
      replyId: _replyTo?.id ?? 0,
      replyUsername: _replyTo?.username ?? '',
      replyContent: _replyTo?.content ?? '',
    );
    setState(() {
      _messages.add(local);
      _replyTo = null;
    });
    _scrollToBottom();
    try {
      _ws!.sink.add(jsonEncode(payload));
    } catch (_) {
      showToast(context, '发送失败');
    }
  }

  Future<void> _openMarket() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EmojiMarketPage()),
    );
  }

  Future<void> _pickImage() async {
    if (_uploading) return;
    final picked = await pickImagePath();
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final url = await Api.uploadImage(File(picked));
      _sendContent('![]($url)');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _showMenu(ChatroomMessage m) {
    final mine = m.uid == _myUid || m.uid == session.uid;
    final canDelete = mine || _isAdmin;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('回复'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _replyTo = m);
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('复制'),
                onTap: () {
                  Navigator.pop(ctx);
                  Clipboard.setData(ClipboardData(text: m.content));
                  if (mounted) showToast(context, '已复制');
                },
              ),
              if (canDelete)
                ListTile(
                  leading: const Icon(Icons.delete_outline,
                      color: Colors.redAccent),
                  title: const Text('撤回/删除',
                      style: TextStyle(color: Colors.redAccent)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _deleteMessage(m, mine: mine);
                  },
                ),
              if (!mine && _chatToken.isNotEmpty)
                ListTile(
                  leading:
                      const Icon(Icons.block, color: Colors.redAccent),
                  title: const Text('拉黑',
                      style: TextStyle(color: Colors.redAccent)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _blockUser(m.uid);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _deleteMessage(ChatroomMessage m,
      {required bool mine}) async {
    if (m.isLocal) return;
    try {
      if (_isAdmin && !mine) {
        await Api.chatAdminDeleteMessage(_chatToken, m.id);
      } else {
        await Api.chatDeleteMessage(_chatToken, m.id);
      }
      if (!mounted) return;
      setState(() => _messages.removeWhere((e) => e.id == m.id));
      showToast(context, '已删除');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
  }

  Future<void> _blockUser(int uid) async {
    if (uid == _myUid) {
      showToast(context, '不能拉黑自己');
      return;
    }
    try {
      await ChatBlockStore.block(_chatToken, uid);
      if (!mounted) return;
      _lastBlocked = Set<int>.from(ChatBlockStore.blocked);
      setState(() => _messages.removeWhere((e) => e.uid == uid));
      showToast(context, '已拉黑');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('聊天室'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Tooltip(
                message: _statusText,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _connected ? Colors.green : Colors.orange,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) =>
                      const ChatBackgroundPage(uid: _roomBgId),
                ));
              },
              child: Container(
                decoration: ChatBackgroundStore.decoration(_roomBgId) ??
                    const BoxDecoration(color: AppColors.bg),
                child: Stack(
              children: [
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _messages.isEmpty
                        ? const EmptyView('还没有消息，说点什么吧')
                        : ListView.builder(
                        controller: _scroll,
                        reverse: true,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        itemCount: _messages.length + (_loadingOlder ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (_loadingOlder && i == _messages.length) {
                            return const Padding(
                              padding: EdgeInsets.all(8),
                              child: Center(
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ),
                            );
                          }
                          final m = _messages[_messages.length - 1 - i];
                          final mine =
                              m.uid == _myUid || m.uid == session.uid;
                          final highlight = _highlightId == m.id;
                          return Container(
                            key: _keyFor(m.id),
                            decoration: BoxDecoration(
                              color: highlight
                                  ? const Color(0x33FFC107)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: GestureDetector(
                              onLongPress: () => _showMenu(m),
                              onDoubleTap: () {
                                Clipboard.setData(
                                    ClipboardData(text: m.content));
                                showToast(context, '已复制');
                              },
                              child: _ChatroomRow(
                                message: m,
                                mine: mine,
                                onTapReply: m.replyId > 0
                                    ? () => _jumpToMessage(m.replyId)
                                    : null,
                              ),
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
                        onTap: _flushPendingNew,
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
                              _flushPendingNew();
                              _scrollToBottom();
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
            child: _replyTo == null
                ? const SizedBox(width: double.infinity)
                : Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                    color: AppColors.bg,
                    child: Row(
                      children: [
                        Container(
                          width: 3,
                          height: 30,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '回复 @${_replyTo!.username.isEmpty ? 'UID ${_replyTo!.uid}' : _replyTo!.username}',
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textSub),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _replyTo!.content,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.textSub),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close,
                              size: 18, color: AppColors.textSub),
                          onPressed: () =>
                              setState(() => _replyTo = null),
                        ),
                      ],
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
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '表情',
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      setState(() => _showStickers = !_showStickers);
                    },
                    icon: Icon(
                      _showStickers
                          ? Icons.keyboard_outlined
                          : Icons.emoji_emotions_outlined,
                      color: _showStickers
                          ? AppColors.primary
                          : Colors.grey.shade600,
                    ),
                  ),
                  IconButton(
                    tooltip: '发送图片',
                    onPressed: _uploading ? null : _pickImage,
                    icon: _uploading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(Icons.image_outlined,
                            color: Colors.grey.shade600),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: '说点什么…',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _send,
                    icon: const Icon(Icons.send, size: 20),
                    tooltip: '发送',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatroomRow extends StatelessWidget {
  final ChatroomMessage message;
  final bool mine;
  final VoidCallback? onTapReply;

  const _ChatroomRow(
      {required this.message, required this.mine, this.onTapReply});

  @override
  Widget build(BuildContext context) {
    final images = extractImages(message.content);
    final text =
        images.isEmpty ? message.content : stripImages(message.content);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(
            url: message.avatarUrl,
            name: message.username,
            uid: message.uid,
            size: 30,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      mine
                          ? (message.username.isEmpty
                              ? '我'
                              : message.username)
                          : (message.username.isEmpty
                              ? 'UID ${message.uid}'
                              : message.username),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      message.createdAt,
                      style: TextStyle(
                          fontSize: 10, color: Colors.grey.shade400),
                    ),
                  ],
                ),
                if (message.replyUsername.isNotEmpty ||
                    message.replyContent.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTapReply,
                    child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(left: 8, top: 2, bottom: 2),
                    decoration: const BoxDecoration(
                      border: Border(
                        left: BorderSide(
                            color: AppColors.primary, width: 2),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '回复 @${message.replyUsername.isEmpty ? '某人' : message.replyUsername}',
                          style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSub,
                              fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          message.replyContent,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textSub),
                        ),
                      ],
                    ),
                  ),
                  ),
                ],
                if (images.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final url in images.take(4))
                        GestureDetector(
                          onTap: () => openImagePreview(context, url),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: NetImage(
                              url: url,
                              width: 140,
                              height: 140,
                              cacheWidth: 420,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (text.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: mine ? AppColors.primarySoft : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: MarkdownText(data: text, compact: true),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
