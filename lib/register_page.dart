import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  bool _loadingConfig = true;
  bool _phoneRequired = false;
  bool _emailRequired = false;
  bool _submitting = false;
  bool _sendingCode = false;
  int _countdown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/v1/user/register_config'))
          .timeout(const Duration(seconds: ApiConfig.timeoutSeconds));
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? {}) as Map;
        final phone = data['phone'] == true || data['phone'] == 1 || data['phone_register'] == true || data['phone_register'] == 1;
        final email = data['email'] == true || data['email'] == 1 || data['email_register'] == true || data['email_register'] == 1;
        if (!mounted) return;
        setState(() {
          _phoneRequired = phone;
          _emailRequired = !phone && email; // 与后端逻辑一致：手机号优先
          _loadingConfig = false;
        });
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _loadingConfig = false);
  }

  void _showTip(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1200)));
  }

  Future<void> _sendCode() async {
    if (_sendingCode || _countdown > 0) return;
    final ac = _phoneRequired ? 'phone' : 'email';
    final to = _phoneRequired ? _phoneCtrl.text.trim() : _emailCtrl.text.trim();
    if (to.isEmpty) {
      _showTip(_phoneRequired ? '请输入手机号' : '请输入邮箱');
      return;
    }
    setState(() => _sendingCode = true);
    try {
      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/v1/user/send_code'),
        body: {'ac': ac, 'to': to},
      ).timeout(const Duration(seconds: ApiConfig.timeoutSeconds));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      _showTip((json['msg'] ?? (ok ? '验证码已发送' : '发送失败')).toString());
      if (ok && mounted) {
        setState(() => _countdown = 60);
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!mounted) {
            t.cancel();
            return;
          }
          if (_countdown <= 1) {
            t.cancel();
            setState(() => _countdown = 0);
          } else {
            setState(() => _countdown -= 1);
          }
        });
      }
    } catch (_) {
      _showTip('发送失败，请检查网络');
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _submit() async {
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final code = _codeCtrl.text.trim();

    if (username.isEmpty) { _showTip('请输入用户名'); return; }
    if (password.isEmpty) { _showTip('请输入密码'); return; }
    if (_phoneRequired) {
      if (phone.isEmpty) { _showTip('请输入手机号'); return; }
      if (code.isEmpty) { _showTip('请输入验证码'); return; }
    }
    if (_emailRequired) {
      if (email.isEmpty) { _showTip('请输入邮箱'); return; }
      if (code.isEmpty) { _showTip('请输入验证码'); return; }
    }

    setState(() => _submitting = true);
    try {
      final body = <String, String>{
        'username': username,
        'password': password,
        'nickname': username,
        'code': code,
      };
      if (_phoneRequired) body['phone'] = phone;
      if (_emailRequired) body['email'] = email;

      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/v1/user/register'),
        body: body,
      ).timeout(const Duration(seconds: ApiConfig.timeoutSeconds));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      _showTip((json['msg'] ?? (ok ? '注册成功' : '注册失败')).toString());
      if (ok && mounted) Navigator.pop(context, true);
    } catch (_) {
      _showTip('注册失败，请检查网络');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF111111) : Colors.white;
    final titleColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF1A1A1A);
    final subTitleColor = isDark ? const Color(0xFFD8D8D8) : const Color(0xFF333333);
    final hintColor = isDark ? const Color(0xFF8E8E93) : const Color(0xFF999999);
    final textColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    final lineColor = isDark ? const Color(0xFF3A3A3C) : const Color(0xFFE5E5E5);

    InputDecoration deco(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: 16, color: hintColor),
      border: UnderlineInputBorder(borderSide: BorderSide(color: lineColor, width: 1)),
      enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: lineColor, width: 1)),
      focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFF5C644), width: 1.2)),
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
      isDense: true,
    );

    return Scaffold(
      backgroundColor: bg,
      body: SingleChildScrollView(
        padding: EdgeInsets.only(top: topPadding + 6, bottom: 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Icon(Icons.chevron_left, size: 30, color: titleColor),
              ),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('注册账号', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: titleColor, height: 1.1)),
                const SizedBox(height: 12),
                Text('欢迎加入栗子漫画', style: TextStyle(fontSize: 19.5, fontWeight: FontWeight.w600, color: subTitleColor)),
              ]),
            ),
            const SizedBox(height: 36),
            if (_loadingConfig)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: Color(0xFFF5C644))))
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(children: [
                  TextField(controller: _usernameCtrl, style: TextStyle(fontSize: 16, color: textColor), decoration: deco('请输入用户名')),
                  const SizedBox(height: 20),
                  TextField(controller: _passwordCtrl, obscureText: true, style: TextStyle(fontSize: 16, color: textColor), decoration: deco('请输入密码')),
                  const SizedBox(height: 20),
                  if (_phoneRequired) ...[
                    TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, style: TextStyle(fontSize: 16, color: textColor), decoration: deco('请输入手机号')),
                    const SizedBox(height: 20),
                  ],
                  if (_emailRequired) ...[
                    TextField(controller: _emailCtrl, keyboardType: TextInputType.emailAddress, style: TextStyle(fontSize: 16, color: textColor), decoration: deco('请输入邮箱')),
                    const SizedBox(height: 20),
                  ],
                  if (_phoneRequired || _emailRequired)
                    Row(children: [
                      Expanded(child: TextField(controller: _codeCtrl, keyboardType: TextInputType.number, style: TextStyle(fontSize: 16, color: textColor), decoration: deco('请输入验证码'))),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: _sendCode,
                        child: Text(
                          _countdown > 0 ? '${_countdown}s' : (_sendingCode ? '发送中...' : '获取验证码'),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFFE5B83B)),
                        ),
                      ),
                    ]),
                ]),
              ),
            const SizedBox(height: 30),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GestureDetector(
                onTap: _submitting ? null : _submit,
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
          ],
        ),
      ),
    );
  }
}
