import 'dart:io';

import 'package:flutter/material.dart';
import '../image_source.dart';

import '../api.dart';
import '../app_colors.dart';
import '../markdown_utils.dart';
import '../models.dart';
import '../widgets/avatar.dart';
import '../widgets/net_image.dart';
import '../widgets/sticker_panel.dart';
import 'emoji_market_page.dart';
import '../widgets/markdown_text.dart';
import 'image_preview_page.dart';

class BlogDetailPage extends StatefulWidget {
  final BlogItem blog;

  const BlogDetailPage({super.key, required this.blog});

  @override
  State<BlogDetailPage> createState() => _BlogDetailPageState();
}

class _BlogDetailPageState extends State<BlogDetailPage> {
  late BlogItem _blog;
  final List<CommentItem> _comments = [];
  final Map<String, List<CommentItem>> _children = {};
  final Set<String> _expanded = {};
  final Set<String> _childrenLoading = {};
  final List<File?> _commentFiles = [];
  final List<String> _commentUrls = [];
  final _commentCtrl = TextEditingController();

  bool _loadingComments = true;
  bool _posting = false;
  bool _liking = false;
  bool _favoriting = false;
  bool _uploading = false;
  String _commentError = '';
  String _replyRootBcid = '';
  String _replyName = '';
  bool _showStickers = false;

  @override
  void initState() {
    super.initState();
    _blog = widget.blog;
    _loadDetail();
    _loadComments();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    try {
      final detail = await Api.blogDetail(_blog.bid);
      if (!mounted) return;
      setState(() => _blog = detail);
    } catch (_) {}
  }

  Future<void> _loadComments() async {
    if (mounted) {
      setState(() {
        _loadingComments = true;
        _commentError = '';
      });
    }
    try {
      final list = await Api.blogComments(_blog.bid, 0, 30);
      if (!mounted) return;
      setState(() {
        _comments
          ..clear()
          ..addAll(list);
        _children.clear();
        _loadingComments = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _commentError = '$e';
        _loadingComments = false;
      });
    }
  }

  BlogItem _copyBlog({
    int? likeCount,
    int? ifLike,
    int? favoriteCount,
    int? ifFavorite,
    int? commentCount,
  }) {
    return BlogItem(
      bid: _blog.bid,
      uid: _blog.uid,
      title: _blog.title,
      content: _blog.content,
      time: _blog.time,
      likeCount: likeCount ?? _blog.likeCount,
      favoriteCount: favoriteCount ?? _blog.favoriteCount,
      commentCount: commentCount ?? _blog.commentCount,
      viewCount: _blog.viewCount,
      username: _blog.username,
      avatarUrl: _blog.avatarUrl,
      thumbnails: _blog.thumbnails,
      ifLike: ifLike ?? _blog.ifLike,
      ifFavorite: ifFavorite ?? _blog.ifFavorite,
      isGore: _blog.isGore,
      blogType: _blog.blogType,
    );
  }

  Future<void> _toggleLike() async {
    if (_liking) return;
    _liking = true;
    final wasLiked = _blog.ifLike == 1;
    setState(() {
      _blog = _copyBlog(
        likeCount: _blog.likeCount + (wasLiked ? -1 : 1),
        ifLike: wasLiked ? 0 : 1,
      );
    });
    try {
      await Api.blogLike(_blog.bid);
    } catch (e) {
      if (mounted) {
        setState(() {
          _blog = _copyBlog(
            likeCount: _blog.likeCount + (wasLiked ? 1 : -1),
            ifLike: wasLiked ? 1 : 0,
          );
        });
        showToast(context, '$e');
      }
    } finally {
      _liking = false;
    }
  }

