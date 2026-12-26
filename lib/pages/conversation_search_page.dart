import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../models.dart';
import '../remark_store.dart';
import '../widgets/avatar.dart';
import 'chat_page.dart';

/// 本地搜索联系人（用户名 / 备注 / UID，支持正则）
class ConversationSearchPage extends StatefulWidget {
  final List<Conversation> items;

  const ConversationSearchPage({super.key, required this.items});

  @override
  State<ConversationSearchPage> createState() => _ConversationSearchPageState();
}

class _ConversationSearchPageState extends State<ConversationSearchPage> {
  final _ctrl = TextEditingController();
  List<Conversation> _results = [];

  @override
  void initState() {
    super.initState();
    RemarkStore.load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _search(String q) {
    final query = q.trim();
    setState(() {
      if (query.isEmpty) {
        _results = [];
        return;
      }
      RegExp? re;
      try {
        re = RegExp(query, caseSensitive: false);
      } catch (_) {
        _results = [];
        return;
      }
      _results = widget.items.where((c) {
        final remark = RemarkStore.get(c.uid);
        final hay = '${c.username} $remark ${c.uid}';
        return re!.hasMatch(hay);
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          onChanged: _search,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: '搜索用户名',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            contentPadding: EdgeInsets.symmetric(horizontal: 8),
          ),
        ),
      ),
      body: _results.isEmpty
          ? const SizedBox.shrink()
          : ListView.separated(
              itemCount: _results.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, indent: 72),
              itemBuilder: (context, i) {
                final c = _results[i];
                final remark = RemarkStore.get(c.uid);
                final title = remark.isNotEmpty
                    ? remark
                    : (c.username.isEmpty ? 'UID ${c.uid}' : c.username);
                return ListTile(
                  leading:
                      Avatar(url: c.avatarUrl, name: c.username, uid: c.uid),
                  title: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w500)),
                  subtitle: Text(
                    'UID ${c.uid}${c.lastMessage.isNotEmpty ? ' · ${c.lastMessage}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(fontSize: 12, color: AppColors.textSub),
                  ),
                  onTap: () {
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => ChatPage(
                        friendUid: c.uid,
                        friendName: c.username,
                        friendAvatar: c.avatarUrl,
                      ),
                    ));
                  },
                );
              },
            ),
    );
  }
}
