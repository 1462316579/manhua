import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_config.dart';
import 'auth_service.dart';
import 'theme_controller.dart';
import 'login_page.dart';
import 'center_toast.dart';
import 'feedback_page.dart';
import 'personal_info_page.dart';
import 'create_booklist_page.dart';
import 'booklist_detail_page.dart';
import 'my_messages_page.dart';

// ============================================================================
// 1. 数据模型
// ============================================================================

class UserProfile {
  final String userId;
  final String nickname;
  final String roleText;
  final String avatar;
  final String cacheSize;
  final String version;

  UserProfile({
    required this.userId,
    required this.nickname,
    required this.roleText,
    required this.avatar,
    required this.cacheSize,
    required this.version,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      userId: json['userId'] ?? '',
      nickname: json['nickname'] ?? '',
      roleText: json['roleText'] ?? '普通用户',
      avatar: json['avatar'] ?? '',
      cacheSize: json['cacheSize'] ?? '0 MB',
      version: json['version'] ?? 'v1.0.0',
    );
  }
}

class AdTaskItem {
  final int index;
  final String title;
  final String rewardDesc;
  final String status; // completed | in_progress | locked

  AdTaskItem({
    required this.index,
    required this.title,
    required this.rewardDesc,
    required this.status,
  });

  factory AdTaskItem.fromJson(Map<String, dynamic> json) {
    return AdTaskItem(
      index: json['index'] ?? 1,
      title: json['title'] ?? '',
      rewardDesc: json['rewardDesc'] ?? '',
      status: json['status'] ?? 'locked',
    );
  }
}

class TaskCenterData {
  final int targetCount;
  final int completedCount;
  final bool todayUnlimited;
  final List<AdTaskItem> tasks;

  TaskCenterData({
    required this.targetCount,
    required this.completedCount,
    required this.todayUnlimited,
    required this.tasks,
  });

  factory TaskCenterData.fromJson(Map<String, dynamic> json) {
    return TaskCenterData(
      targetCount: json['targetCount'] ?? 3,
      completedCount: json['completedCount'] ?? 0,
      todayUnlimited: json['todayUnlimited'] ?? false,
      tasks: (json['tasks'] as List? ?? []).map((e) => AdTaskItem.fromJson(e)).toList(),
    );
  }
}

// ============================================================================
// 2. 用户与任务 API 服务
// ============================================================================

class UserApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const bool enableMockFallback = ApiConfig.enableMockFallback;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static Future<UserProfile> fetchProfile() async {
    // 未登录时显示游客状态（避免误显示 Mock 账号）
    if (ApiConfig.authToken.isEmpty) {
      return UserProfile(
        userId: '',
        nickname: '未登录',
        roleText: '点击登录账号',
        avatar: '',
        cacheSize: '0 MB',
        version: 'v1.1.7',
      );
    }
    try {
      // 对接 maccms-go：v1/user/info
      final res = await http
          .get(Uri.parse('$baseUrl/v1/user/info'), headers: _authHeaders())
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if ((json['code'] ?? 0) != 1) {
          throw Exception(json['msg'] ?? 'not logged in');
        }
        final data = (json['data'] ?? json['info'] ?? json) as Map;
        final m = Map<String, dynamic>.from(data);
        return UserProfile(
          userId: (m['user_id'] ?? m['userId'] ?? '').toString(),
          nickname: (m['user_nick_name'] ?? m['nickname'] ?? m['user_name'] ?? '用户').toString(),
          roleText: (m['group_name'] ?? m['roleText'] ?? '普通用户').toString(),
          avatar: (m['user_portrait'] ?? m['avatar'] ?? '').toString(),
          cacheSize: (m['cacheSize'] ?? '0 MB').toString(),
          version: (m['version'] ?? 'v1.1.7').toString(),
        );
      }
      throw Exception('HTTP ${res.statusCode}');
    } catch (e) {
      if (enableMockFallback) {
        await Future.delayed(const Duration(milliseconds: 200));
        return UserProfile(
          userId: '',
          nickname: '未登录',
          roleText: '登录后同步账号信息',
          avatar: '',
          cacheSize: '0 MB',
          version: 'v1.1.7',
        );
      }
      rethrow;
    }
  }

  static Future<TaskCenterData> fetchTaskCenter() async {
    try {
      // 对接 maccms-go：v1/task/list
      final res = await http
          .get(Uri.parse('$baseUrl/v1/task/list'), headers: _authHeaders())
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if ((json['code'] ?? 0) != 1) {
          throw Exception(json['msg'] ?? 'not ok');
        }
        final data = (json['data'] ?? json) as Map;
        final m = Map<String, dynamic>.from(data);
        final tasksRaw = (m['tasks'] ?? m['list'] ?? []) as List;
        final tasks = tasksRaw.whereType<Map>().where((e) {
          final t = Map<String, dynamic>.from(e);
          // 后端任务停用时不显示
          final taskStatus = t['task_status'] ?? t['task_open'] ?? t['is_open'] ?? t['enable'] ?? t['enabled'];
          if (taskStatus != null) {
            final v = '$taskStatus'.toLowerCase();
            if (v == '0' || v == 'false' || v == 'disable' || v == 'disabled') return false;
          }
          return true;
        }).map((e) {
          final t = Map<String, dynamic>.from(e);
          final statusNum = t['status'];
          String status = (t['status'] ?? 'locked').toString();
          // maccms-go 任务状态可能是数字：0未完成/1可领取/2已完成 等，做兼容映射
          if (statusNum is num) {
            if (statusNum >= 2) status = 'completed';
            else if (statusNum == 1) status = 'in_progress';
            else status = 'locked';
          }
          return AdTaskItem(
            index: int.tryParse('${t['index'] ?? t['task_id'] ?? 0}') ?? 0,
            title: (t['title'] ?? t['task_name'] ?? '任务').toString(),
            rewardDesc: (t['rewardDesc'] ?? t['task_desc'] ?? t['desc'] ?? '').toString(),
            status: status,
          );
        }).toList();

        final completedCount = m['completedCount'] ?? m['completed_count'] ?? tasks.where((t) => t.status == 'completed').length;
        final targetCount = m['targetCount'] ?? m['target_count'] ?? tasks.length;

        return TaskCenterData(
          targetCount: int.tryParse('$targetCount') ?? tasks.length,
          completedCount: int.tryParse('$completedCount') ?? 0,
          todayUnlimited: m['todayUnlimited'] == true || m['today_unlimited'] == 1,
          tasks: tasks,
        );
      }
      throw Exception('HTTP ${res.statusCode}');
    } catch (e) {
      rethrow;
    }
  }
}


