import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../app_colors.dart';
import '../markdown_utils.dart';
import '../models.dart';
import '../widgets/avatar.dart';
import '../widgets/markdown_text.dart';
import 'blog_detail_page.dart';
import 'publish_page.dart';
import 'image_preview_page.dart';

class MomentsPage extends StatefulWidget {
  const MomentsPage({super.key});

  @override
  State<MomentsPage> createState() => _MomentsPageState();
}

class _MomentsPageState extends State<MomentsPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final List<BlogItem> _items = [];
  final _scroll = ScrollController();
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String _error = '';
  bool _showTop = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
        _loadMore();
      }
      final top = _scroll.position.pixels > 800;
      if (top != _showTop && mounted) setState(() => _showTop = top);
    });
    _refresh();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _openPublish() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const PublishPage()),
    );
    if (ok == true && mounted) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final list = await Api.blogLatest(0, 20);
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
      final list = await Api.blogLatest(_items.length, 20);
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
    super.build(context);
    // 自适应底部安全区 + 底栏胶囊高度（58）+ 底栏外边距（10）+ 间隔（14）− FAB 默认边距（16）
    final bottomSafe = MediaQuery.of(context).viewPadding.bottom;
    return Scaffold(
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: bottomSafe + 66),
        child: FloatingActionButton(
          onPressed: _openPublish,
          tooltip: '发布动态',
          shape: const CircleBorder(),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 4,
          child: const Icon(Icons.add, size: 28),
        ),
      ),
      appBar: AppBar(
        title: const Text('动态'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '刷新',
            onPressed: _refresh,
          ),
        ],
      ),
      body: Stack(
        children: [
          _loading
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
                  child: _items.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 140),
                            EmptyView('暂时没有动态'),
                          ],
                        )
                      : ListView.separated(
                          controller: _scroll,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(bottom: 110),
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
                            return _BlogCard(blog: _items[i]);
                          },
                        ),
                ),
          Positioned(
            right: 12,
            top: 8,
            child: IgnorePointer(
              ignoring: !_showTop,
              child: AnimatedScale(
                scale: _showTop ? 1 : 0.6,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: _showTop ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: GestureDetector(
                    onTap: () {
                      if (_scroll.hasClients) {
                        _scroll.animateTo(
                          0,
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOutCubic,
                        );
                      }
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          )
                        ],
                      ),
                      child: const Icon(Icons.vertical_align_top,
                          color: AppColors.primary, size: 20),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlogCard extends StatelessWidget {
  final BlogItem blog;

  const _BlogCard({required this.blog});

  @override
  Widget build(BuildContext context) {
    final name = blog.username.isEmpty ? 'UID ${blog.uid}' : blog.username;
    final text = stripImages(blog.content);
    final images = <String>[];
    for (final u in [...blog.thumbnails, ...extractImages(blog.content)]) {
      if (!images.contains(u)) images.add(u);
    }
    void openDetail() {
      Navigator.of(context).push(CupertinoPageRoute(
        builder: (_) => BlogDetailPage(blog: blog),
      ));
    }

    return InkWell(
      onTap: openDetail,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Avatar(
                  url: blog.avatarUrl,
                  name: name,
                  uid: blog.uid,
                  size: 40,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                      Text(blog.time,
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey.shade500)),
                    ],
                  ),
                ),
              ],
            ),
            if (blog.title.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      blog.title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (blog.isGore) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppColors.goreBg,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text('4000+',
                          style: TextStyle(
                              fontSize: 10, color: AppColors.goreText)),
                    ),
                  ],
                ],
              ),
            ],
            if (text.isNotEmpty) ...[
              const SizedBox(height: 4),
              MarkdownText(
                data: text,
                compact: true,
              ),
            ],
            if (images.isNotEmpty) ...[
              const SizedBox(height: 8),
              ImageGrid(
                urls: images,
                maxSize: 100,
                gore: blog.isGore,
                blur: blog.isGore,
                onTapAny: blog.isGore ? openDetail : null,
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.favorite_border,
                    size: 15, color: Colors.grey.shade500),
                const SizedBox(width: 3),
                Text('${blog.likeCount}',
                    style:
                        TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                const SizedBox(width: 14),
                Icon(Icons.chat_bubble_outline,
                    size: 15, color: Colors.grey.shade500),
                const SizedBox(width: 3),
                Text('${blog.commentCount}',
                    style:
                        TextStyle(fontSize: 12, color: Colors.grey.shade500)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
