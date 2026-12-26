import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'session.dart';

class ApiException implements Exception {
  final String code;
  final String message;
  ApiException(this.code, this.message);
  @override
  String toString() => message;
}

const Map<String, String> _errorMap = {
  'missing_argument': '缺少必需参数',
  'error_token': '登录已失效，请重新登录',
  'system_error': '系统错误，请稍后重试',
  'too_many_requests': '请求过于频繁，请 10 分钟后再试',
  'rate_limited': '发送过于频繁，请稍后再试',
  'error_password': '账号或密码错误',
  'mismatch_pw': '两次输入的密码不一致',
  'error_pw': '密码格式不正确',
  'email_exist': '该邮箱已被注册',
  'email_unexist': '邮箱不存在或未注册',
  'error_verification_code': '验证码错误或已失效',
  'error_email': '邮箱格式错误，需为 QQ 邮箱',
  'error_qq_email': 'QQ 邮箱格式错误（5-12 位数字@qq.com）',
  'error_type': '参数类型错误',
  'error_receiver': '接收者不存在',
  'error_msg_id': '消息不存在或无权访问',
  'too_short_message': '消息内容不能为空',
  'too_long_message': '消息过长',
  'warn': '内容触发敏感词',
  'blocked': '存在拉黑关系，无法发送',
  'no_permission': '没有权限执行此操作',
  'auth_required': '登录后才能发言',
  'resource_not_found': '资源不存在',
  'muted': '你已被禁言',
  'account_banned': '账号不可用',
  'error_file': '图片格式不支持（仅 jpg/png/gif/webp）',
  'too_big_file': '图片超过 10 MB',
  'error_uid': '用户不存在',
  'error_bid': '动态不存在',
  'content_too_long': '内容过长',
  'content_too_short': '内容不能为空',
  'title_too_long': '标题过长',
  'title_too_short': '标题过短',
  'blog_deleted': '动态已删除',
  'copyright_required': '请选择版权类型',
  'tag_required': '请至少添加一个标签',
  'Not found': '接口不存在',
  'Method not allowed': '请求方法不允许',
};

String translateError(String? code) {
  if (code == null || code.isEmpty) return '未知错误';
  return _errorMap[code] ?? code;
}

class Api {
  static const String base = 'https://api.ottohub.cn';
  static const String chatBase = 'https://api-chat.ottohub.cn';
  static const String chatWsUrl = 'wss://api-chat.ottohub.cn/ws';

