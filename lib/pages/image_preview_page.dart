import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';

import '../app_colors.dart';
import '../widgets/net_image.dart';

/// 全屏图片灯箱：可左右滑动、双指缩放、双击放大、下载保存
class ImageGalleryPage extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;

  const ImageGalleryPage({
    super.key,
    required this.urls,
    this.initialIndex = 0,
  });

  @override
  State<ImageGalleryPage> createState() => _ImageGalleryPageState();
}

class _ImageGalleryPageState extends State<ImageGalleryPage> {
  late final PageController _page;
  late int _index;
  bool _downloading = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.urls.length - 1);
    _page = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    if (_downloading || widget.urls.isEmpty) return;
    final url = widget.urls[_index];
    setState(() => _downloading = true);
    try {
      final res = await http.get(Uri.parse(url));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('下载失败（${res.statusCode}）');
      }
      final bytes = Uint8List.fromList(res.bodyBytes);
      await Gal.putImageBytes(bytes, album: 'OTTOchat');
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
            content: Text('已保存到相册'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text('下载失败：$e'),
            behavior: SnackBarBehavior.floating,
          ));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.urls.length;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PhotoViewGallery.builder(
            itemCount: total,
            pageController: _page,
            onPageChanged: (i) => setState(() => _index = i),
            backgroundDecoration: const BoxDecoration(color: Colors.black),
            scrollPhysics: const BouncingScrollPhysics(),
            builder: (context, i) {
              return PhotoViewGalleryPageOptions(
                imageProvider: NetworkImage(widget.urls[i]),
                initialScale: PhotoViewComputedScale.contained,
                minScale: PhotoViewComputedScale.contained * 0.5,
                maxScale: PhotoViewComputedScale.covered * 8,
                filterQuality: FilterQuality.medium,
                heroAttributes: PhotoViewHeroAttributes(
                    tag: 'gallery_${widget.urls[i]}'),
                errorBuilder: (c, e, s) => const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.broken_image_outlined,
                          color: Colors.white54, size: 48),
                      SizedBox(height: 8),
                      Text('图片加载失败',
                          style: TextStyle(color: Colors.white54)),
                    ],
                  ),
                ),
              );
            },
            loadingBuilder: (context, event) => const Center(
              child: CircularProgressIndicator(color: Colors.white54),
            ),
          ),
          SafeArea(
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const Spacer(),
                Text(
                  '${_index + 1}/$total',
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
                IconButton(
                  tooltip: '保存图片',
                  onPressed: _downloading ? null : _download,
                  icon: _downloading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.download, color: Colors.white),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 打开图片灯箱（多图可左右滑动）
void openImageGallery(BuildContext context, List<String> urls,
    {int initialIndex = 0}) {
  if (urls.isEmpty) return;
  Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ImageGalleryPage(
        urls: urls,
        initialIndex: initialIndex,
      ),
    ),
  );
}

/// 打开单图灯箱
void openImagePreview(BuildContext context, String url) {
  openImageGallery(context, [url]);
}

/// 图片网格：展示全部图片，点击进入灯箱（可左右滑动）
class ImageGrid extends StatelessWidget {
  final List<String> urls;
  final double maxSize;
  final int columns;
  final bool gore;
  final bool blur;
  final VoidCallback? onTapAny;

  const ImageGrid({
    super.key,
    required this.urls,
    this.maxSize = 96,
    this.columns = 3,
    this.gore = false,
    this.blur = false,
    this.onTapAny,
  });

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < urls.length; i++)
          GestureDetector(
            onTap: onTapAny ??
                () => openImageGallery(context, urls, initialIndex: i),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                children: [
                  if (blur)
                    RepaintBoundary(
                      child: ImageFiltered(
                        imageFilter:
                            ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9),
                        child: Transform.scale(
                          scale: 1.2,
                          child: NetImage(
                            url: urls[i],
                            width: maxSize,
                            height: maxSize,
                            cacheWidth: (maxSize * 2).round(),
                          ),
                        ),
                      ),
                    )
                  else
                    NetImage(
                      url: urls[i],
                      width: maxSize,
                      height: maxSize,
                      cacheWidth: (maxSize * 3).round(),
                    ),
                  if (gore)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding:
                            const EdgeInsets.symmetric(vertical: 2),
                        color: AppColors.goreBg,
                        child: const Text(
                          '4000+',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 10, color: AppColors.goreText),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
