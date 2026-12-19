import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class ChangePasswordBottomSheet extends StatefulWidget {
  const ChangePasswordBottomSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.45),
      builder: (_) => const ChangePasswordBottomSheet(),
    );
  }

  @override
  State<ChangePasswordBottomSheet> createState() => _ChangePasswordBottomSheetState();
}

class _ChangePasswordBottomSheetState extends State<ChangePasswordBottomSheet> {
  final TextEditingController _oldController = TextEditingController();
  final TextEditingController _newController = TextEditingController();
  bool _submitting = false;
  bool _showOld = false;
  bool _showNew = false;

  @override
  void dispose() {
    _oldController.dispose();
    _newController.dispose();
    super.dispose();
  }

  Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  Future<void> _handleConfirm() async {
    final oldPwd = _oldController.text.trim();
    final newPwd = _newController.text.trim();

    if (oldPwd.isEmpty) {
      _showTip('请输入旧密码');
      return;
    }
    if (newPwd.isEmpty) {
      _showTip('请输入新密码');
      return;
    }
    if (newPwd.length < 6) {
      _showTip('新密码至少6位');
      return;
    }
    if (oldPwd == newPwd) {
      _showTip('新密码不能与旧密码相同');
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/v1/user/password'),
        headers: _authHeaders(),
        body: {
          'old_password': oldPwd,
          'new_password': newPwd,
        },
      ).timeout(const Duration(seconds: 10));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      final msg = (json['msg'] ?? (ok ? '密码修改成功' : '密码修改失败')).toString();
      if (!mounted) return;
      setState(() => _submitting = false);
      if (ok) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1200)),
        );
      } else {
        _showTip(msg);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showTip('密码修改失败，请稍后重试');
    }
  }

  void _showTip(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1000)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 10, 16, bottomPadding > 0 ? 12 : 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCDCDC),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                '修改密码',
                style: TextStyle(fontSize: 18.5, fontWeight: FontWeight.w800, color: Color(0xFF222222)),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _oldController,
                obscureText: !_showOld,
                cursorColor: const Color(0xFFF5C644),
                cursorWidth: 2.0,
                style: const TextStyle(fontSize: 16, color: Color(0xFF222222)),
                decoration: InputDecoration(
                  hintText: '请输入旧密码',
                  hintStyle: const TextStyle(fontSize: 16, color: Color(0xFF999999)),
                  border: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
                  enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
                  focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
                  contentPadding: const EdgeInsets.symmetric(vertical: 16),
                  isDense: true,
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _showOld = !_showOld),
                    icon: Icon(_showOld ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: const Color(0xFF999999), size: 20),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _newController,
                obscureText: !_showNew,
                cursorColor: const Color(0xFFF5C644),
                cursorWidth: 2.0,
                style: const TextStyle(fontSize: 16, color: Color(0xFF222222)),
                decoration: InputDecoration(
                  hintText: '请输入新密码（至少6位）',
                  hintStyle: const TextStyle(fontSize: 16, color: Color(0xFF999999)),
                  border: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
                  enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
                  focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
                  contentPadding: const EdgeInsets.symmetric(vertical: 16),
                  isDense: true,
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _showNew = !_showNew),
                    icon: Icon(_showNew ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: const Color(0xFF999999), size: 20),
                  ),
                ),
              ),
              const SizedBox(height: 26),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _submitting ? null : _handleConfirm,
                child: Container(
                  width: double.infinity,
                  height: 48,
                  decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: _submitting
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF222222)))
                      : const Text('确认', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: Color(0xFF222222))),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