// ============================================================================
// 3. 我的主页面 (MinePage)
// ============================================================================

class MinePage extends StatefulWidget {
  const MinePage({super.key});

  @override
  State<MinePage> createState() => _MinePageState();
}

class _MinePageState extends State<MinePage> {
  UserProfile? _profile;
  bool _loading = true;
  String _appVersion = '';
  String _defaultAvatar = '';
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadAppVersion();
    _loadAppConfig();
    _loadUnreadCount();
  }

  Future<void> _loadAppConfig() async {
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/v1/system/disclaimer'))
          .timeout(const Duration(seconds: ApiConfig.timeoutSeconds));
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? {}) as Map;
        final portrait = (data['portrait'] ?? '').toString().trim();
        if (!mounted) return;
        setState(() => _defaultAvatar = portrait);
      }
    } catch (_) {}
  }

  Future<void> _loadUnreadCount() async {
    try {
      final headers = <String, String>{};
      final token = ApiConfig.authToken;
      if (token.isEmpty) {
        if (mounted) setState(() => _unreadCount = 0);
        return;
      }
      headers['Authorization'] = 'Bearer $token';

      // 优先使用后端未读数接口
      try {
        final res = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/v1/user/messages/unread-count'),
          headers: headers,
        ).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          final data = (json['data'] ?? {}) as Map;
          final c = int.tryParse('${data['count'] ?? data['unread_count'] ?? 0}') ?? 0;
          if (!mounted) return;
          setState(() => _unreadCount = c);
          return;
        }
      } catch (_) {}

      // 兜底：按消息时间与本地已读时间戳计算
      final prefs = await SharedPreferences.getInstance();
      final lastReadTs = prefs.getInt('msg_last_read_ts') ?? 0;
      int count = 0;
      for (final type in ['reply', 'like']) {
        final res = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/v1/user/messages?type=$type&page=1&limit=50'),
          headers: headers,
        ).timeout(const Duration(seconds: 8));
        if (res.statusCode != 200) continue;
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? {}) as Map;
        final list = (data['list'] as List? ?? []);
        for (final e in list) {
          if (e is! Map) continue;
          final tsRaw = e['create_time'] ?? e['comment_time'] ?? 0;
          final ts = tsRaw is int ? tsRaw : int.tryParse('$tsRaw') ?? 0;
          if (ts > lastReadTs) count++;
        }
      }
      if (!mounted) return;
      setState(() => _unreadCount = count);
    } catch (_) {}
  }

  Future<void> _markMessagesReadLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('msg_last_read_ts', DateTime.now().millisecondsSinceEpoch ~/ 1000);
    } catch (_) {}
    try {
      final token = ApiConfig.authToken;
      if (token.isNotEmpty) {
        await http.post(
          Uri.parse('${ApiConfig.baseUrl}/v1/user/messages/read-all'),
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 8));
      }
    } catch (_) {}
    if (mounted) setState(() => _unreadCount = 0);
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _appVersion = 'v${info.version}';
      });
    } catch (_) {}
  }

  Future<void> _loadProfile() async {
    setState(() => _loading = true);
    try {
      final data = await UserApiService.fetchProfile();
      if (!mounted) return;
      setState(() {
        _profile = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _showLoginDialog() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    if (result == true) {
      _loadProfile();
    }
  }


  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF111111) : const Color(0xFFF8F8F8);
    final cardBg = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final titleColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    final subColor = isDark ? const Color(0xFF8E8E93) : const Color(0xFF888888);
    final arrowColor = isDark ? const Color(0xFF636366) : const Color(0xFF999999);
    final dividerColor = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F2);

    final profile = _profile;
    final nickname = profile?.nickname ?? (_loading ? '加载中...' : '未登录');
    final roleText = profile?.roleText ?? '普通用户';
    final cacheSize = profile?.cacheSize ?? '0 MB';
    final version = _appVersion.isNotEmpty ? _appVersion : (profile?.version ?? '');
    final loggedIn = ApiConfig.authToken.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: pageBg,
        gradient: isDark
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFFFEFB6),
                  Color(0xFFFFF9E8),
                  Color(0xFFF8F8F8),
                  Color(0xFFF8F8F8),
                ],
                stops: [0.0, 0.22, 0.36, 1.0],
              ),
      ),
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadProfile,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            child: Column(
              children: [
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: () => ThemeController.toggle(),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 54,
                        height: 30,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF262626) : Colors.white.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: isDark ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5C644),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(
                            isDark ? Icons.dark_mode : Icons.wb_sunny,
                            size: 15,
                            color: isDark ? Colors.white : const Color(0xFF222222),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (loggedIn) {
                        final p = _profile;
                        if (p != null) {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => UserHomePage(profile: p))).then((_) => _loadProfile());
                        } else {
                          _loadProfile();
                        }
                      } else {
                        _showLoginDialog();
                      }
                    },
                    child: Row(
                      children: [
                        ...(() {
                          final avatarUrl = (profile?.avatar ?? '').isNotEmpty ? profile!.avatar : _defaultAvatar;
                          final avatar = _buildAvatar(size: 64, avatarUrl: avatarUrl);
                          if (avatar is SizedBox && (avatar.width == 0.0 || avatar.width == null) && avatar.child == null) {
                            return <Widget>[];
                          }
                          return <Widget>[GestureDetector(onTap: () { if (loggedIn) { _pickAndUploadAvatar(); } else { _showLoginDialog(); } }, child: avatar), const SizedBox(width: 14)];
                        })(),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nickname,
                                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: titleColor),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                loggedIn ? roleText : '点击登录账号',
                                style: TextStyle(fontSize: 14, color: subColor, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: arrowColor, size: 22),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF141416) : const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(10),
                          border: isDark ? Border.all(color: const Color(0xFF2A2A2C), width: 1) : null,
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(color: const Color(0xFFF5A623), borderRadius: BorderRadius.circular(6)),
                          alignment: Alignment.center,
                          child: const Text('S', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15, fontStyle: FontStyle.italic)),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text('会员权益中心', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: titleColor)),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: isDark ? const Color(0xFFC8A64B) : const Color(0xFFE5C158), width: 1.2),
                                  ),
                                  child: Text(
                                    'VIP',
                                    style: TextStyle(
                                      color: isDark ? const Color(0xFFD8B45A) : const Color(0xFFD9A326),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text('享受专属铭牌、尊享线路以及免除广告', style: TextStyle(fontSize: 13, color: subColor)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    children: [
                      _buildMenuItem('任务中心', titleColor: titleColor, subColor: subColor, arrowColor: arrowColor, trailingText: '阅读奖励', onTap: () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const TaskCenterPage()));
                      }),
                      _buildDivider(dividerColor),
                      _buildMenuItem('我的消息', titleColor: titleColor, subColor: subColor, arrowColor: arrowColor, badgeCount: _unreadCount, onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => const MyMessagesPage()));
                        await _markMessagesReadLocal();
                      }),
                      _buildDivider(dividerColor),
                      _buildMenuItem('意见反馈', titleColor: titleColor, subColor: subColor, arrowColor: arrowColor, onTap: () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const FeedbackPage()));
                      }),
                      _buildDivider(dividerColor),
                      _buildMenuItem('清理缓存', titleColor: titleColor, subColor: subColor, arrowColor: arrowColor, trailingText: cacheSize),
                      _buildDivider(dividerColor),
                      _buildMenuItem('用户协议', titleColor: titleColor, subColor: subColor, arrowColor: arrowColor),
                      _buildDivider(dividerColor),
                      _buildMenuItem('隐私政策', titleColor: titleColor, subColor: subColor, arrowColor: arrowColor),
                      _buildDivider(dividerColor),
                      _buildMenuItem('关于应用', titleColor: titleColor, subColor: subColor, arrowColor: arrowColor, trailingText: version, onTap: () {
                        CenterToast.show(context, '已是最新版本');
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndUploadAvatar() async {
    if (ApiConfig.authToken.isEmpty) {
      _showLoginDialog();
      return;
    }
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1024, imageQuality: 85);
      if (picked == null) return;
      if (!mounted) return;
      showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644))));
      final uri = Uri.parse('${ApiConfig.baseUrl}/v1/user/avatar');
      final req = http.MultipartRequest('POST', uri);
      final token = ApiConfig.authToken;
      if (token.isNotEmpty) req.headers['Authorization'] = 'Bearer $token';
      req.files.add(await http.MultipartFile.fromPath('avatar', picked.path));
      final streamed = await req.send().timeout(const Duration(seconds: 20));
      final res = await http.Response.fromStream(streamed);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      final msg = (json['msg'] ?? (ok ? '上传成功' : '上传失败')).toString();
      CenterToast.show(context, msg);
      if (ok) {
        await _loadProfile();
      }
    } catch (_) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).maybePop();
        CenterToast.show(context, '上传失败');
      }
    }
  }

  Widget _buildAvatar({required double size, required String avatarUrl}) {
    final url = avatarUrl.trim();
    if (url.isEmpty) {
      return _CartoonAvatar(size: size);
    }
    final resolved = url.startsWith('http://') || url.startsWith('https://')
        ? url
        : (url.startsWith('/') ? '${Uri.parse(ApiConfig.baseUrl).origin}$url' : '${ApiConfig.baseUrl}/$url');
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: ClipOval(
        child: Image.network(
          resolved,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true, // helps gif continuity
          errorBuilder: (_, __, ___) => _CartoonAvatar(size: size),
        ),
      ),
    );
  }

  Widget _buildDivider(Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Divider(height: 1, thickness: 1, color: color),
    );
  }

  Widget _buildMenuItem(
    String title, {
    required Color titleColor,
    required Color subColor,
    required Color arrowColor,
    String? trailingText,
    int badgeCount = 0,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap ?? () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
        child: Row(
          children: [
            Text(title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: titleColor)),
            const Spacer(),
            if (trailingText != null) ...[
              Text(trailingText, style: TextStyle(fontSize: 14, color: subColor)),
              const SizedBox(width: 6),
            ],
            if (badgeCount > 0) ...[
              _buildUnreadBadge(badgeCount),
              const SizedBox(width: 8),
            ],
            Icon(Icons.chevron_right, size: 19, color: arrowColor),
          ],
        ),
      ),
    );
  }

  Widget _buildUnreadBadge(int count) {
    final text = count > 99 ? '99+' : '$count';
    return Container(
      height: 20,
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE5534B),
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.0),
      ),
    );
  }
}

