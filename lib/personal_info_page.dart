import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'api_config.dart';
import 'center_toast.dart';
import 'change_password_sheet.dart';

class PersonalInfoPage extends StatefulWidget {
  final String nickname;
  final String avatar;
  final String gender;
  final String birthday;
  final String phone;
  final String qq;

  const PersonalInfoPage({
    super.key,
    required this.nickname,
    required this.avatar,
    this.gender = '',
    this.birthday = '',
    this.phone = '',
    this.qq = '',
  });

  @override
  State<PersonalInfoPage> createState() => _PersonalInfoPageState();
}

class _PersonalInfoPageState extends State<PersonalInfoPage> {
  late final TextEditingController _nickCtrl;
  late final TextEditingController _qqCtrl;
  late final TextEditingController _phoneCtrl;
  late String _gender;
  late String _birthday;
  late String _avatar;
  bool _saving = false;
  bool _uploading = false;
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _nickCtrl = TextEditingController(text: widget.nickname);
    _qqCtrl = TextEditingController(text: widget.qq);
    _phoneCtrl = TextEditingController(text: widget.phone);
    _gender = widget.gender;
    _birthday = widget.birthday;
    _avatar = widget.avatar;
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/v1/user/info'), headers: _authHeaders())
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if ((json['code'] ?? 0) == 1) {
          final data = (json['data'] ?? {}) as Map;
          final u = (data['user'] is Map) ? (data['user'] as Map) : data;
          setState(() {
            final nick = (u['user_nick_name'] ?? u['nickname'] ?? _nickCtrl.text).toString();
            final avatar = (u['user_portrait'] ?? u['avatar'] ?? _avatar).toString();
            _nickCtrl.text = nick;
            _avatar = avatar;
            _gender = (u['user_gender'] ?? u['gender'] ?? _gender).toString();
            _birthday = (u['user_birthday'] ?? u['birthday'] ?? _birthday).toString();
            _phoneCtrl.text = (u['user_phone'] ?? u['phone'] ?? _phoneCtrl.text).toString();
            _qqCtrl.text = (u['user_qq'] ?? u['qq'] ?? _qqCtrl.text).toString();
          });
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _nickCtrl.dispose();
    _qqCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  String _resolveUrl(String url) {
    final u = url.trim();
    if (u.isEmpty) return '';
    if (u.startsWith('http://') || u.startsWith('https://')) return u;
    if (u.startsWith('/')) return '${Uri.parse(ApiConfig.baseUrl).origin}$u';
    return '${ApiConfig.baseUrl}/$u';
  }

  Future<void> _pickAvatar() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1024, imageQuality: 85);
      if (picked == null || !mounted) return;
      setState(() => _uploading = true);
      final uri = Uri.parse('${ApiConfig.baseUrl}/v1/user/avatar');
      final req = http.MultipartRequest('POST', uri);
      final token = ApiConfig.authToken;
      if (token.isNotEmpty) req.headers['Authorization'] = 'Bearer $token';
      req.files.add(await http.MultipartFile.fromPath('avatar', picked.path));
      final streamed = await req.send().timeout(const Duration(seconds: 20));
      final res = await http.Response.fromStream(streamed);
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      final msg = (json['msg'] ?? (ok ? '上传成功' : '上传失败')).toString();
      if (!mounted) return;
      setState(() => _uploading = false);
      CenterToast.show(context, msg);
      if (ok) {
        final data = json['data'];
        String newUrl = '';
        if (data is Map) {
          newUrl = (data['user_portrait'] ?? data['avatar'] ?? data['url'] ?? '').toString();
        }
        _changed = true;
        if (newUrl.isNotEmpty) {
          setState(() => _avatar = newUrl);
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _uploading = false);
      CenterToast.show(context, '上传失败');
    }
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    DateTime initial = DateTime(now.year - 18, now.month, now.day);
    if (_birthday.isNotEmpty) {
      final parts = _birthday.split('-');
      if (parts.length == 3) {
        final y = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        final d = int.tryParse(parts[2]);
        if (y != null && m != null && d != null) {
          initial = DateTime(y, m, d);
        }
      }
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1950),
      lastDate: now,
      helpText: '选择生日',
      confirmText: '确定',
      cancelText: '取消',
    );
    if (picked != null) {
      setState(() {
        _birthday = '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _save() async {
    final nickname = _nickCtrl.text.trim();
    if (nickname.isEmpty) {
      CenterToast.show(context, '昵称不能为空');
      return;
    }
    setState(() => _saving = true);
    try {
      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/v1/user/profile'),
        headers: _authHeaders(),
        body: {
          'nickname': nickname,
          'gender': _gender,
          'birthday': _birthday,
          'phone': _phoneCtrl.text.trim(),
          'qq': _qqCtrl.text.trim(),
        },
      ).timeout(const Duration(seconds: 10));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      final msg = (json['msg'] ?? (ok ? '保存成功' : '保存失败')).toString();
      if (!mounted) return;
      setState(() => _saving = false);
      CenterToast.show(context, msg);
      if (ok) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      CenterToast.show(context, '保存失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatarUrl = _resolveUrl(_avatar);
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F7),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, color: Color(0xFF222222), size: 28),
          onPressed: () => Navigator.pop(context, _changed),
        ),
        centerTitle: true,
        title: const Text('个人信息', style: TextStyle(color: Color(0xFF222222), fontSize: 18, fontWeight: FontWeight.w700)),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF5C644)))
                : const Text('保存', style: TextStyle(color: Color(0xFFF5C644), fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
          : ListView(
              children: [
                const SizedBox(height: 10),
                _section([
                  _avatarRow(avatarUrl),
                  _divider(),
                  _inputRow(label: '昵称', controller: _nickCtrl, hint: '请输入昵称'),
                  _divider(),
                  _genderRow(),
                  _divider(),
                  _tapRow(label: '生日', value: _birthday.isEmpty ? '请选择生日' : _birthday, onTap: _pickBirthday, placeholder: _birthday.isEmpty),
                  _divider(),
                  _inputRow(label: '手机号', controller: _phoneCtrl, hint: '请输入手机号', keyboardType: TextInputType.phone),
                  _divider(),
                  _inputRow(label: '账号', controller: _qqCtrl, hint: '请输入账号'),
                  _divider(),
                  _tapRow(label: '密码', value: '******', onTap: () async {
                    await ChangePasswordBottomSheet.show(context);
                  }, placeholder: false),
                ]),
              ],
            ),
    );
  }

  Widget _section(List<Widget> children) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(children: children),
    );
  }

  Widget _divider() => const Divider(height: 1, indent: 16, endIndent: 16, color: Color(0xFFF0F0F0));

  Widget _avatarRow(String avatarUrl) {
    return InkWell(
      onTap: _uploading ? null : _pickAvatar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const Text('头像', style: TextStyle(fontSize: 15, color: Color(0xFF222222))),
            const Spacer(),
            if (_uploading)
              const SizedBox(width: 44, height: 44, child: Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF5C644))))
            else
              ClipOval(
                child: avatarUrl.isNotEmpty
                    ? Image.network(
                        avatarUrl,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, __, ___) => _avatarPlaceholder(),
                      )
                    : _avatarPlaceholder(),
              ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, color: Color(0xFFBBBBBB), size: 20),
          ],
        ),
      ),
    );
  }

  Widget _avatarPlaceholder() {
    return Container(
      width: 44,
      height: 44,
      color: const Color(0xFFF0F0F0),
      alignment: Alignment.center,
      child: const Icon(Icons.person, color: Color(0xFFCCCCCC), size: 26),
    );
  }

  Widget _inputRow({required String label, required TextEditingController controller, required String hint, TextInputType? keyboardType}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(label, style: const TextStyle(fontSize: 15, color: Color(0xFF222222)))),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: keyboardType,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 14),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
              style: const TextStyle(fontSize: 14, color: Color(0xFF333333)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _genderRow() {
    Widget chip(String value, String label) {
      final selected = _gender == value;
      return GestureDetector(
        onTap: () => setState(() => _gender = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFFFF8E1) : const Color(0xFFF5F5F5),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? const Color(0xFFF0D078) : const Color(0xFFEAEAEA)),
          ),
          child: Text(label, style: TextStyle(fontSize: 13, color: selected ? const Color(0xFFD4A024) : const Color(0xFF666666), fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const SizedBox(width: 72, child: Text('性别', style: TextStyle(fontSize: 15, color: Color(0xFF222222)))),
          const Spacer(),
          chip('1', '男'),
          const SizedBox(width: 8),
          chip('2', '女'),
          const SizedBox(width: 8),
          chip('0', '保密'),
        ],
      ),
    );
  }

  Widget _tapRow({required String label, required String value, required VoidCallback onTap, bool placeholder = false}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            SizedBox(width: 72, child: Text(label, style: const TextStyle(fontSize: 15, color: Color(0xFF222222)))),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 14, color: placeholder ? const Color(0xFFBBBBBB) : const Color(0xFF333333)),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: Color(0xFFBBBBBB), size: 20),
          ],
        ),
      ),
    );
  }
}
