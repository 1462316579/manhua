import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class BookListApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: 8);

  static Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static Future<(bool, String)> createBookList({
    required String name,
    required String description,
    required bool isPublic,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/v1/user/booklist'),
        headers: _authHeaders(),
        body: {
          'name': name,
          'title': name,
          'description': description,
          'intro': description,
          'is_public': isPublic ? '1' : '0',
          'isPublic': isPublic ? '1' : '0',
        },
      ).timeout(_timeout);
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      final msg = (json['msg'] ?? (ok ? '创建成功' : '创建失败')).toString();
      return (ok, msg);
    } catch (e) {
      return (false, '创建失败：$e');
    }
  }
}

class CreateBookListPage extends StatefulWidget {
  const CreateBookListPage({super.key});

  @override
  State<CreateBookListPage> createState() => _CreateBookListPageState();
}

class _CreateBookListPageState extends State<CreateBookListPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  bool _isPublic = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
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

  Future<void> _handleCreate() async {
    final name = _nameController.text.trim();
    final desc = _descController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入漫单名称'), duration: Duration(milliseconds: 1000)),
      );
      return;
    }

    setState(() => _submitting = true);
    final (ok, msg) = await BookListApiService.createBookList(name: name, description: desc, isPublic: _isPublic);
    if (!mounted) return;
    setState(() => _submitting = false);

    if (ok) {
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg.isNotEmpty ? msg : '漫单创建成功'), duration: const Duration(milliseconds: 1000)),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg.isNotEmpty ? msg : '创建失败，请稍后重试'), duration: const Duration(milliseconds: 1200)),
      );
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
                    const SizedBox(height: 18),
                    _buildPrivacyRow(),
                    const SizedBox(height: 20),
                    _buildCreateButton(),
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
          const Text('新建漫单', style: TextStyle(fontSize: 18.5, fontWeight: FontWeight.w800, color: Color(0xFF222222))),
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

  Widget _buildPrivacyRow() {
    return Row(
      children: [
        _buildRadioOption(label: '公开', selected: _isPublic, onTap: () => setState(() => _isPublic = true)),
        const SizedBox(width: 30),
        _buildRadioOption(label: '私密', selected: !_isPublic, onTap: () => setState(() => _isPublic = false)),
      ],
    );
  }

  Widget _buildRadioOption({required String label, required bool selected, required VoidCallback onTap}) {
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

  Widget _buildCreateButton() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _submitting ? null : _handleCreate,
      child: Container(
        width: double.infinity,
        height: 46,
        decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(10)),
        alignment: Alignment.center,
        child: _submitting
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF222222)))
            : const Text('创建', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: Color(0xFF222222))),
      ),
    );
  }
}