class _CartoonAvatar extends StatelessWidget {
  final double size;
  const _CartoonAvatar({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: ClipOval(child: CustomPaint(painter: _CartoonFacePainter())),
    );
  }
}

class _CartoonFacePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final black = Paint()
      ..color = const Color(0xFF111111)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.045
      ..strokeCap = StrokeCap.round;

    final hairPath = Path()
      ..moveTo(size.width * 0.45, size.height * 0.22)
      ..quadraticBezierTo(size.width * 0.18, size.height * 0.12, size.width * 0.18, size.height * 0.45)
      ..quadraticBezierTo(size.width * 0.16, size.height * 0.7, size.width * 0.3, size.height * 0.78);
    canvas.drawPath(hairPath, black);

    final faceRect = Rect.fromCenter(center: Offset(size.width * 0.56, size.height * 0.52), width: size.width * 0.48, height: size.height * 0.48);
    canvas.drawOval(faceRect, black);

    final dotPaint = Paint()..color = const Color(0xFF111111);
    canvas.drawCircle(Offset(size.width * 0.5, size.height * 0.46), size.width * 0.025, dotPaint);
    canvas.drawCircle(Offset(size.width * 0.64, size.height * 0.46), size.width * 0.025, dotPaint);

    final mouthRect = Rect.fromCenter(center: Offset(size.width * 0.56, size.height * 0.63), width: size.width * 0.18, height: size.height * 0.14);
    canvas.drawOval(mouthRect, black);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