  Future<void> _toggleFavorite() async {
    if (_favoriting) return;
    _favoriting = true;
    final wasFaved = _blog.ifFavorite == 1;
    setState(() {
      _blog = _copyBlog(
        favoriteCount: _blog.favoriteCount + (wasFaved ? -1 : 1),
        ifFavorite: wasFaved ? 0 : 1,
      );
    });
    try {
      await Api.blogFavorite(_blog.bid);
      if (mounted) {
        showToast(context, wasFaved ? '已取消收藏' : '已收藏');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _blog = _copyBlog(
            favoriteCount: _blog.favoriteCount + (wasFaved ? 1 : -1),
            ifFavorite: wasFaved ? 1 : 0,
          );
        });
        showToast(context, '$e');
      }
    } finally {
      _favoriting = false;
    }
  }

  Future<void> _pickCommentImage() async {
    if (_uploading) return;
    final picked = await pickImagePath();
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final file = File(picked);
      final url = await Api.uploadImage(file);
      if (!mounted) return;
      setState(() {
        _commentFiles.add(file);
        _commentUrls.add(url);
      });
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Widget _commentImage(int i, {double? size, BoxFit? fit}) {
    final f = _commentFiles[i];
    if (f != null) {
      return Image.file(
        f,
        width: size,
        height: size,
        fit: fit,
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          color: const Color(0xFFF0F0F0),
        ),
      );
    }
    if (i < _commentUrls.length) {
      return NetImage(
        url: _commentUrls[i],
        width: size,
        height: size,
        fit: fit ?? BoxFit.cover,
        cacheWidth: size != null ? (size * 3).round() : null,
      );
    }
    return Container(
      width: size,
      height: size,
      color: const Color(0xFFF0F0F0),
    );
  }

  Future<void> _openMarket() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EmojiMarketPage()),
    );
  }

  Future<void> _postComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty && _commentUrls.isEmpty) {
      showToast(context, '请输入评论或添加图片');
      return;
    }
    var content = text;
    for (final url in _commentUrls) {
      content += (content.isEmpty ? '' : '\n') + '![]($url)';
    }
    if (content.length > 459) {
      showToast(context, '评论不能超过 459 字（含图片链接）');
      return;
    }
    setState(() => _posting = true);
    try {
      final parent = int.tryParse(_replyRootBcid) ?? 0;
      await Api.postComment(_blog.bid, content, parentBcid: parent);
      if (!mounted) return;
      _commentCtrl.clear();
      setState(() {
        _commentFiles.clear();
        _commentUrls.clear();
        _replyRootBcid = '';
        _replyName = '';
      });
      await _loadComments();
      await _loadDetail();
      if (mounted) showToast(context, '评论成功');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  Future<void> _loadChildren(CommentItem top) async {
    if (_childrenLoading.contains(top.bcid)) return;
    setState(() => _childrenLoading.add(top.bcid));
    try {
      final list = await Api.blogComments(_blog.bid, 0, 50, parentBcid: top.bcid);
      if (!mounted) return;
      setState(() {
        _children[top.bcid] = list;
        _expanded.add(top.bcid);
        _childrenLoading.remove(top.bcid);
      });
    } catch (_) {
      if (mounted) setState(() => _childrenLoading.remove(top.bcid));
    }
  }

  Future<void> _deleteComment(CommentItem c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除评论'),
        content: const Text('确定删除这条评论吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await Api.deleteBlogComment(c.bcid);
      if (!mounted) return;
      showToast(context, '已删除');
      await _loadComments();
      await _loadDetail();
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
  }

  void _setReply(String rootBcid, String name) {
    setState(() {
      _replyRootBcid = rootBcid;
      _replyName = name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final name = _blog.username.isEmpty ? 'UID ${_blog.uid}' : _blog.username;
    final text = stripImages(_blog.content);
    final images = <String>[];
    for (final u in [..._blog.thumbnails, ...extractImages(_blog.content)]) {
      if (!images.contains(u)) images.add(u);
    }
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('动态')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 20),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      Avatar(
                        url: _blog.avatarUrl,
                        name: name,
                        uid: _blog.uid,
                        size: 44,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name,
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600)),
                            Text(_blog.time,
                                style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade500)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_blog.title.isNotEmpty)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            _blog.title,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (_blog.isGore) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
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
                  ),
                if (text.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    child: MarkdownText(data: text),
                  ),
                if (images.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: ImageGrid(urls: images, maxSize: 100, gore: _blog.isGore),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Row(
                    children: [
                      _ActionButton(
                        icon: _blog.ifLike == 1
                            ? Icons.favorite
                            : Icons.favorite_border,
                        label: '${_blog.likeCount}',
                        color: _blog.ifLike == 1
                            ? Colors.redAccent
                            : Colors.grey.shade600,
                        onTap: _toggleLike,
                      ),
                      const SizedBox(width: 14),
                      _ActionButton(
                        icon: _blog.ifFavorite == 1
                            ? Icons.star
                            : Icons.star_border,
                        label: '${_blog.favoriteCount}',
                        color: _blog.ifFavorite == 1
                            ? const Color(0xFFFFB300)
                            : Colors.grey.shade600,
                        onTap: _toggleFavorite,
                      ),
                      const SizedBox(width: 14),
                      _ActionButton(
                        icon: Icons.chat_bubble_outline,
                        label: '${_blog.commentCount}',
                        color: Colors.grey.shade600,
                        onTap: () {},
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    '评论 ${_blog.commentCount}',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54),
                  ),
                ),
                if (_loadingComments)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                else if (_commentError.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_commentError,
                        style: const TextStyle(color: Colors.grey)),
                  )
                else if (_comments.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('还没有评论',
                        style: TextStyle(color: Colors.grey, fontSize: 13)),
                  )
                else
                  for (final c in _comments) ..._buildTopComment(c),
              ],
            ),
          ),
          if (_recordingReply())
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
              color: const Color(0xFFF0F4FF),
              child: Row(
                children: [
                  Expanded(
                    child: Text('回复 @$_replyName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54)),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() {
                      _replyRootBcid = '';
                      _replyName = '';
                    }),
                  ),
                ],
              ),
            ),
          if (_commentFiles.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              color: Colors.white,
              child: SizedBox(
                height: 72,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var i = 0; i < _commentFiles.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Stack(
                          children: [
                            GestureDetector(
                              onTap: () async {
                                await showDialog<void>(
                                  context: context,
                                  builder: (ctx) => Dialog(
                                    backgroundColor: Colors.black,
                                    insetPadding: const EdgeInsets.all(12),
                                    child: Stack(
                                      children: [
                                        InteractiveViewer(
                                          maxScale: 6,
                                          child: _commentImage(i,
                                              fit: BoxFit.contain),
                                        ),
                                        Positioned(
                                          right: 4,
                                          top: 4,
                                          child: IconButton(
                                            icon: const Icon(Icons.close,
                                                color: Colors.white),
                                            onPressed: () =>
                                                Navigator.pop(ctx),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: _commentImage(i,
                                    size: 64, fit: BoxFit.cover),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: GestureDetector(
                                onTap: () => setState(() {
                                  _commentFiles.removeAt(i);
                                  _commentUrls.removeAt(i);
                                }),
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.close,
                                      size: 14, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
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
                    onPick: (url) {
                      FocusScope.of(context).unfocus();
                      setState(() {
                        _commentUrls.add(url);
                        _commentFiles.add(null);
                        _showStickers = false;
                      });
                    },
                    onOpenMarket: _openMarket,
                  )
                : const SizedBox(width: double.infinity),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(6, 8, 8, 8),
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
                    tooltip: '添加图片',
                    onPressed: _uploading ? null : _pickCommentImage,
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
                      controller: _commentCtrl,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _postComment(),
                      decoration: InputDecoration(
                        hintText: _recordingReply() ? '回复 @$_replyName…' : '写评论…',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _posting ? null : _postComment,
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

  bool _recordingReply() => _replyRootBcid.isNotEmpty;

  List<Widget> _buildTopComment(CommentItem c) {
    final widgets = <Widget>[_commentRow(c, top: true)];
    if (c.childCommentNum > 0) {
      final expanded = _expanded.contains(c.bcid);
      final loading = _childrenLoading.contains(c.bcid);
      widgets.add(Padding(
        padding: const EdgeInsets.only(left: 54),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: expanded
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final child in (_children[c.bcid] ?? c.children))
                          _commentRow(child, top: false, rootBcid: c.bcid),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
            InkWell(
              onTap: () {
                if (expanded) {
                  setState(() => _expanded.remove(c.bcid));
                } else if (_children.containsKey(c.bcid)) {
                  setState(() => _expanded.add(c.bcid));
                } else {
                  _loadChildren(c);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      expanded
                          ? '收起'
                          : (loading
                              ? '加载中…'
                              : '展开 ${c.childCommentNum} 条回复'),
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.greyAction),
                    ),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(Icons.keyboard_arrow_down,
                          size: 16, color: AppColors.greyAction),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ));
    }
    return widgets;
  }

  Widget _commentRow(CommentItem c,
      {required bool top, String? rootBcid}) {
    final text = stripImages(c.content);
    final images = extractImages(c.content);
    final rBcid = rootBcid ?? c.bcid;
    return Padding(
      padding: EdgeInsets.fromLTRB(top ? 16 : 54, 6, 16, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(url: c.avatarUrl, name: c.username, size: top ? 30 : 24),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      c.username.isEmpty ? 'UID ${c.uid}' : c.username,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 6),
                    Text(c.time,
                        style: TextStyle(
                            fontSize: 10, color: Colors.grey.shade400)),
                  ],
                ),
                const SizedBox(height: 2),
                if (text.isNotEmpty) MarkdownText(data: text, compact: true),
                if (images.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  ImageGrid(urls: images, maxSize: 88),
                ],
                Row(
                  children: [
                    InkWell(
                      onTap: () => _setReply(rBcid, c.username.isEmpty
                          ? 'UID ${c.uid}'
                          : c.username),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 4),
                        child: Text('回复',
                            style: TextStyle(
                                fontSize: 12,
                                color: AppColors.greyAction)),
                      ),
                    ),
                    if (c.ifMyComment == 1) ...[
                      const SizedBox(width: 14),
                      InkWell(
                        onTap: () => _deleteComment(c),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 4),
                          child: Text('删除',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.greyAction)),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 13, color: color)),
          ],
        ),
      ),
    );
  }
}