  static Future<Map<String, dynamic>> _parse(http.Response res) async {
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(res.body);
      data = decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      data = {'status': 'error', 'message': 'system_error'};
    }
    if (data['status'] == 'success') return data;
    throw ApiException(
      '${data['message'] ?? 'system_error'}',
      translateError('${data['message'] ?? 'system_error'}'),
    );
  }

  static Future<Map<String, dynamic>> _req(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    String? token,
    bool useChat = false,
    String? chatToken,
  }) async {
    var url = '${useChat ? chatBase : base}$path';
    final q = <String, String>{};
    final b = <String, dynamic>{};
    if (query != null) {
      query.forEach((k, v) {
        if (v != null) q[k] = '$v';
      });
    }
    if (body != null) b.addAll(body);
    if (token != null && token.isNotEmpty) {
      if (method == 'GET') {
        q['token'] = token;
      } else {
        b['token'] = token;
      }
    }
    if (q.isNotEmpty) {
      url = '$url?${Uri(queryParameters: q).query}';
    }
    final headers = {'Accept': 'application/json'};
    if (chatToken != null && chatToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $chatToken';
    }
    if (body != null || token != null) {
      headers['Content-Type'] = 'application/json';
    }
    late http.Response res;
    final uri = Uri.parse(url);
    final payload = (body != null || token != null)
        ? jsonEncode(b)
        : null;

    Future<http.Response> send() async {
      switch (method) {
        case 'POST':
          return http.post(uri, headers: headers, body: payload);
        case 'PATCH':
          return http.patch(uri, headers: headers, body: payload);
        case 'DELETE':
          return http.delete(uri, headers: headers, body: payload);
        default:
          return http.get(uri, headers: headers);
      }
    }

    const timeout = Duration(seconds: 12);
    try {
      res = await send().timeout(timeout);
    } catch (_) {
      if (method == 'GET') {
        await Future.delayed(const Duration(milliseconds: 250));
        try {
          res = await send().timeout(timeout);
        } catch (_) {
          throw ApiException('network_error', '网络连接失败，请稍后重试');
        }
      } else {
        throw ApiException('network_error', '网络连接失败，请稍后重试');
      }
    }
    if (res.statusCode >= 500 && method == 'GET') {
      await Future.delayed(const Duration(milliseconds: 250));
      try {
        res = await send().timeout(timeout);
      } catch (_) {}
    }
    return _parse(res);
  }

  // ---------- Auth ----------
  static Future<Map<String, dynamic>> login(String account, String pw) {
    return _req('POST', '/api/auth/login',
        body: {'uid_email': account, 'pw': pw});
  }

  static Future<Map<String, dynamic>> register(
      String email, String code, String pw, String confirmPw) {
    return _req('POST', '/api/auth/register', body: {
      'email': email,
      'register_verification_code': code,
      'pw': pw,
      'confirm_pw': confirmPw,
    });
  }

  static Future<Map<String, dynamic>> sendRegisterCode(String email) {
    return _req('POST', '/api/auth/register/verification-code',
        body: {'email': email});
  }

  // ---------- IM ----------
  static Future<Map<String, dynamic>> conversations(
      {int offset = 0, int num = 12}) {
    return _req('GET', '/api/im/conversations',
        query: {'offset': offset, 'num': num, 'if_time_desc': 1},
        token: session.token);
  }

  static Future<Map<String, dynamic>> conversationMessages(
      int friendUid, int offset, int num,
      {bool timeDesc = true}) {
    return _req(
      'GET',
      '/api/im/conversations/$friendUid/messages',
      query: {
        'offset': offset,
        'num': num,
        'if_time_desc': timeDesc ? 1 : 0,
      },
      token: session.token,
    );
  }

  static Future<Map<String, dynamic>> sendMessage(int receiver, String message) {
    return _req('POST', '/api/im/messages',
        body: {'receiver': receiver, 'message': message},
        token: session.token);
  }

  static Future<Map<String, dynamic>> readMessage(int msgId) {
    return _req('PATCH', '/api/im/messages/$msgId/read',
        body: {'token': session.token});
  }

  static Future<void> deleteImMessage(int msgId) async {
    await _req('DELETE', '/api/im/messages/$msgId',
        body: {'token': session.token});
  }

  // ---------- User ----------
  static Future<Map<String, dynamic>> getUser(int uid) async {
    final res = await _req('GET', '/api/user/$uid');
    if (res['data'] is Map<String, dynamic>) {
      return res['data'] as Map<String, dynamic>;
    }
    return res;
  }

  // ---------- Profile ----------
  static Future<Map<String, dynamic>> profile() {
    return _req('GET', '/api/profile', token: session.token);
  }

  // ---------- Blog ----------
  static Future<List<BlogItem>> blogLatest(int offset, int num) async {
    final res = await _req('GET', '/api/blog/latest',
        query: {'offset': offset, 'num': num});
    final list = (res['blog_list'] as List?) ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(BlogItem.fromJson)
        .toList();
  }

  static Future<BlogItem> blogDetail(String bid) async {
    final res = await _req('GET', '/api/blog/$bid/detail',
        token: session.token);
    final data = res['data'] is Map<String, dynamic>
        ? res['data'] as Map<String, dynamic>
        : res;
    return BlogItem.fromJson(data);
  }

  static Future<List<CommentItem>> blogComments(
      String bid, int offset, int num,
      {String parentBcid = '0'}) async {
    final res = await _req(
      'GET',
      '/api/comment/blogs/$bid',
      query: {'parent_bcid': parentBcid, 'offset': offset, 'num': num},
      token: session.token,
    );
    final data = res['data'] is Map<String, dynamic>
        ? res['data'] as Map<String, dynamic>
        : res;
    final list = (data['comment_list'] as List?) ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(CommentItem.fromJson)
        .toList();
  }

  static Future<void> postComment(String bid, String content,
      {int parentBcid = 0}) async {
    await _req('POST', '/api/comment/blogs/$bid', body: {
      'token': session.token,
      'parent_bcid': parentBcid,
      'content': content
    });
  }

  static Future<void> blogLike(String bid) async {
    await _req('POST', '/api/blog/like/$bid',
        body: {'token': session.token});
  }

  static Future<List<BlogItem>> blogFavoriteList(int offset, int num) async {
    final res = await _req(
      'GET',
      '/api/blog/favorite-list',
      query: {'offset': offset, 'num': num},
      token: session.token,
    );
    final data = res['data'] is Map<String, dynamic>
        ? res['data'] as Map<String, dynamic>
        : res;
    final list = (data['blog_list'] as List?) ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(BlogItem.fromJson)
        .toList();
  }

  static Future<void> deleteBlogComment(String bcid) async {
    await _req('DELETE', '/api/comment/blog-comments/$bcid',
        body: {'token': session.token});
  }

  static Future<void> blogSubmit({
    required String title,
    required String content,
    String tag = '',
    int isGore = 0,
  }) async {
    final req = http.MultipartRequest(
        'POST', Uri.parse('$base/api/blog/submit'));
    req.fields['token'] = session.token;
    req.fields['title'] = title;
    req.fields['content'] = content;
    req.fields['blog_type'] = '0';
    req.fields['copyright_type'] = '0';
    req.fields['is_gore'] = '$isGore';
    if (tag.trim().isNotEmpty) req.fields['tag'] = tag;
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    await _parse(res);
  }

  static Future<void> blogFavorite(String bid) async {
    await _req('POST', '/api/blog/favorite/$bid',
        body: {'token': session.token});
  }

  // ---------- Chatroom ----------
  static Future<String> uploadImage(File file) async {
    final req = http.MultipartRequest(
        'POST', Uri.parse('$base/api/image/upload'));
    req.fields['token'] = session.token;
    req.files
        .add(await http.MultipartFile.fromPath('file_img', file.path));
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    final data = await _parse(res);
    final d = data['data'] is Map<String, dynamic>
        ? data['data'] as Map<String, dynamic>
        : data;
    final url = '${d['image_url'] ?? ''}';
    if (url.isEmpty) throw ApiException('upload_failed', '上传失败');
    return url;
  }

  static Future<void> chatDeleteMessage(String chatToken, int id) async {
    await _req('DELETE', '/api/messages/$id',
        useChat: true, chatToken: chatToken);
  }

  static Future<void> chatAdminDeleteMessage(String chatToken, int id) async {
    await _req('DELETE', '/api/admin/messages/$id',
        useChat: true, chatToken: chatToken);
  }

  static Future<void> chatBlock(String chatToken, int uid) async {
    await _req('POST', '/api/blocks',
        body: {'uid': uid}, useChat: true, chatToken: chatToken);
  }

  static Future<String> fetchSayText() async {
    final res = await http.get(Uri.parse('https://ulic.cc/say.txt'));
    // 该接口 text/plain 不带 charset，http 包会按 latin1 解码导致中文乱码
    try {
      return utf8.decode(res.bodyBytes);
    } catch (_) {
      return res.body;
    }
  }

  static Future<Map<String, dynamic>> chatExchange(String mainToken) {
    return _req('POST', '/api/auth/exchange',
        body: {'main_token': mainToken}, useChat: true);
  }

  static Future<List<Map<String, dynamic>>> chatBlocks(
      String chatToken) async {
    final res = await _req('GET', '/api/blocks',
        useChat: true, chatToken: chatToken);
    final data = res['data'] is Map<String, dynamic>
        ? res['data'] as Map<String, dynamic>
        : res;
    final list = (data['block_list'] as List?) ?? const [];
    return list.whereType<Map<String, dynamic>>().toList();
  }

  static Future<void> chatUnblock(String chatToken, int uid) async {
    await _req('DELETE', '/api/blocks/$uid',
        useChat: true, chatToken: chatToken);
  }

  static Future<List<ChatroomMessage>> chatMessages(
      {int limit = 50, int? beforeId}) async {
    final res = await _req(
      'GET',
      '/api/rooms/main/messages',
      query: {'limit': limit, if (beforeId != null) 'before_id': beforeId},
      useChat: true,
    );
    final data = res['data'] is Map<String, dynamic>
        ? res['data'] as Map<String, dynamic>
        : res;
    final list = (data['message_list'] as List?) ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ChatroomMessage.fromJson)
        .toList();
  }
}
