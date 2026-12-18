import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api_config.dart';

class AuthResult {
  final bool ok;
  final String message;
  final Map<String, dynamic>? user;

  const AuthResult({required this.ok, required this.message, this.user});
}

class AuthService {
  static const String _tokenKey = 'auth_token';
  static const String _userNameKey = 'auth_user_name';
  static const String _nickNameKey = 'auth_nick_name';

  static Future<void> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    ApiConfig.authToken = prefs.getString(_tokenKey) ?? '';
  }

  static Future<String?> getSavedUserName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_nickNameKey) ?? prefs.getString(_userNameKey);
  }

  static Future<AuthResult> login({
    required String username,
    required String password,
  }) async {
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/v1/user/login');
      final res = await http.post(
        uri,
        body: {
          'username': username,
          'password': password,
        },
      ).timeout(const Duration(seconds: ApiConfig.timeoutSeconds));

      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final code = json['code'];
      final msg = (json['msg'] ?? '').toString();
      if (code == 1) {
        final data = Map<String, dynamic>.from((json['data'] ?? {}) as Map);
        final token = (data['token'] ?? '').toString();
        if (token.isEmpty) {
          return const AuthResult(ok: false, message: '登录成功但未返回 token');
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_tokenKey, token);
        await prefs.setString(_userNameKey, (data['user_name'] ?? '').toString());
        await prefs.setString(_nickNameKey, (data['user_nick_name'] ?? data['user_name'] ?? '').toString());
        ApiConfig.authToken = token;
        return AuthResult(ok: true, message: msg.isEmpty ? '登录成功' : msg, user: data);
      }
      return AuthResult(ok: false, message: msg.isEmpty ? '登录失败' : msg);
    } catch (e) {
      return AuthResult(ok: false, message: '网络错误：$e');
    }
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userNameKey);
    await prefs.remove(_nickNameKey);
    ApiConfig.authToken = '';
  }

  static bool get isLoggedIn => ApiConfig.authToken.isNotEmpty;
}