// ============================================================================
// 4. 任务中心页面 (TaskCenterPage)
// ============================================================================

class TaskCenterPage extends StatefulWidget {
  const TaskCenterPage({super.key});

  @override
  State<TaskCenterPage> createState() => _TaskCenterPageState();
}

class _TaskCenterPageState extends State<TaskCenterPage> {
  TaskCenterData? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await UserApiService.fetchTaskCenter();
    if (!mounted) return;
    setState(() {
      _data = res;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F8F8),
        elevation: 0,
        centerTitle: true,
        leading: const Icon(Icons.chevron_left, color: Color(0xFF222222), size: 28),
        title: const Text(
          '任务中心',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF222222)),
        ),
      ),
      body: _loading || _data == null
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
              child: Column(
                children: [
                  // 头部激励区
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                    child: Row(
                      children: [
                        // 荷包蛋/太阳图形
                        const _EggSunIllustration(),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              RichText(
                                text: TextSpan(
                                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF222222)),
                                  children: [
                                    const TextSpan(text: '完成 '),
                                    TextSpan(
                                      text: '${_data!.targetCount}',
                                      style: const TextStyle(fontSize: 24, color: Color(0xFFF5C644)),
                                    ),
                                    const TextSpan(text: ' 个广告任务'),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              RichText(
                                text: const TextSpan(
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF666666)),
                                  children: [
                                    TextSpan(text: '立即解锁 '),
                                    TextSpan(text: '当日无限畅读', style: TextStyle(color: Color(0xFFF5C644))),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                '您今天还未完成过任务',
                                style: TextStyle(fontSize: 13.5, color: Color(0xFF888888)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // 任务进度卡片
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              '任务进度',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF222222)),
                            ),
                            Text(
                              '${_data!.completedCount} / ${_data!.targetCount}',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF222222)),
                            ),
                          ],
                        ),
                        if (_data!.tasks.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 20),
                            child: Text('暂无任务', style: TextStyle(color: Color(0xFF888888), fontSize: 14)),
                          )
                        else ...[
                          const SizedBox(height: 20),
                          // 3步进度条
                          _buildStepProgress(),
                          const SizedBox(height: 20),
                          const Divider(height: 1, color: Color(0xFFF2F2F2)),
                          ..._data!.tasks.map((task) => _buildTaskRow(task)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildStepProgress() {
    return Row(
      children: [
        _buildStepNode(
          label: '已完成',
          isCompleted: true,
          isCurrent: false,
          isLocked: false,
          number: 1,
        ),
        Expanded(child: Container(height: 1.5, color: const Color(0xFFEEEEEE))),
        _buildStepNode(
          label: '进行中',
          isCompleted: false,
          isCurrent: true,
          isLocked: false,
          number: 2,
        ),
        Expanded(child: Container(height: 1.5, color: const Color(0xFFEEEEEE))),
        _buildStepNode(
          label: '未解锁',
          isCompleted: false,
          isCurrent: false,
          isLocked: true,
          number: 3,
        ),
      ],
    );
  }

  Widget _buildStepNode({
    required String label,
    required bool isCompleted,
    required bool isCurrent,
    required bool isLocked,
    required int number,
  }) {
    Color labelColor = isCompleted || isCurrent ? const Color(0xFFF5C644) : const Color(0xFF888888);
    return Column(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isCompleted
                ? const Color(0xFFF5C644)
                : isLocked
                    ? const Color(0xFFF2F2F2)
                    : Colors.white,
            border: isCurrent
                ? Border.all(color: const Color(0xFFF5C644), width: 1.8)
                : null,
          ),
          alignment: Alignment.center,
          child: isCompleted
              ? const Icon(Icons.check, size: 20, color: Color(0xFF222222))
              : isLocked
                  ? const Icon(Icons.lock_outline, size: 18, color: Color(0xFF888888))
                  : Text(
                      '$number',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFFF5C644)),
                    ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(fontSize: 12.5, color: labelColor, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildTaskRow(AdTaskItem task) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Color(0xFF222222)),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      task.rewardDesc,
                      style: const TextStyle(fontSize: 13.5, color: Color(0xFF888888)),
                    ),
                  ],
                ),
              ),
              if (task.status == 'completed')
                Row(
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: const BoxDecoration(color: Color(0xFFF5C644), shape: BoxShape.circle),
                      child: const Icon(Icons.check, size: 12, color: Colors.white),
                    ),
                    const SizedBox(width: 5),
                    const Text('已完成', style: TextStyle(color: Color(0xFFF5C644), fontWeight: FontWeight.w700, fontSize: 14)),
                  ],
                )
              else if (task.status == 'in_progress')
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5C644),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '观看广告',
                    style: TextStyle(color: Color(0xFF222222), fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                )
              else
                const Row(
                  children: [
                    Icon(Icons.lock_outline, size: 16, color: Color(0xFF666666)),
                    SizedBox(width: 4),
                    Text('未解锁', style: TextStyle(color: Color(0xFF666666), fontSize: 14)),
                  ],
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFFF2F2F2)),
      ],
    );
  }
}

