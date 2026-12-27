import 'package:flutter/services.dart';

const MethodChannel _pickerChannel = MethodChannel('ottochat/filepicker');

/// 用系统文件管理器选择图片（不走相册 App / 安全相册），返回缓存后的本地路径
Future<List<String>> pickImagePaths({bool multiple = false}) async {
  try {
    final res =
        await _pickerChannel.invokeMethod('pickImages', {'multiple': multiple});
    if (res is List) {
      return res.map((e) => '$e').toList();
    }
  } catch (_) {}
  return const [];
}

Future<String?> pickImagePath() async {
  final list = await pickImagePaths();
  return list.isEmpty ? null : list.first;
}
