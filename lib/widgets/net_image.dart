import 'dart:async';

import 'package:flutter/material.dart';

import '../app_colors.dart';

/// 网络图片：加载中显示圆圈进度；失败（常见于刚上传、云端审核中）显示「漏斗 + 审核中」，
/// 每 5 秒静默重试加载，直到正常显示。
class NetImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? cacheWidth;

  const NetImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  @override
  State<NetImage> createState() => _NetImageState();
}

class _NetImageState extends State<NetImage> {
  Timer? _retryTimer;
  int _attempt = 0;

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  void _scheduleRetry() {
    if (_retryTimer != null) return;
    _retryTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      // 清掉可能失败的缓存，再重新拉取
      NetworkImage(widget.url).evict();
      setState(() => _attempt++);
    });
  }

  void _onFrameLoaded() {
    if (_retryTimer != null) {
      _retryTimer?.cancel();
      _retryTimer = null;
    }
  }

  Widget _box(Widget child) => Container(
        width: widget.width,
        height: widget.height,
        color: AppColors.placeholder,
        alignment: Alignment.center,
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    return Image.network(
      widget.url,
      key: ValueKey('${widget.url}#$_attempt'),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      cacheWidth: widget.cacheWidth,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (frame != null || wasSynchronouslyLoaded) _onFrameLoaded();
        return child;
      },
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return _box(const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ));
      },
      errorBuilder: (_, __, ___) {
        _scheduleRetry();
        return _box(Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.filter_alt_outlined,
                color: Colors.black38, size: 22),
            SizedBox(height: 2),
            Text('审核中＆处理中',
                style: TextStyle(fontSize: 10, color: AppColors.textSub)),
          ],
        ));
      },
    );
  }
}
