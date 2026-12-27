import 'dart:async';

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../avatar_store.dart';

/// 圆形头像：未加载/失败时显示纯淡灰圆，不显示文字与蓝色。
/// 用 StatefulWidget 缓存 Future，避免重建时闪烁。
class Avatar extends StatefulWidget {
  final String url;
  final String name;
  final double size;
  final int uid;

  const Avatar({
    super.key,
    required this.url,
    required this.name,
    this.size = 44,
    this.uid = 0,
  });

  @override
  State<Avatar> createState() => _AvatarState();
}

class _AvatarState extends State<Avatar> {
  Future<UserBrief?>? _future;
  String _displayUrl = '';
  int _attempt = 0;
  Timer? _retryTimer;
  bool _failed = false;
  bool _refreshing = false;
  int _failCount = 0;

  @override
  void initState() {
    super.initState();
    _syncUrl();
    _ensure();
  }

  @override
  void didUpdateWidget(covariant Avatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) _future = null;
    if (oldWidget.url != widget.url) {
      _syncUrl();
      // 之前失败过：轮询/刷新拿到新的签名链接后立刻重试
      if (_failed && widget.url.isNotEmpty) {
        _displayUrl = widget.url;
        _failed = false;
        _failCount = 0;
        _attempt++;
        _retryTimer?.cancel();
        _retryTimer = null;
      }
    }
    _ensure();
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  static String _baseUrl(String u) => u.split('?').first;

  /// 同一资源（签名参数不同）不换图，防止每 2 秒轮询时头像闪烁
  void _syncUrl() {
    final u = widget.url;
    if (u.isEmpty) return;
    if (_displayUrl.isEmpty || _baseUrl(u) != _baseUrl(_displayUrl)) {
      _displayUrl = u;
      _attempt = 0;
    }
  }

  void _ensure({bool force = false}) {
    final uid = widget.uid;
    if (widget.url.isNotEmpty || uid <= 0) return;
    if (_future != null && !force) return;
    if (force && mounted) {
      setState(() {
        _future = AvatarStore.fetch(uid, force: true);
      });
    } else {
      _future = AvatarStore.fetch(uid);
    }
    _future!.then((info) {
      if (!mounted) return;
      if (info != null && info.avatarUrl.isNotEmpty) {
        _retryTimer?.cancel();
        _retryTimer = null;
        _failCount = 0;
      } else {
        _scheduleRetry(() => _ensure(force: true));
      }
    });
  }

  void _scheduleRetry(VoidCallback action) {
    if (_failCount >= 8) return;
    _failCount++;
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      action();
    });
  }

  /// 头像加载失败（常见于签名 URL 过期 / 启动时网络抖动）：
  /// 先用最新的 widget.url，再向 /api/user 取全新签名链接并重试。
  Future<void> _recoverImage() async {
    if (_refreshing) return;
    _refreshing = true;
    String? fresh;
    try {
      if (widget.uid > 0) {
        final info = await AvatarStore.fetch(widget.uid, force: true);
        fresh = info?.avatarUrl;
      }
    } catch (_) {}
    _refreshing = false;
    if (!mounted) return;

    String? candidate;
    if (fresh != null && fresh.isNotEmpty) {
      candidate = fresh;
    } else if (widget.url.isNotEmpty && widget.url != _displayUrl) {
      candidate = widget.url;
    }

    if (candidate != null && candidate.isNotEmpty && candidate != _displayUrl) {
      setState(() {
        _displayUrl = candidate!;
        _attempt++;
        _failed = false;
        _failCount = 0;
      });
      return;
    }

    // 同一 URL 重试：清掉失败缓存再试
    final u = _displayUrl.isNotEmpty ? _displayUrl : widget.url;
    if (u.isNotEmpty) {
      try {
        await NetworkImage(u).evict();
      } catch (_) {}
      if (mounted) {
        setState(() => _attempt++);
      }
    }
    _scheduleRetry(_recoverImage);
  }

  Widget _placeholder(double size) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AppColors.placeholder,
        shape: BoxShape.circle,
      ),
    );
  }

  Widget _network(String u) {
    final cache = (widget.size * 3).round().clamp(24, 512);
    return ClipOval(
      child: Image.network(
        u,
        key: ValueKey('$u#$u-#$_attempt'),
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        cacheWidth: cache,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (frame != null || wasSynchronouslyLoaded) {
            _failed = false;
            _failCount = 0;
          }
          return child;
        },
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : _placeholder(widget.size),
        errorBuilder: (_, __, ___) {
          if (!_failed) {
            _failed = true;
            _scheduleRetry(_recoverImage);
          }
          return _placeholder(widget.size);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.url.isNotEmpty) {
      return _network(_displayUrl.isEmpty ? widget.url : _displayUrl);
    }
    if (widget.uid > 0) {
      // 已有缓存就直接显示，避免闪一下灰
      final cached = AvatarStore.peek(widget.uid);
      if (cached != null &&
          cached.avatarUrl.isNotEmpty &&
          cached.avatarUrl != _displayUrl) {
        _displayUrl = cached.avatarUrl;
      }
      if (_displayUrl.isNotEmpty) return _network(_displayUrl);
      _ensure();
      return FutureBuilder<UserBrief?>(
        future: _future,
        builder: (context, snap) {
          final info = snap.data;
          if (info != null && info.avatarUrl.isNotEmpty) {
            return _network(info.avatarUrl);
          }
          return _placeholder(widget.size);
        },
      );
    }
    return _placeholder(widget.size);
  }
}

/// 空白/错误占位
class EmptyView extends StatelessWidget {
  final String text;

  const EmptyView(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey.shade500, fontSize: 14),
        ),
      ),
    );
  }
}

/// 轻提示：屏幕中央半透明灰色小矩形 Toast，不挡视野也不拦截点击
void showToast(BuildContext context, String text) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _CenterToast(
      text: text,
      onDone: () {
        try {
          entry.remove();
        } catch (_) {}
      },
    ),
  );
  overlay.insert(entry);
}

class _CenterToast extends StatefulWidget {
  final String text;
  final VoidCallback onDone;

  const _CenterToast({required this.text, required this.onDone});

  @override
  State<_CenterToast> createState() => _CenterToastState();
}

class _CenterToastState extends State<_CenterToast> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), widget.onDone);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) {
            return Opacity(
              opacity: t,
              child: Transform.scale(
                scale: 0.92 + 0.08 * t,
                child: child,
              ),
            );
          },
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 280),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xCC555555),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                widget.text,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
