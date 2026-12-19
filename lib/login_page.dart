import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'auth_service.dart';
import 'register_page.dart';

// ============================================================================
// 登录页面 (LoginPage)
// ============================================================================

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _accountController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _agreed = false;
  bool _obscurePassword = true;
  bool _submitting = false;

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final account = _accountController.text.trim();
    final password = _passwordController.text.trim();

    if (account.isEmpty) {
      _showTip('请输入账号');
      return;
    }
    if (password.isEmpty) {
      _showTip('请输入密码');
      return;
    }
    if (!_agreed) {
      _showTip('请先阅读并同意《用户协议》');
      return;
    }

    setState(() => _submitting = true);
    try {
      final result = await AuthService.login(username: account, password: password);
      if (!mounted) return;
      if (result.ok) {
        Navigator.pop(context, true);
      } else {
        _showTip(result.message);
      }
    } catch (_) {
      if (!mounted) return;
      _showTip('登录失败，请检查网络或账号密码');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showTip(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1200)),
    );
  }

  Future<String> _fetchDisclaimer() async {
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/v1/system/disclaimer'))
          .timeout(const Duration(seconds: ApiConfig.timeoutSeconds));
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? {}) as Map;
        final text = (data['disclaimer'] ?? '').toString().trim();
        if (text.isNotEmpty) return text;
      }
    } catch (_) {}
    return '暂无用户协议内容';
  }

  Future<void> _showUserAgreement() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644))),
    );
    final content = await _fetchDisclaimer();
    if (!mounted) return;
    Navigator.pop(context); // close loading
    _showAgreementDialog('用户协议', content);
  }

  void _showAgreementDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(
          child: Text(content, style: const TextStyle(height: 1.5, color: Color(0xFF555555))),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('我知道了', style: TextStyle(color: Color(0xFFE5B83B))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColors = isDark
        ? const [Color(0xFF2A2414), Color(0xFF1A1712), Color(0xFF111111), Color(0xFF111111)]
        : const [Color(0xFFFFF1BE), Color(0xFFFFF8E1), Color(0xFFFFFFFF), Color(0xFFFFFFFF)];
    final titleColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF1A1A1A);
    final subTitleColor = isDark ? const Color(0xFFD8D8D8) : const Color(0xFF333333);
    final hintColor = isDark ? const Color(0xFF8E8E93) : const Color(0xFF999999);
    final textColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    final lineColor = isDark ? const Color(0xFF3A3A3C) : const Color(0xFFE5E5E5);
    final helperColor = isDark ? const Color(0xFFAAAAAA) : const Color(0xFF777777);
    final backColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    final baseBg = isDark ? const Color(0xFF111111) : Colors.white;

    return Scaffold(
      backgroundColor: baseBg,
      resizeToAvoidBottomInset: true,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: bgColors,
            stops: const [0.0, 0.25, 0.42, 1.0],
          ),
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.only(top: topPadding + 6, bottom: 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.pop(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Icon(Icons.chevron_left, size: 30, color: backColor),
                ),
              ),
              const SizedBox(height: 28),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello!',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: titleColor,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '欢迎登录栗子漫画',
                      style: TextStyle(
                        fontSize: 19.5,
                        fontWeight: FontWeight.w600,
                        color: subTitleColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 42),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(
                  children: [
                    TextField(
                      controller: _accountController,
                      keyboardType: TextInputType.text,
                      style: TextStyle(fontSize: 16, color: textColor),
                      decoration: InputDecoration(
                        hintText: '请输入邮箱/账号',
                        hintStyle: TextStyle(fontSize: 16, color: hintColor),
                        border: UnderlineInputBorder(borderSide: BorderSide(color: lineColor, width: 1)),
                        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: lineColor, width: 1)),
                        focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFF5C644), width: 1.2)),
                        contentPadding: const EdgeInsets.symmetric(vertical: 14),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            style: TextStyle(fontSize: 16, color: textColor),
                            decoration: InputDecoration(
                              hintText: '请输入密码',
                              hintStyle: TextStyle(fontSize: 16, color: hintColor),
                              border: UnderlineInputBorder(borderSide: BorderSide(color: lineColor, width: 1)),
                              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: lineColor, width: 1)),
                              focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFF5C644), width: 1.2)),
                              contentPadding: const EdgeInsets.symmetric(vertical: 14),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        GestureDetector(
                          onTap: () => _showTip('请联系管理员重置密码'),
                          child: const Text(
                            '忘记密码',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFE5B83B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: () => setState(() => _agreed = !_agreed),
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _agreed ? const Color(0xFFF5C644) : Colors.transparent,
                          border: Border.all(
                            color: _agreed ? const Color(0xFFF5C644) : const Color(0xFF999999),
                            width: 1.5,
                          ),
                        ),
                        child: _agreed ? const Icon(Icons.check, size: 12, color: Colors.white) : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: TextStyle(fontSize: 13.5, color: helperColor, fontWeight: FontWeight.w500),
                          children: [
                            const TextSpan(text: '我已阅读并同意 '),
                            TextSpan(
                              text: '《用户协议》',
                              style: const TextStyle(color: Color(0xFFE5B83B)),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () { _showUserAgreement(); },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: GestureDetector(
                  onTap: _submitting ? null : _handleLogin,
                  child: Container(
                    height: 52,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5C644),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: _submitting
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF1A1A1A)),
                          )
                        : const Text(
                            '立即登录',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1A1A1A)),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: GestureDetector(
                  onTap: () async {
                    final ok = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(builder: (_) => const RegisterPage()),
                    );
                    if (ok == true && mounted) {
                      _showTip('注册成功，请登录');
                    }
                  },
                  child: Text(
                    '还没有账号? 立即注册',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: hintColor),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
