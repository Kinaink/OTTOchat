import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_colors.dart';

/// 通用 Markdown 文本（入参应已剥除图片语法）
class MarkdownText extends StatelessWidget {
  final String data;
  final bool compact;

  const MarkdownText({super.key, required this.data, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final fs = compact ? 14.0 : 15.0;
    return MarkdownBody(
      data: data,
      shrinkWrap: true,
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(fontSize: fs, height: 1.5, color: Colors.grey.shade800),
        h1: TextStyle(fontSize: fs + 6, fontWeight: FontWeight.w700),
        h2: TextStyle(fontSize: fs + 4, fontWeight: FontWeight.w700),
        h3: TextStyle(fontSize: fs + 2, fontWeight: FontWeight.w600),
        code: TextStyle(
          fontSize: fs - 2,
          backgroundColor: const Color(0xFFF3F3F3),
          color: AppColors.textMain,
        ),
        blockquoteDecoration: const BoxDecoration(
          border: Border(left: BorderSide(color: Color(0xFFCCCCCC), width: 3)),
        ),
        a: const TextStyle(color: AppColors.primary),
      ),
      onTapLink: (text, href, title) {
        if (href == null || href.isEmpty) return;
        launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
      },
    );
  }
}