// ============================================================================
// 动态模型与 API
// ============================================================================

class UserMomentItem {
  final String id;
  final String content;
  final String timeAgo;
  final int views;
  final int comments;
  final int likes;
  final int userId;

  UserMomentItem({
    required this.id,
    required this.content,
    required this.timeAgo,
    required this.views,
    required this.comments,
    required this.likes,
    required this.userId,
  });

  factory UserMomentItem.fromJson(Map<String, dynamic> json) {
    return UserMomentItem(
      id: (json['post_id'] ?? json['id'] ?? '').toString(),
      content: (json['post_content'] ?? json['content'] ?? '').toString(),
      timeAgo: _fmtMomentTime(json['post_time'] ?? json['timeAgo']),
      views: int.tryParse('${json['post_hits'] ?? json['views'] ?? 0}') ?? 0,
      comments: int.tryParse('${json['comment_num'] ?? json['comments'] ?? 0}') ?? 0,
      likes: int.tryParse('${json['post_up'] ?? json['likes'] ?? 0}') ?? 0,
      userId: int.tryParse('${json['user_id'] ?? 0}') ?? 0,
    );
  }

  static String _fmtMomentTime(dynamic t) {
    if (t == null) return '';
    if (t is String && t.contains('-')) return t;
    final ts = t is int ? t : int.tryParse(t.toString()) ?? 0;
    if (ts <= 0) return t.toString();
    final dt = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 30) return '${diff.inDays}天前';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }
}

class UserMomentApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static Future<List<UserMomentItem>> fetchMoments({required String userId}) async {
    final uri = Uri.parse('$baseUrl/v1/community/list').replace(queryParameters: {
      'page': '1',
      'limit': '50',
      'user_id': userId,
      'mine': '1',
    });
    final res = await http.get(uri, headers: _authHeaders()).timeout(_timeout);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final list = (json['list'] as List? ?? (json['data'] is Map ? (json['data']['list'] as List? ?? []) : []));
    final items = list.whereType<Map>().map((e) => UserMomentItem.fromJson(Map<String, dynamic>.from(e))).toList();
    final uid = int.tryParse(userId) ?? 0;
    if (uid > 0) {
      return items.where((e) => e.userId == 0 || e.userId == uid).toList();
    }
    return items;
  }

  static Future<(bool, String)> deleteMoment(String postId) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/v1/community/delete'),
        headers: _authHeaders(),
        body: {'post_id': postId, 'id': postId},
      ).timeout(_timeout);
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      return (ok, (json['msg'] ?? (ok ? '删除成功' : '删除失败')).toString());
    } catch (e) {
      return (false, '删除失败：$e');
    }
  }
}

// ============================================================================
// 5. 个人主页：漫单与动态 (UserHomePage)
// ============================================================================

class UserHomePage extends StatefulWidget {
  final UserProfile profile;
  final bool isSelf;
  final String? viewUserId;
  const UserHomePage({super.key, required this.profile, this.isSelf = true, this.viewUserId});

  @override
  State<UserHomePage> createState() => _UserHomePageState();
}

class _UserHomePageState extends State<UserHomePage> {
  // 0: 漫单, 1: 动态
  int _mainTab = 0;
  // 0: 创建, 1: 收藏
  int _bookSubTab = 0;

  List<UserMomentItem> _moments = [];
  bool _loadingMoments = false;
  bool _loadedMoments = false;

  List<Map<String, dynamic>> _myBooklists = [];
  bool _loadingBooklists = false;
  bool _loadedBooklists = false;
  String _bgImage = '';

  String _resolveUrl(String url) {
    final u = url.trim();
    if (u.isEmpty) return '';
    if (u.startsWith('http://') || u.startsWith('https://')) return u;
    if (u.startsWith('/')) return '${Uri.parse(ApiConfig.baseUrl).origin}$u';
    return '${ApiConfig.baseUrl}/$u';
  }

