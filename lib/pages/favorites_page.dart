import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../app_colors.dart';
import '../markdown_utils.dart';
import '../models.dart';
import '../widgets/avatar.dart';
import '../widgets/markdown_text.dart';
import '../widgets/net_image.dart';
import 'blog_detail_page.dart';

/// 我的收藏（动态）
class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  final List<BlogItem> _items = [];
  final _scroll = ScrollController();
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
        _loadMore();
      }
    });
    _refresh();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final list = await Api.blogFavoriteList(0, 20);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(list);
        _hasMore = list.length >= 20;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    _loadingMore = true;
    try {
      final list = await Api.blogFavoriteList(_items.length, 20);
      if (!mounted) return;
      setState(() {
        _items.addAll(list);
        _hasMore = list.length >= 20;
      });
    } catch (_) {
    } finally {
      _loadingMore = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的收藏'),
        actions: [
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
              : _items.isEmpty
                  ? const EmptyView('还没有收藏的动态')
                  : RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView.separated(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: _items.length + (_hasMore ? 1 : 0),
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          if (i >= _items.length) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                ),
                              ),
                            );
                          }
                          final b = _items[i];
                          final name = b.username.isEmpty
                              ? 'UID ${b.uid}'
                              : b.username;
                          final text = stripImages(b.content);
                          final images = <String>[];
                          for (final u in [...b.thumbnails, ...extractImages(b.content)]) {
                            if (!images.contains(u)) images.add(u);
                          }
                          return InkWell(
                            onTap: () {
                              Navigator.of(context).push(CupertinoPageRoute(
                                builder: (_) => BlogDetailPage(blog: b),
                              ));
                            },
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                  16, 12, 16, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Avatar(
                                        url: b.avatarUrl,
                                        name: name,
                                        uid: b.uid,
                                        size: 36,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(name,
                                            style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600)),
                                      ),
                                      Text(b.time,
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.grey.shade500)),
                                    ],
                                  ),
                                  if (b.title.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(b.title,
                                        style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600)),
                                  ],
                                  if (text.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    MarkdownText(data: text, compact: true),
                                  ],
                                  if (images.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    _FavImageGrid(
                                      images: images,
                                      gore: b.isGore,
                                      onTap: () {
                                        Navigator.of(context).push(
                                            CupertinoPageRoute(
                                                builder: (_) => BlogDetailPage(
                                                    blog: b)));
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

/// 收藏列表里的图片：最多显示 9 张，超出显示 9+；点开进详情看全部
class _FavImageGrid extends StatelessWidget {
  final List<String> images;
  final VoidCallback onTap;
  final bool gore;

  const _FavImageGrid(
      {required this.images, required this.onTap, this.gore = false});

  @override
  Widget build(BuildContext context) {
    const size = 90.0;
    final show = images.take(9).toList();
    final hasMore = images.length > 9;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < show.length; i++)
          GestureDetector(
            onTap: onTap,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                children: [
                  if (gore)
                    RepaintBoundary(
                      child: ImageFiltered(
                      imageFilter:
                          ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Transform.scale(
                        scale: 1.2,
                        child: NetImage(
                          url: show[i],
                          width: size,
                          height: size,
                          cacheWidth: (size * 2).round(),
                        ),
                      ),
                    ),
                    )
                  else
                    NetImage(
                      url: show[i],
                      width: size,
                      height: size,
                      cacheWidth: (size * 2).round(),
                    ),
                  if (gore)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        color: AppColors.goreBg,
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        child: const Text('4000+',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 9, color: AppColors.goreText)),
                      ),
                    ),
                  if (hasMore && i == 8)
                    Container(
                      width: size,
                      height: size,
                      color: Colors.black45,
                      alignment: Alignment.center,
                      child: const Text(
                        '9+',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w600),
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
