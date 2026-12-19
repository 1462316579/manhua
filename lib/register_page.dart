import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  bool _loadingConfig = true;
  bool _sendingCode = false;
  bool _agreed = false;

  bool _smsEnabled = false;
  bool _emailEnabled = false;

  static const String _baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _showTip(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1200)));
  }

  Future<void> _loadConfig() async {
    try {
      final res = await http.get(Uri.parse('$_baseUrl/v1/user/register_config')).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? {}) as Map;
        final sms = (data['sms'] ?? {}) as Map;
        final email = (data['email'] ?? {}) as Map;
        setState(() {
          _smsEnabled = sms['enabled'] == true;
          _emailEnabled = email['enabled'] == true;
          _loadingConfig = false;
        });
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _loadingConfig = false);
  }

  Future<void> _sendCode() async {
    final isSms = _smsEnabled;
    final account = isSms ? _phoneController.text.trim() : _emailController.text.trim();
    if (account.isEmpty) {
      _showTip(isSms ? '请先输入手机号' : '请先输入邮箱');
      return;
    }
    setState(() => _sendingCode = true);
    try {
      final res = await http.post(Uri.parse('$_baseUrl/v1/user/send_code'), body: {
        'type': isSms ? 'sms' : 'email',
        'account': account,
      }).timeout(_timeout);
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      _showTip((json['msg'] ?? '已发送').toString());
    } catch (_) {
      _showTip('发送失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _handleRegister() async {
    final username = _accountController.text.trim();
    final password = _passwordController.text.trim();
    final confirm = _confirmController.text.trim();
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();
    final code = _codeController.text.trim();

    if (username.isEmpty) { _showTip('请输入账号'); return; }
    if (password.isEmpty) { _showTip('请输入密码'); return; }
    if (confirm.isEmpty) { _showTip('请确认密码'); return; }
    if (password != confirm) { _showTip('两次密码不一致'); return; }
    if (_smsEnabled && phone.isEmpty) { _showTip('请输入手机号'); return; }
    if (_emailEnabled && email.isEmpty) { _showTip('请输入邮箱'); return; }
    if ((_smsEnabled || _emailEnabled) && code.isEmpty) { _showTip('请输入验证码'); return; }
    if (!_agreed) { _showTip('请先阅读并同意《用户协议》'); return; }

    setState(() => _submitting = true);
    try {
      final body = <String, String>{
        'user_name': username,
        'user_pwd': password,
        'user_pwd2': confirm,
      };
      if (_smsEnabled) {
        body['phone'] = phone;
        body['phone_code'] = code;
      }
      if (_emailEnabled) {
        body['email'] = email;
        body['email_code'] = code;
      }
      final res = await http.post(Uri.parse('$_baseUrl/v1/user/register'), body: body).timeout(_timeout);
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      final msg = (json['msg'] ?? (ok ? '注册成功' : '注册失败')).toString();
      if (!mounted) return;
      if (ok) {
        Navigator.pop(context, true);
      } else {
        _showTip(msg);
      }
    } catch (_) {
      if (mounted) _showTip('注册失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showUserAgreement() async {
    showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644))));
    String content = '暂无用户协议内容';
    try {
      final res = await http.get(Uri.parse('$_baseUrl/v1/system/disclaimer')).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? {}) as Map;
        final text = (data['disclaimer'] ?? '').toString().trim();
        if (text.isNotEmpty) content = text;
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.pop(context);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('用户协议', style: TextStyle(fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(child: Text(content, style: const TextStyle(height: 1.5, color: Color(0xFF555555)))),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('我知道了', style: TextStyle(color: Color(0xFFE5B83B))))],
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

    final needCode = _smsEnabled || _emailEnabled;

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
                    Text('Hello!', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: titleColor, height: 1.1)),
                    const SizedBox(height: 12),
                    Text('欢迎注册栗子漫画', style: TextStyle(fontSize: 19.5, fontWeight: FontWeight.w600, color: subTitleColor)),
                  ],
                ),
              ),
              const SizedBox(height: 42),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: _loadingConfig
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 30),
                        child: Center(child: CircularProgressIndicator(color: Color(0xFFF5C644))),
                      )
                    : Column(
                        children: [
                          _buildField(_accountController, '请输入账号', textColor, hintColor, lineColor),
                          const SizedBox(height: 24),
                          _buildPasswordField(_passwordController, '请输入密码', _obscurePassword, () => setState(() => _obscurePassword = !_obscurePassword), textColor, hintColor, lineColor),
                          const SizedBox(height: 24),
                          _buildPasswordField(_confirmController, '请再次输入密码', _obscureConfirm, () => setState(() => _obscureConfirm = !_obscureConfirm), textColor, hintColor, lineColor),
                          if (_smsEnabled) ...[
                            const SizedBox(height: 24),
                            _buildField(_phoneController, '请输入手机号', textColor, hintColor, lineColor, keyboardType: TextInputType.phone),
                          ],
                          if (_emailEnabled) ...[
                            const SizedBox(height: 24),
                            _buildField(_emailController, '请输入邮箱', textColor, hintColor, lineColor, keyboardType: TextInputType.emailAddress),
                          ],
                          if (needCode) ...[
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                Expanded(child: _buildField(_codeController, '请输入验证码', textColor, hintColor, lineColor, keyboardType: TextInputType.number)),
                                const SizedBox(width: 12),
                                GestureDetector(
                                  onTap: _sendingCode ? null : _sendCode,
                                  child: Text(
                                    _sendingCode ? '发送中...' : '获取验证码',
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFFE5B83B)),
                                  ),
                                ),
                              ],
                            ),
                          ],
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
                          border: Border.all(color: _agreed ? const Color(0xFFF5C644) : const Color(0xFF999999), width: 1.5),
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
                              recognizer: TapGestureRecognizer()..onTap = _showUserAgreement,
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
                  onTap: _submitting ? null : _handleRegister,
                  child: Container(
                    height: 52,
                    width: double.infinity,
                    decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(10)),
                    alignment: Alignment.center,
                    child: _submitting
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF1A1A1A)))
                        : const Text('立即注册', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1A1A1A))),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Text('已有账号? 立即登录', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: hintColor)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField(TextEditingController controller, String hint, Color textColor, Color hintColor, Color lineColor, {TextInputType? keyboardType}) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: TextStyle(fontSize: 16, color: textColor),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 16, color: hintColor),
        border: UnderlineInputBorder(borderSide: BorderSide(color: lineColor, width: 1)),
        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: lineColor, width: 1)),
        focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFF5C644), width: 1.2)),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        isDense: true,
      ),
    );
  }

  Widget _buildPasswordField(TextEditingController controller, String hint, bool obscure, VoidCallback toggle, Color textColor, Color hintColor, Color lineColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            obscureText: obscure,
            style: TextStyle(fontSize: 16, color: textColor),
            decoration: InputDecoration(
              hintText: hint,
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
          onTap: toggle,
          child: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: hintColor),
        ),
      ],
    );
  }
}
