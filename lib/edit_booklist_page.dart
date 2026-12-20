import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'booklist_detail_page.dart' show BookListComic;

class EditBookListPage extends StatefulWidget {
  final String bookListId;
  final String initialName;
  final String initialDesc;
  final bool initialPublic;
  final List<BookListComic> comics;
  final String? initialCoverComicId;

  const EditBookListPage({
    super.key,
    required this.bookListId,
    required this.initialName,
    required this.initialDesc,
    this.initialPublic = true,
    required this.comics,
    this.initialCoverComicId,
  });

  @override
  State<EditBookListPage> createState() => _EditBookListPageState();
}

class _EditBookListPageState extends State<EditBookListPage> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late bool _isPublic;
  String? _selectedCoverComicId;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _descController = TextEditingController(text: widget.initialDesc);
    _isPublic = widget.initialPublic;
    _selectedCoverComicId = widget.initialCoverComicId;
    _descController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  Future<void> _handleSave() async {
    final name = _nameController.text.trim();
    final desc = _descController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请输入漫单名称'), duration: Duration(milliseconds: 1000)));
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/v1/user/booklist/update'),
        headers: _authHeaders(),
        body: {
          'id': widget.bookListId,
          'booklist_id': widget.bookListId,
          'name': name,
          'description': desc,
          'is_public': _isPublic ? '1' : '0',
          'isPublic': _isPublic ? '1' : '0',
          'cover_comic_id': _selectedCoverComicId ?? '',
          'coverComicId': _selectedCoverComicId ?? '',
        },
      ).timeout(const Duration(seconds: 8));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      final msg = (json['msg'] ?? (ok ? '保存成功' : '保存失败')).toString();
      if (!mounted) return;
      setState(() => _submitting = false);
      if (ok) {
        Navigator.pop(context, {
          'name': name,
          'description': desc,
          'isPublic': _isPublic,
          'coverComicId': _selectedCoverComicId,
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('保存失败，请稍后重试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _nameController,
                      maxLines: 1,
                      style: const TextStyle(fontSize: 16, color: Color(0xFF222222)),
                      decoration: const InputDecoration(
                        hintText: '请输入漫单名称',
                        hintStyle: TextStyle(fontSize: 16, color: Color(0xFF999999)),
                        border: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
                        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
                        focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFF5C644), width: 1.2)),
                        contentPadding: EdgeInsets.symmetric(vertical: 14),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildDescriptionBox(),
                    const SizedBox(height: 20),
                    const Text('选择封面', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF222222))),
                    const SizedBox(height: 12),
                    _buildCoverSelector(),
                    const SizedBox(height: 20),
                    _buildPrivacyRow(),
                    const SizedBox(height: 20),
                    _buildSaveButton(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return SizedBox(
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 4,
            child: IconButton(
              icon: const Icon(Icons.chevron_left, size: 28, color: Color(0xFF222222)),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          const Text('编辑漫单', style: TextStyle(fontSize: 18.5, fontWeight: FontWeight.w800, color: Color(0xFF222222))),
        ],
      ),
    );
  }

  Widget _buildDescriptionBox() {
    return Container(
      height: 120,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(9)),
      child: Column(
        children: [
          Expanded(
            child: TextField(
              controller: _descController,
              maxLines: null,
              expands: true,
              maxLength: 128,
              inputFormatters: [LengthLimitingTextInputFormatter(128)],
              style: const TextStyle(fontSize: 16, color: Color(0xFF222222), height: 1.45),
              decoration: const InputDecoration(
                hintText: '请输入简介（选填）',
                hintStyle: TextStyle(fontSize: 16, color: Color(0xFF999999)),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                counterText: '',
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: Text('${_descController.text.length}/128', style: const TextStyle(fontSize: 13.5, color: Color(0xFF777777))),
          ),
        ],
      ),
    );
  }

  Widget _buildCoverSelector() {
    if (widget.comics.isEmpty) {
      return const Text('暂无可选封面，请先添加漫画', style: TextStyle(fontSize: 13.5, color: Color(0xFF999999)));
    }

    return SizedBox(
      height: 106,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: widget.comics.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final comic = widget.comics[index];
          final isSelected = _selectedCoverComicId == comic.id;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedCoverComicId = isSelected ? null : comic.id;
              });
            },
            child: Container(
              width: 78,
              height: 106,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: isSelected ? Border.all(color: const Color(0xFFF5C644), width: 2.5) : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  comic.cover.isNotEmpty
                      ? Image.network(comic.cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEEEEEE)))
                      : Container(color: const Color(0xFFEEEEEE)),
                  if (isSelected)
                    Center(
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.9),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Icon(Icons.check, size: 18, color: Color(0xFF222222)),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPrivacyRow() {
    return Row(
      children: [
        _buildRadioOption('公开', _isPublic, () => setState(() => _isPublic = true)),
        const SizedBox(width: 30),
        _buildRadioOption('私密', !_isPublic, () => setState(() => _isPublic = false)),
      ],
    );
  }

  Widget _buildRadioOption(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: selected ? const Color(0xFFF5C644) : const Color(0xFF777777), width: selected ? 1.8 : 1.4),
            ),
            alignment: Alignment.center,
            child: selected ? Container(width: 9, height: 9, decoration: const BoxDecoration(color: Color(0xFFF5C644), shape: BoxShape.circle)) : null,
          ),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF222222))),
        ],
      ),
    );
  }

  Widget _buildSaveButton() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _submitting ? null : _handleSave,
      child: Container(
        width: double.infinity,
        height: 46,
        decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(10)),
        alignment: Alignment.center,
        child: _submitting
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF222222)))
            : const Text('保存', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: Color(0xFF222222))),
      ),
    );
  }
}
