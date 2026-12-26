/// Markdown/图片辅助：从动态/评论内容中提取图片、剥除图片语法、识别"@用户"伪图片链接
library;

final RegExp _mdImage = RegExp(r'!\[([^\]]*)\]\((https?://[^)\s]+)\)');
final RegExp _bareImage =
    RegExp(r'https?://[^\s)]+\.(?:png|jpe?g|gif|webp)(?:\?[^\s)]*)?',
        caseSensitive: false);
final RegExp _profileLike =
    RegExp(r'^https?://(?:www\.)?ottohub\.cn/u/(\d+)', caseSensitive: false);
final RegExp _imgHost = RegExp(r'^https?://img\.ottohub\.cn/', caseSensitive: false);

/// 是否资料链接（站点把 @用户 写成 ![](https://ottohub.cn/u/uid)）
bool _isProfileLink(String url) => _profileLike.hasMatch(url);

/// 提取内容中的图片地址（Markdown 图片 + 裸图片链接；排除 @用户 资料链接）
List<String> extractImages(String content) {
  final urls = <String>[];
  final s = content;
  for (final m in _mdImage.allMatches(s)) {
    final u = (m.group(2) ?? '').trim();
    if (u.isEmpty || _isProfileLink(u)) continue;
    if (!urls.contains(u)) urls.add(u);
  }
  // 剥掉 md 图片后的剩余文本里找裸链接
  final rest = s.replaceAll(_mdImage, '');
  for (final m in _bareImage.allMatches(rest)) {
    final u = m.group(0)!;
    if (_isProfileLink(u)) continue;
    if (!urls.contains(u)) urls.add(u);
  }
  return urls;
}

/// 剥除图片语法与图片链接，只留下可给 Markdown 渲染的文本
String stripImages(String content) {
  var t = content;
  t = t.replaceAllMapped(_mdImage, (m) {
    final alt = (m.group(1) ?? '').trim();
    final url = (m.group(2) ?? '').trim();
    final pm = _profileLike.firstMatch(url);
    if (pm != null) {
      final uid = pm.group(1) ?? '';
      var label = alt.isEmpty ? '@$uid' : alt;
      if (!label.startsWith('@')) label = '@$label';
      return '[$label]($url)';
    }
    return '';
  });
  // 裸的图片链接（含站点图片床）
  t = t.replaceAllMapped(_bareImage, (m) {
    final u = m.group(0)!;
    if (_isProfileLink(u)) return u;
    return '';
  });
  return t.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// 内容是否只包含图片（用于判断气泡里是否还需要显示文本）
bool isOnlyImages(String content) => stripImages(content).isEmpty;

/// 图片 URL 是否属于可展示的站点图片床
bool isOttoImageHost(String url) => _imgHost.hasMatch(url);
