import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _ctrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final content = _ctrl.text.trim();
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请输入反馈内容')));
      return;
    }
    setState(() => _submitting = true);
    try {
      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/gbook/submit'),
        body: {'content': content},
      ).timeout(const Duration(seconds: ApiConfig.timeoutSeconds));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((json['msg'] ?? (ok ? '提交成功' : '提交失败')).toString())));
      if (ok) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('提交失败，请检查网络')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF111111) : Colors.white;
    final cardBg = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF7F7F7);
    final textColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    final hintColor = isDark ? const Color(0xFF8E8E93) : const Color(0xFF999999);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.chevron_left, color: textColor, size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text('意见反馈', style: TextStyle(color: textColor, fontSize: 18, fontWeight: FontWeight.w800)),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(10)),
              child: TextField(
                controller: _ctrl,
                maxLines: 8,
                style: TextStyle(color: textColor, fontSize: 15),
                decoration: InputDecoration(
                  hintText: '请输入您的意见或问题反馈...',
                  hintStyle: TextStyle(color: hintColor),
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _submitting ? null : _submit,
              child: Container(
                height: 48,
                width: double.infinity,
                decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(10)),
                alignment: Alignment.center,
                child: _submitting
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF1A1A1A)))
                    : const Text('提交反馈', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF1A1A1A))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