  Future<void> _loadBgImage() async {
    String userBg = '';
    String defaultBg = '';
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/v1/user/info'), headers: {'Authorization': 'Bearer ${ApiConfig.authToken}'})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? {}) as Map;
        final u = (data['user'] is Map) ? (data['user'] as Map) : data;
        userBg = (u['user_bg'] ?? u['bg_image'] ?? u['background'] ?? u['user_background'] ?? '').toString().trim();
      }
    } catch (_) {}
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/v1/system/disclaimer'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? {}) as Map;
        defaultBg = (data['bg_image'] ?? data['background'] ?? data['default_bg_image'] ?? '').toString().trim();
      }
    } catch (_) {}
    final picked = userBg.isNotEmpty ? userBg : defaultBg;
    if (!mounted || picked.isEmpty) return;
    setState(() => _bgImage = picked);
  }

  Future<void> _loadMyBooklists() async {
    if (_loadingBooklists) return;
    setState(() => _loadingBooklists = true);
    try {
      final qp = <String, String>{'page': '1', 'limit': '50'};
      final viewUid = (widget.viewUserId ?? '').trim();
      if (!widget.isSelf && viewUid.isNotEmpty) qp['user_id'] = viewUid;
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/v1/user/booklist/list').replace(queryParameters: qp),
        headers: {'Authorization': 'Bearer ${ApiConfig.authToken}'},
      ).timeout(const Duration(seconds: 8));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final list = (json['list'] as List? ?? (json['data'] is Map ? ((json['data'] as Map)['list'] as List? ?? []) : []));
      if (!mounted) return;
      setState(() {
        _myBooklists = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _loadingBooklists = false;
        _loadedBooklists = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _myBooklists = []; _loadingBooklists = false; _loadedBooklists = true; });
    }
  }

  Future<void> _loadMoments() async {
    if (_loadingMoments) return;
    setState(() => _loadingMoments = true);
    try {
      final list = await UserMomentApiService.fetchMoments(userId: widget.profile.userId);
      if (!mounted) return;
      setState(() {
        _moments = list;
        _loadingMoments = false;
        _loadedMoments = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _moments = [];
        _loadingMoments = false;
        _loadedMoments = true;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _loadMyBooklists();
    _loadBgImage();
  }

  Future<void> _deleteMoment(UserMomentItem item) async {
    final (ok, msg) = await UserMomentApiService.deleteMoment(item.id);
    if (!mounted) return;
    if (ok) {
      setState(() => _moments.removeWhere((e) => e.id == item.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除'), duration: Duration(milliseconds: 800)),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFA6A6A6),
      body: Stack(
        children: [
          // 顶部背景（后端配置背景图优先）
          Container(
            height: 290,
            width: double.infinity,
            color: const Color(0xFFA6A6A6),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_bgImage.trim().isNotEmpty)
                  Image.network(
                    _resolveUrl(_bgImage),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => CustomPaint(painter: _BigEggBackgroundPainter()),
                  )
                else
                  CustomPaint(painter: _BigEggBackgroundPainter()),
                if (_bgImage.trim().isNotEmpty)
                  Container(color: Colors.black.withOpacity(0.08)),
                SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                    // 返回按钮
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        icon: const Icon(Icons.chevron_left, color: Colors.white, size: 30),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    () {
                      final url = widget.profile.avatar.trim();
                      if (url.isEmpty) {
                        return const _CartoonAvatar(size: 64);
                      }
                      final resolved = url.startsWith('http://') || url.startsWith('https://')
                          ? url
                          : (url.startsWith('/') ? '${Uri.parse(ApiConfig.baseUrl).origin}$url' : '${ApiConfig.baseUrl}/$url');
                      return Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
                        ),
                        child: ClipOval(
                          child: Image.network(
                            resolved,
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, __, ___) => const _CartoonAvatar(size: 64),
                          ),
                        ),
                      );
                    }(),
                    const SizedBox(height: 10),
                    Text(
                      widget.profile.nickname,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    const SizedBox(height: 10),
                    if (widget.isSelf)
                      GestureDetector(
                        onTap: () async {
                          final changed = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PersonalInfoPage(
                                nickname: widget.profile.nickname,
                                avatar: widget.profile.avatar,
                              ),
                            ),
                          );
                          if (changed == true && mounted) {
                            Navigator.pop(context, true);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.35),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.edit, size: 14, color: Colors.white),
                              SizedBox(width: 4),
                              Text('编辑个人信息', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // 下半部分白色圆角内容区
          Positioned.fill(
            top: 255,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 14),
                  // 漫单 / 动态 主Tab
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildMainTabItem('漫单', 0),
                      _buildMainTabItem('动态', 1),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_mainTab == 0 && widget.isSelf) _buildBookSubTabs(),
                  Expanded(child: _buildTabContent()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainTabItem(String title, int index) {
    final isSelected = _mainTab == index;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() => _mainTab = index);
        if (index == 1 && !_loadedMoments) {
          _loadMoments();
        }
      },
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
              color: isSelected ? const Color(0xFF222222) : const Color(0xFF777777),
            ),
          ),
          const SizedBox(height: 5),
          if (isSelected)
            Container(width: 16, height: 3, decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(2)))
          else
            const SizedBox(height: 3),
        ],
      ),
    );
  }

  Widget _buildBookSubTabs() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => setState(() => _bookSubTab = 0),
            child: Text(
              '创建',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _bookSubTab == 0 ? const Color(0xFFF5C644) : const Color(0xFF666666),
              ),
            ),
          ),
          const SizedBox(width: 32),
          GestureDetector(
            onTap: () => setState(() => _bookSubTab = 1),
            child: Text(
              '收藏',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _bookSubTab == 1 ? const Color(0xFFF5C644) : const Color(0xFF666666),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabContent() {
    if (_mainTab == 1) {
      if (_loadingMoments) {
        return const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)));
      }
      if (_moments.isEmpty) {
        return const Center(
          child: Text('还没有发布动态', style: TextStyle(fontSize: 15, color: Color(0xFF777777), fontWeight: FontWeight.w500)),
        );
      }
      return ListView(
        padding: EdgeInsets.zero,
        physics: const BouncingScrollPhysics(),
        children: [
          ..._moments.map((m) => _buildMomentItem(m)),
          Container(height: 8, color: const Color(0xFFF7F8FA)),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 26),
            child: Center(
              child: Text('没有更多了', style: TextStyle(fontSize: 14, color: Color(0xFF888888), fontWeight: FontWeight.w500)),
            ),
          ),
        ],
      );
    }
    if (_bookSubTab == 1) {
      return const Center(
        child: Text('还没有收藏漫单', style: TextStyle(fontSize: 15, color: Color(0xFF777777), fontWeight: FontWeight.w500)),
      );
    }
    // 创建漫单
    return Column(
      children: [
        if (widget.isSelf) ...[
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () async {
                final created = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const CreateBookListPage()),
                );
                if (created == true && mounted) {
                  _loadedBooklists = false;
                  _loadMyBooklists();
                }
              },
              child: Row(
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(color: const Color(0xFFEEEEEE), borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.add, size: 30, color: Color(0xFF666666)),
                  ),
                  const SizedBox(width: 14),
                  const Text('新建漫单', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: Color(0xFF666666))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
        ] else
          const SizedBox(height: 8),
        Expanded(
          child: _loadingBooklists
              ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
              : (_myBooklists.isEmpty
                  ? const Center(child: Text('还没有创建漫单', style: TextStyle(fontSize: 15, color: Color(0xFF777777), fontWeight: FontWeight.w500)))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      itemCount: _myBooklists.length,
                      itemBuilder: (context, index) {
                        final item = _myBooklists[index];
                        final name = (item['name'] ?? item['title'] ?? '漫单').toString();
                        final desc = (item['description'] ?? item['intro'] ?? '').toString();
                        final id = (item['id'] ?? '').toString();
                        final cover = (item['cover'] ?? item['pic'] ?? '').toString().trim();
                        final views = int.tryParse('${item['views'] ?? 0}') ?? 0;
                        final coverUrl = cover.isEmpty
                            ? ''
                            : (cover.startsWith('http') ? cover : (cover.startsWith('/') ? '${Uri.parse(ApiConfig.baseUrl).origin}$cover' : '${ApiConfig.baseUrl}/$cover'));
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () async {
                              final changed = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(builder: (_) => BookListDetailPage(bookListId: id, readOnly: !widget.isSelf)),
                              );
                              if (changed == true && mounted && widget.isSelf) {
                                _loadedBooklists = false;
                                _loadMyBooklists();
                              }
                            },
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    width: 58,
                                    height: 66,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        if (coverUrl.isNotEmpty)
                                          Image.network(coverUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEEEEEE), child: const Icon(Icons.menu_book_rounded, color: Color(0xFFBDBDBD), size: 24)))
                                        else
                                          Container(color: const Color(0xFFEEEEEE), child: const Icon(Icons.menu_book_rounded, color: Color(0xFFBDBDBD), size: 24)),
                                        Positioned(
                                          left: 0,
                                          right: 0,
                                          bottom: 0,
                                          child: Container(
                                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 3),
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.bottomCenter,
                                                end: Alignment.topCenter,
                                                colors: [Colors.black.withOpacity(0.55), Colors.transparent],
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(Icons.visibility_outlined, size: 10, color: Colors.white),
                                                const SizedBox(width: 2),
                                                Text('$views', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Color(0xFF222222))),
                                      const SizedBox(height: 5),
                                      Text(desc.isEmpty ? '暂无简介' : desc, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0xFF888888))),
                                    ],
                                  ),
                                ),
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () async {
                                    final action = await showModalBottomSheet<String>(
                                      context: context,
                                      backgroundColor: Colors.white,
                                      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
                                      builder: (ctx) => SafeArea(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ListTile(
                                              leading: const Icon(Icons.delete_outline, color: Color(0xFFE04F4F)),
                                              title: const Text('删除漫单', style: TextStyle(color: Color(0xFFE04F4F))),
                                              onTap: () => Navigator.pop(ctx, 'delete'),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                    if (action == 'delete') {
                                      final res = await http.post(
                                        Uri.parse('${ApiConfig.baseUrl}/v1/user/booklist/delete'),
                                        headers: {'Authorization': 'Bearer ${ApiConfig.authToken}'},
                                        body: {'id': id, 'booklist_id': id},
                                      ).timeout(const Duration(seconds: 8));
                                      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
                                      if ((json['code'] ?? 0) == 1 && mounted) {
                                        _loadedBooklists = false;
                                        _loadMyBooklists();
                                      } else if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((json['msg'] ?? '删除失败').toString())));
                                      }
                                    }
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Icon(Icons.more_vert, size: 20, color: Color(0xFF888888)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    )),
        ),
      ],
    );
  }

  Widget _buildMomentItem(UserMomentItem item) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildAvatarSmall(),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.profile.nickname, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF222222))),
                    const SizedBox(height: 2),
                    Text(item.timeAgo, style: const TextStyle(fontSize: 12.5, color: Color(0xFF888888))),
                  ],
                ),
              ),
              if (widget.isSelf)
                MomentDeleteMenuButton(onDelete: () => _deleteMoment(item)),
            ],
          ),
          const SizedBox(height: 12),
          Text(item.content, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: Color(0xFF222222), height: 1.4)),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildMomentStat(Icons.visibility_outlined, item.views),
              const SizedBox(width: 28),
              _buildMomentStat(Icons.chat_bubble_outline, item.comments),
              const SizedBox(width: 28),
              _buildMomentStat(Icons.thumb_up_alt_outlined, item.likes),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarSmall() {
    final url = widget.profile.avatar.trim();
    if (url.isEmpty) return const _CartoonAvatar(size: 34);
    final resolved = url.startsWith('http://') || url.startsWith('https://')
        ? url
        : (url.startsWith('/') ? '${Uri.parse(ApiConfig.baseUrl).origin}$url' : '${ApiConfig.baseUrl}/$url');
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFEEEEEE), width: 1)),
      child: ClipOval(
        child: Image.network(resolved, width: 34, height: 34, fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => const _CartoonAvatar(size: 34)),
      ),
    );
  }

  Widget _buildMomentStat(IconData icon, int count) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: const Color(0xFF666666)),
        const SizedBox(width: 5),
        Text('$count', style: const TextStyle(fontSize: 13, color: Color(0xFF666666))),
      ],
    );
  }
}

