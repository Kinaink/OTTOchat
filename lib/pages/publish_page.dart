import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../app_colors.dart';
import '../widgets/avatar.dart';

/// 发布动态
class PublishPage extends StatefulWidget {
  const PublishPage({super.key});

  @override
  State<PublishPage> createState() => _PublishPageState();
}

class _PublishPageState extends State<PublishPage> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _tags = TextEditingController();
  final List<File> _files = [];
  final List<String> _urls = [];
  bool _uploading = false;
  bool _submitting = false;
  bool _gore = false;
  String _error = '';

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_uploading) return;
    if (_files.length >= 9) {
      showToast(context, '最多 9 张图');
      return;
    }
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final file = File(picked.path);
      final url = await Api.uploadImage(file);
      if (!mounted) return;
      setState(() {
        _files.add(file);
        _urls.add(url);
      });
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    final text = _content.text.trim();
    if (title.isEmpty) {
      setState(() => _error = '请填写标题');
      return;
    }
    if (title.length > 100) {
      setState(() => _error = '标题过长');
      return;
    }
    if (text.isEmpty && _urls.isEmpty) {
      setState(() => _error = '请填写内容或添加图片');
      return;
    }
    var content = text;
    for (final url in _urls) {
      content += (content.isEmpty ? '' : '\n') + '![]($url)';
    }
    if (content.length > 10000) {
      setState(() => _error = '内容过长');
      return;
    }
    final tags = _tags.text
        .split(RegExp(r'[,，\s]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (tags.length > 10) {
      setState(() => _error = '标签最多 10 个');
      return;
    }
    setState(() {
      _submitting = true;
      _error = '';
    });
    try {
      await Api.blogSubmit(
        title: title,
        content: content,
        tag: tags.isEmpty ? '' : '[${tags.map((e) => '"${e.replaceAll('"', '\\"')}"').join(',')}]',
        isGore: _gore ? 1 : 0,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('发布动态'),
        actions: [
          TextButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('发布'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: '标题',
              hintText: '写个标题',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _content,
            minLines: 6,
            maxLines: 20,
            decoration: const InputDecoration(
              hintText: '说点什么…（支持 Markdown）',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          _ImageTray(
            files: _files,
            onRemove: (i) => setState(() {
              _files.removeAt(i);
              _urls.removeAt(i);
            }),
            onAdd: _pickImage,
            uploading: _uploading,
            max: 9,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tags,
            decoration: const InputDecoration(
              labelText: '标签（可选，逗号分隔）',
              hintText: '例如：日常, 摄影',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Text('分级',
                  style: TextStyle(fontSize: 13, color: AppColors.textSub)),
              const SizedBox(width: 12),
              _GoreButton(
                label: '8+',
                active: !_gore,
                onTap: () => setState(() => _gore = false),
              ),
              const SizedBox(width: 8),
              _GoreButton(
                label: '4000+',
                active: _gore,
                onTap: () => setState(() => _gore = true),
              ),
            ],
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
            ),
        ],
      ),
    );
  }
}

class _GoreButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _GoreButton(
      {required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.primaryTint : AppColors.placeholder,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: active ? AppColors.primary : Colors.transparent),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: active ? AppColors.primary : AppColors.textSub,
            fontWeight: active ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

class _ImageTray extends StatelessWidget {
  final List<File> files;
  final void Function(int) onRemove;
  final VoidCallback onAdd;
  final bool uploading;
  final int max;

  const _ImageTray({
    required this.files,
    required this.onRemove,
    required this.onAdd,
    required this.uploading,
    required this.max,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < files.length; i++)
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  files[i],
                  width: 72,
                  height: 72,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: 72,
                    height: 72,
                    color: const Color(0xFFF0F0F0),
                    child: const Icon(Icons.broken_image_outlined,
                        color: Colors.black26),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                child: GestureDetector(
                  onTap: () => onRemove(i),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close,
                        size: 13, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        if (files.length < max)
          GestureDetector(
            onTap: uploading ? null : onAdd,
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFFF0F0F0),
                borderRadius: BorderRadius.circular(8),
              ),
              child: uploading
                  ? const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Icon(Icons.add_a_photo_outlined,
                      color: Colors.grey.shade500),
            ),
          ),
      ],
    );
  }
}
