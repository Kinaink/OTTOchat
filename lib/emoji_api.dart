import 'dart:convert';

import 'package:http/http.dart' as http;

import 'emoji_store.dart';
import 'session.dart';

class EmojiApiException implements Exception {
  final String message;

  const EmojiApiException(this.message);

  @override
  String toString() => message;
}

/// 表情市场后端（PHP + SQLite，部署在 https://ulic.cc/core/emoji/）
class EmojiApi {
  static const String baseUrl = 'https://ulic.cc/core/emoji/api.php';

  static Never _fail(String message, {int? status}) {
    switch (message) {
      case 'invalid_uid':
        throw const EmojiApiException('UID 无效');
      case 'missing_token':
      case 'error_token':
      case 'forbidden':
        throw const EmojiApiException('登录状态已失效，请重新登录');
      case 'not_found':
        throw const EmojiApiException('表情包不存在或已下架');
      case 'too_many_packs':
        throw const EmojiApiException('发布的图集数量已达上限');
      case 'too_many_stickers':
        throw const EmojiApiException('图集内表情数量超出上限');
      case 'empty_stickers':
        throw const EmojiApiException('请至少选择一张表情图片');
      case 'invalid_stickers':
        throw const EmojiApiException('表情图片链接无效');
      case 'empty_title':
        throw const EmojiApiException('请填写图集标题');
      case 'title_too_long':
        throw const EmojiApiException('标题太长了');
      case 'desc_too_long':
        throw const EmojiApiException('描述太长了');
      default:
        throw EmojiApiException(status == 500 ? '服务器繁忙，请稍后再试' : '请求失败');
    }
  }

  static Map<String, dynamic> _decode(http.Response res) {
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw const EmojiApiException('服务器返回异常');
    }
    if (data is! Map<String, dynamic>) {
      throw const EmojiApiException('服务器返回异常');
    }
    if (data['status'] != 'success') {
      final msg = '${data['message'] ?? 'error'}';
      _fail(msg, status: res.statusCode);
    }
    return data;
  }

  static Future<http.Response> _send(Future<http.Response> Function() fn) async {
    try {
      return await fn().timeout(const Duration(seconds: 15));
    } catch (e) {
      if (e is EmojiApiException) rethrow;
      throw const EmojiApiException('网络连接失败，请稍后重试');
    }
  }

  static Future<List<Map<String, dynamic>>> list(
      {int offset = 0, int limit = 20, String q = ''}) async {
    final uri = Uri.parse(baseUrl).replace(queryParameters: {
      'action': 'list',
      'offset': '$offset',
      'limit': '$limit',
      if (q.trim().isNotEmpty) 'q': q.trim(),
    });
    final res = await _send(() => http.get(uri));
    final data = _decode(res);
    return ((data['data'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  static Future<EmojiPack> get(int id) async {
    final res = await _send(() => http.post(
          Uri.parse(baseUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'action': 'get',
            'id': id,
            'uid': session.uid,
            'token': session.token,
          }),
        ));
    final data = _decode(res);
    return EmojiPack.fromJson(
        (data['data'] is Map<String, dynamic>) ? data['data'] : data);
  }

  static Future<List<Map<String, dynamic>>> mine() async {
    final res = await _send(() => http.post(
          Uri.parse(baseUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'action': 'mine',
            'uid': session.uid,
            'token': session.token,
          }),
        ));
    final data = _decode(res);
    return ((data['data'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  static Future<int> create({
    required String title,
    String desc = '',
    required List<String> stickers,
    bool published = true,
  }) async {
    final res = await _send(() => http.post(
          Uri.parse(baseUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'action': 'create',
            'uid': session.uid,
            'token': session.token,
            'title': title,
            'description': desc,
            'stickers': stickers,
            'published': published ? 1 : 0,
            'author_name': session.username,
          }),
        ));
    final data = _decode(res);
    return int.tryParse('${data['id'] ?? 0}') ?? 0;
  }

  static Future<void> update({
    required int id,
    String? title,
    String? desc,
    List<String>? stickers,
    bool? published,
  }) async {
    final res = await _send(() => http.post(
          Uri.parse(baseUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'action': 'update',
            'uid': session.uid,
            'token': session.token,
            'id': id,
            'author_name': session.username,
            if (title != null) 'title': title,
            if (desc != null) 'description': desc,
            if (stickers != null) 'stickers': stickers,
            if (published != null) 'published': published ? 1 : 0,
          }),
        ));
    _decode(res);
  }

  static Future<void> delete(int id) async {
    final res = await _send(() => http.post(
          Uri.parse(baseUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'action': 'delete',
            'uid': session.uid,
            'token': session.token,
            'id': id,
          }),
        ));
    _decode(res);
  }
}