// ============================================================================
// 动态右上角三点 + 红色“删除”气泡菜单
// ============================================================================

class MomentDeleteMenuButton extends StatefulWidget {
  final VoidCallback onDelete;
  const MomentDeleteMenuButton({super.key, required this.onDelete});

  @override
  State<MomentDeleteMenuButton> createState() => _MomentDeleteMenuButtonState();
}

class _MomentDeleteMenuButtonState extends State<MomentDeleteMenuButton> {
  bool _isPressed = false;
  OverlayEntry? _menuEntry;

  void _toggleMenu() {
    if (_menuEntry != null) {
      _closeMenu();
      return;
    }
    setState(() => _isPressed = true);

    final RenderBox box = context.findRenderObject() as RenderBox;
    final Offset buttonOffset = box.localToGlobal(Offset.zero);
    final Size buttonSize = box.size;
    final screenWidth = MediaQuery.of(context).size.width;

    const menuWidth = 114.0;
    const menuHeight = 50.0;

    double left = buttonOffset.dx + buttonSize.width - menuWidth + 8;
    if (left + menuWidth > screenWidth - 14) {
      left = screenWidth - 14 - menuWidth;
    }
    if (left < 14) left = 14;
    final double top = buttonOffset.dy + buttonSize.height + 6;

    _menuEntry = OverlayEntry(
      builder: (ctx) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeMenu,
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  height: menuHeight,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.12),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      _closeMenu();
                      widget.onDelete();
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, size: 18, color: Color(0xFFE04F4F)),
                          SizedBox(width: 8),
                          Text('删除', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFFE04F4F))),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_menuEntry!);
  }

  void _closeMenu() {
    _menuEntry?.remove();
    _menuEntry = null;
    if (mounted) setState(() => _isPressed = false);
  }

  @override
  void dispose() {
    _closeMenu();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleMenu,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: _isPressed ? const Color(0xFFF2F2F2) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.more_vert, color: Color(0xFF666666), size: 20),
      ),
    );
  }
}

