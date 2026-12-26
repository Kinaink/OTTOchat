int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? 0}') ?? 0;
}

String _toStr(dynamic v) => '${v ?? ''}';

class Conversation {
  final int uid;
  final String username;
  final String avatarUrl;
  final String lastMessage;
  final String lastTime;
  final int unread;

  const Conversation({
    required this.uid,
    required this.username,
    required this.avatarUrl,
    required this.lastMessage,
    required this.lastTime,
    required this.unread,
  });

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        uid: _toInt(j['uid']),
        username: _toStr(j['username'] ?? j['user_name']),
        avatarUrl: _toStr(j['avatar_url']),
        lastMessage: _toStr(j['last_message']),
        lastTime: _toStr(j['last_time']),
        unread: _toInt(j['new_message_num']),
      );
}

class ImMessage {
  final int msgId;
  final int sender;
  final int receiver;
  final String content;
  final String time;
  final int isRead;
  final String senderName;
  final String senderAvatarUrl;
  final String receiverName;
  final String receiverAvatarUrl;

  ImMessage({
    required this.msgId,
    required this.sender,
    required this.receiver,
    required this.content,
    required this.time,
    required this.isRead,
    required this.senderName,
    required this.senderAvatarUrl,
    required this.receiverName,
    required this.receiverAvatarUrl,
  });

  factory ImMessage.fromJson(Map<String, dynamic> j) => ImMessage(
        msgId: _toInt(j['msg_id'] ?? j['id']),
        sender: _toInt(j['sender']),
        receiver: _toInt(j['receiver']),
        content: _toStr(j['content'] ?? j['message']),
        time: _toStr(j['time']),
        isRead: _toInt(j['is_read']),
        senderName: _toStr(j['sender_name']),
        senderAvatarUrl: _toStr(j['sender_avatar_url']),
        receiverName: _toStr(j['receiver_name']),
        receiverAvatarUrl: _toStr(j['receiver_avatar_url']),
      );
}

class BlogItem {
  final String bid;
  final int uid;
  final String title;
  final String content;
  final String time;
  final int likeCount;
  final int favoriteCount;
  final int commentCount;
  final int viewCount;
  final String username;
  final String avatarUrl;
  final List<String> thumbnails;
  final int ifLike;
  final int ifFavorite;
  final bool isGore;
  final int blogType;

  const BlogItem({
    required this.bid,
    required this.uid,
    required this.title,
    required this.content,
    required this.time,
    required this.likeCount,
    required this.favoriteCount,
    required this.commentCount,
    required this.viewCount,
    required this.username,
    required this.avatarUrl,
    required this.thumbnails,
    required this.ifLike,
    required this.ifFavorite,
    required this.isGore,
    required this.blogType,
  });

  factory BlogItem.fromJson(Map<String, dynamic> j) => BlogItem(
        bid: _toStr(j['bid']),
        uid: _toInt(j['uid']),
        title: _toStr(j['title']),
        content: _toStr(j['content']),
        time: _toStr(j['time']),
        likeCount: _toInt(j['like_count']),
        favoriteCount: _toInt(j['favorite_count']),
        commentCount: _toInt(j['comment_count']),
        viewCount: _toInt(j['view_count']),
        username: _toStr(j['username'] ?? j['user_name']),
        avatarUrl: _toStr(j['avatar_url']),
        thumbnails: ((j['thumbnails'] as List?) ?? const [])
            .map((e) => '$e')
            .where((e) => e.isNotEmpty)
            .toList(),
        ifLike: _toInt(j['if_like']),
        ifFavorite: _toInt(j['if_favorite']),
        isGore: _toInt(j['is_gore']) == 1,
        blogType: _toInt(j['blog_type']),
      );
}

class CommentItem {
  final String bcid;
  final String content;
  final String username;
  final String avatarUrl;
  final String time;
  final int uid;
  final int parentBcid;
  final int childCommentNum;
  final int ifMyComment;
  final List<CommentItem> children;

  const CommentItem({
    required this.bcid,
    required this.content,
    required this.username,
    required this.avatarUrl,
    required this.time,
    this.uid = 0,
    this.parentBcid = 0,
    this.childCommentNum = 0,
    this.ifMyComment = 0,
    this.children = const [],
  });

  factory CommentItem.fromJson(Map<String, dynamic> j) {
    final rawChildren = j['child_comments'];
    var children = <CommentItem>[];
    if (rawChildren is List) {
      children = rawChildren
          .whereType<Map<String, dynamic>>()
          .map(CommentItem.fromJson)
          .toList();
    }
    return CommentItem(
      bcid: _toStr(j['bcid']),
      content: _toStr(j['content']),
      username: _toStr(j['username'] ?? j['user_name']),
      avatarUrl: _toStr(j['avatar_url']),
      time: _toStr(j['time']),
      uid: _toInt(j['uid']),
      parentBcid: _toInt(j['parent_bcid']),
      childCommentNum: _toInt(j['child_comment_num']),
      ifMyComment: _toInt(j['if_my_comment']),
      children: children,
    );
  }
}

class ChatroomMessage {
  final int id;
  final int uid;
  final String username;
  final String content;
  final String createdAt;
  final String avatarUrl;
  final String replyUsername;
  final String replyContent;
  final int replyId;
  final bool isLocal;

  const ChatroomMessage({
    required this.id,
    required this.uid,
    required this.username,
    required this.content,
    required this.createdAt,
    this.avatarUrl = '',
    this.replyUsername = '',
    this.replyContent = '',
    this.replyId = 0,
    this.isLocal = false,
  });

  factory ChatroomMessage.fromJson(Map<String, dynamic> j) {
    final reply = j['reply'];
    var rUser = '';
    var rContent = '';
    var rId = 0;
    if (reply is Map) {
      rUser = _toStr(reply['username'] ?? reply['sender_name']);
      rContent = _toStr(reply['content']);
      rId = _toInt(reply['id']);
    }
    return ChatroomMessage(
      id: _toInt(j['id']),
      uid: _toInt(j['uid']),
      username:
          _toStr(j['username'] ?? j['sender_name'] ?? 'UID ${j['uid'] ?? ''}'),
      content: _toStr(j['content']),
      createdAt: _toStr(j['created_at']),
      avatarUrl: _toStr(j['avatar_url']),
      replyUsername: rUser,
      replyContent: rContent,
      replyId: rId,
    );
  }
}
