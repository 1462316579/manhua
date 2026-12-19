import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class ReportApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  // 举报对接后端留言管理（gbook）
  static Future<bool> submitReport({
    required String targetType,
    required String targetId,
    required String reason,
    required String description,
  }) async {
    try {
      final content = [
        '[举报]',
        '类型: $targetType',
        '目标ID: $targetId',
        '原因: $reason',
        if (description.trim().isNotEmpty) '补充: ${description.trim()}',
      ].join('\n');

      final res = await http.post(
        Uri.parse('$baseUrl/gbook/submit'),
        body: {'content': content},
      ).timeout(_timeout);
      if (res.statusCode != 200) return false;
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return (json['code'] ?? 0) == 1;
    } catch (_) {
      return false;
    }
  }
}

class ReportBottomSheet extends StatefulWidget {
  final String targetType;
  final String targetId;
  final ValueChanged<String>? onSuccess;

  const ReportBottomSheet({
    super.key,
    required this.targetType,
    required this.targetId,
    this.onSuccess,
  });

  static Future<void> show(
    BuildContext context, {
    required String targetType,
    required String targetId,
    ValueChanged<String>? onSuccess,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.45),
      builder: (_) => ReportBottomSheet(
        targetType: targetType,
        targetId: targetId,
        onSuccess: onSuccess,
      ),
    );
  }

  @override
  State<ReportBottomSheet> createState() => _ReportBottomSheetState();
}

class _ReportBottomSheetState extends State<ReportBottomSheet> {
  final List<String> _reasons = ['色情低俗', '广告骚扰', '政治敏感', '侵权抄袭', '其他'];
  String? _selectedReason;
  final TextEditingController _descController = TextEditingController();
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
    _descController.dispose();
    super.dispose();
  }

  bool get _canSubmit => _selectedReason != null && !_submitting;

  Future<void> _handleSubmit() async {
    if (!_canSubmit) return;
    setState(() => _submitting = true);

    final ok = await ReportApiService.submitReport(
      targetType: widget.targetType,
      targetId: widget.targetId,
      reason: _selectedReason!,
      description: _descController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (ok) {
      Navigator.pop(context);
      widget.onSuccess?.call(_selectedReason!);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('举报已提交，感谢您的反馈'), duration: Duration(milliseconds: 1200)),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('提交失败，请稍后重试'), duration: Duration(milliseconds: 1200)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 10, 16, bottomPadding > 0 ? 12 : 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: const Color(0xFFDCDCDC), borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 18),
              const Text('举报', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: Color(0xFF1A1A1A))),
              const SizedBox(height: 14),
              ..._reasons.map((reason) => _buildReasonRow(reason)),
              const SizedBox(height: 14),
              Container(
                height: 96,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                decoration: BoxDecoration(color: const Color(0xFFF6F6F6), borderRadius: BorderRadius.circular(10)),
                child: Column(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _descController,
                        maxLines: null,
                        expands: true,
                        maxLength: 20,
                        inputFormatters: [LengthLimitingTextInputFormatter(20)],
                        style: const TextStyle(fontSize: 15, color: Color(0xFF222222)),
                        decoration: const InputDecoration(
                          hintText: '补充说明（选填，最多 20 字）',
                          hintStyle: TextStyle(fontSize: 15, color: Color(0xFF888888)),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          counterText: '',
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Text('${_descController.text.length}/20', style: const TextStyle(fontSize: 12.5, color: Color(0xFF777777))),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _canSubmit ? _handleSubmit : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: double.infinity,
                  height: 48,
                  decoration: BoxDecoration(
                    color: _canSubmit ? const Color(0xFFF5C644) : const Color(0xFFF8E5A2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: _submitting
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1A1A1A)))
                      : Text(
                          '提交',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: _canSubmit ? const Color(0xFF1A1A1A) : const Color(0xFF9A8964),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReasonRow(String reason) {
    final isSelected = _selectedReason == reason;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _selectedReason = reason),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? const Color(0xFFF5C644) : Colors.transparent,
                border: Border.all(color: isSelected ? const Color(0xFFF5C644) : const Color(0xFF777777), width: 1.6),
              ),
              child: isSelected ? const Icon(Icons.check, size: 13, color: Colors.white) : null,
            ),
            const SizedBox(width: 12),
            Text(reason, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Color(0xFF222222))),
          ],
        ),
      ),
    );
  }
}