// ============================================================================
// 6. 公共绘制组件（卡通头像 / 荷包蛋插画 / 背景大荷包蛋）
// ============================================================================

class _EggSunIllustration extends StatelessWidget {
  const _EggSunIllustration();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      height: 64,
      child: CustomPaint(painter: _EggSunPainter()),
    );
  }
}

class _EggSunPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final borderPaint = Paint()
      ..color = const Color(0xFF222222)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;
    final yellowPaint = Paint()..color = const Color(0xFFF5C644);

    // 更圆的蛋形/圆形
    final center = Offset(size.width * 0.54, size.height * 0.58);
    final radius = size.width * 0.34;
    final circlePath = Path()..addOval(Rect.fromCircle(center: center, radius: radius));
    canvas.save();
    canvas.clipPath(circlePath);
    canvas.drawCircle(Offset(center.dx + radius * 0.35, center.dy - radius * 0.1), radius * 0.72, yellowPaint);
    canvas.restore();
    canvas.drawPath(circlePath, borderPaint);

    // 左上角三条小光芒
    final rayPaint = Paint()
      ..color = const Color(0xFFF5C644)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(6, 10), const Offset(11, 14), rayPaint);
    canvas.drawLine(const Offset(14, 4), const Offset(15, 10), rayPaint);
    canvas.drawLine(const Offset(24, 6), const Offset(21, 11), rayPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BigEggBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.44);
    final borderPaint = Paint()
      ..color = const Color(0xFF111111)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 26;
    final yellowPaint = Paint()..color = const Color(0xFFB59B1E);

    final eggPath = Path()
      ..addOval(Rect.fromCenter(center: center, width: size.width * 0.76, height: size.height * 0.62));

    canvas.save();
    canvas.clipPath(eggPath);
    canvas.drawCircle(Offset(size.width * 0.58, size.height * 0.42), size.width * 0.28, yellowPaint);
    canvas.restore();
    canvas.drawPath(eggPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
