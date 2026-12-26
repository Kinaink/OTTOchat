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

  @override
  void initState() {
    super.initState();
    _syncUrl();
    _ensure();
  }

  @override
  void didUpdateWidget(covariant Avatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _syncUrl();
    if (oldWidget.uid != widget.uid) _future = null;
    _ensure();
  }

  static String _baseUrl(String u) => u.split('?').first;

  /// 同一资源（签名参数不同）不换图，防止每 2 秒轮询时头像闪烁
  void _syncUrl() {
    final u = widget.url;
    if (u.isEmpty) return;
    if (_displayUrl.isEmpty || _baseUrl(u) != _baseUrl(_displayUrl)) {
      _displayUrl = u;
    }
  }

  void _ensure() {
    if (widget.url.isEmpty && widget.uid > 0 && _future == null) {
      _future = AvatarStore.fetch(widget.uid);
    }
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
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        cacheWidth: cache,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : _placeholder(widget.size),
        errorBuilder: (_, __, ___) {
          // 失败的签名 URL 可能已过期：改用最新的 widget.url 重试
          if (widget.url.isNotEmpty && widget.url != _displayUrl) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _displayUrl = widget.url);
            });
          } else if (widget.uid > 0) {
            final cached = AvatarStore.peek(widget.uid);
            if (cached != null &&
                cached.avatarUrl.isNotEmpty &&
                cached.avatarUrl != _displayUrl) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _displayUrl = cached.avatarUrl);
              });
            }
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
      if (cached != null && cached.avatarUrl.isNotEmpty) {
        return _network(cached.avatarUrl);
      }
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

/// 轻提示
void showToast(BuildContext context, String text) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
}
