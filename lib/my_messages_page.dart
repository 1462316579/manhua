import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class UserMessageItem {
  final String id;
  final String senderName;
  final String avatar;
  final bool isVip;
  final String actionText;
  final String msgType; // comment | like | system
  final String timeAgo;
  bool isRead;
  final String postId;

  UserMessageItem({
    required this.id,
    required this.senderName,
    required this.avatar,
    required this.isVip,
    required this.actionText,
    required this.msgType,
    required this.timeAgo,
    required this.isRead,
    required this.postId,
  });

  factory UserMessageItem.fromJson(Map<String, dynamic> json, {String? fallbackType}) {
    final msgType = (json['msgType'] ?? json['type'] ?? fallbackType ?? 'comment').toString();
    final title = (json['title'] ?? '').toString();
    final content = (json['content'] ?? '').toString();
    String actionText = (json['actionText'] ?? '').toString();
    if (actionText.isEmpty) {
      if (title.isNotEmpty) {
        actionText = title;
      } else if (msgType == 'like') {
        actionText = '赞了你的评论';
      } else if (msgType == 'system') {
        actionText = content.isNotEmpty ? content : '系统通知';
      } else {
        actionText = '评论了你的帖子';
      }
    }
    return UserMessageItem(
      id: (json['id'] ?? json['comment_id'] ?? '').toString(),
      senderName: (json['senderName'] ?? json['user_name'] ?? json['comment_name'] ?? _nameFromTitle(title)).toString(),
      avatar: (json['avatar'] ?? json['user_avatar'] ?? json['user_portrait'] ?? '').toString(),
      isVip: json['isVip'] == true,
      actionText: actionText,
      msgType: msgType,
      timeAgo: _fmtTime(json['timeAgo'] ?? json['create_time'] ?? json['comment_time']),
      isRead: json['isRead'] == true || json['is_read'] == 1 || json['is_read'] == true,
      postId: (json['postId'] ?? json['vod_id'] ?? json['comment_rid'] ?? '').toString(),
    );
  }

  static String _nameFromTitle(String title) {
    final t = title.trim();
    if (t.isEmpty) return '用户';
    final idx = t.indexOf(' ');
    if (idx > 0) return t.substring(0, idx);
    return t.length > 8 ? '${t.substring(0, 8)}...' : t;
  }

  static String _fmtTime(dynamic t) {
    if (t == null) return '';
    if (t is String && t.isNotEmpty) {
      // already formatted
      if (t.contains('前') || t.contains('-') || t.contains(':')) return t;
      final ts = int.tryParse(t) ?? 0;
      if (ts > 0) return _fmtTs(ts);
      return t;
    }
    if (t is int) return _fmtTs(t);
    return t.toString();
  }

  static String _fmtTs(int ts) {
    if (ts <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 30) return '${diff.inDays}天前';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }
}

class MessageApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: 8);

  static Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static Future<List<UserMessageItem>> fetchMessages(String tabType) async {
    // 后端支持 type=reply|like|system；页面Tab为 全部/点赞/评论
    if (tabType == '全部') {
      final results = await Future.wait([
        _fetchByType('reply'),
        _fetchByType('like'),
      ]);
      final merged = <UserMessageItem>[...results[0], ...results[1]];
      merged.sort((a, b) => b.id.compareTo(a.id));
      return merged;
    }
    final type = tabType == '点赞' ? 'like' : 'reply';
    return _fetchByType(type);
  }

  static Future<List<UserMessageItem>> _fetchByType(String type) async {
    final uri = Uri.parse('$baseUrl/v1/user/messages').replace(queryParameters: {
      'type': type,
      'page': '1',
      'limit': '20',
      'pageSize': '20',
    });
    final res = await http.get(uri, headers: _authHeaders()).timeout(_timeout);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final data = (json['data'] ?? {}) as Map;
    final list = (data['list'] as List? ?? []);
    return list.whereType<Map>().map((e) => UserMessageItem.fromJson(Map<String, dynamic>.from(e), fallbackType: type == 'reply' ? 'comment' : type)).toList();
  }

  static Future<void> markAllRead() async {
    try {
      await http.post(Uri.parse('$baseUrl/v1/user/messages/read-all'), headers: _authHeaders()).timeout(_timeout);
    } catch (_) {}
  }
}

class MyMessagesPage extends StatefulWidget {
  const MyMessagesPage({super.key});

  @override
  State<MyMessagesPage> createState() => _MyMessagesPageState();
}

class _MyMessagesPageState extends State<MyMessagesPage> {
  final List<String> _tabs = ['全部', '点赞', '评论'];
  int _selectedTabIndex = 0;

  List<UserMessageItem> _messages = [];
  bool _loading = true;
  String _error = '';
  bool _allReadMarked = false;
  final Set<String> _readIds = {};

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  Future<void> _loadMessages() async {
    setState(() { _loading = true; _error = ''; });
    try {
      final list = await MessageApiService.fetchMessages(_tabs[_selectedTabIndex]);
      if (!mounted) return;
      for (final item in list) {
        if (_allReadMarked || _readIds.contains(item.id)) {
          item.isRead = true;
        }
      }
      setState(() { _messages = list; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _messages = []; _loading = false; _error = '加载失败'; });
    }
  }

  Future<void> _markAllRead() async {
    setState(() {
      _allReadMarked = true;
      for (final item in _messages) {
        item.isRead = true;
        _readIds.add(item.id);
      }
    });
    await MessageApiService.markAllRead();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            const SizedBox(height: 10),
            _buildTopTabs(),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                color: const Color(0xFFFAF9F5),
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
                    : _buildMessageList(),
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
          const Text('我的消息', style: TextStyle(fontSize: 19.5, fontWeight: FontWeight.w800, color: Color(0xFF222222))),
          Positioned(
            right: 16,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _markAllRead,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.done_all, size: 18, color: Color(0xFFE5B83B)),
                  SizedBox(width: 4),
                  Text('全部已读', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFFE5B83B))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopTabs() {
    return Row(
      children: List.generate(_tabs.length, (index) {
        final isSelected = _selectedTabIndex == index;
        return Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_selectedTabIndex == index) return;
              setState(() => _selectedTabIndex = index);
              _loadMessages();
            },
            child: Column(
              children: [
                Text(
                  _tabs[index],
                  style: TextStyle(
                    fontSize: isSelected ? 17.5 : 16,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                    color: isSelected ? const Color(0xFF222222) : const Color(0xFF888888),
                  ),
                ),
                const SizedBox(height: 7),
                if (isSelected)
                  Container(width: 18, height: 3.5, decoration: BoxDecoration(color: const Color(0xFF222222), borderRadius: BorderRadius.circular(2)))
                else
                  const SizedBox(height: 3.5),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildMessageList() {
    if (_messages.isEmpty) {
      return Center(
        child: Text(_error.isNotEmpty ? _error : '暂无消息', style: const TextStyle(fontSize: 15, color: Color(0xFF888888))),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: EdgeInsets.zero,
            physics: const BouncingScrollPhysics(),
            itemCount: _messages.length,
            separatorBuilder: (_, __) => const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Divider(height: 1, thickness: 1, color: Color(0xFFF0EFEA)),
            ),
            itemBuilder: (context, index) {
              return _buildMessageItem(_messages[index]);
            },
          ),
        ),
        Container(
          color: Colors.white,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 22),
          alignment: Alignment.center,
          child: const Text('没有更多了', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: Color(0xFF888888))),
        ),
      ],
    );
  }

  Widget _buildMessageItem(UserMessageItem item) {
    final isLike = item.msgType == 'like';
    final isSystem = item.msgType == 'system';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() {
          item.isRead = true;
          _readIds.add(item.id);
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        color: const Color(0xFFFAF9F5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _buildAvatar(item.avatar),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.senderName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Color(0xFF222222)),
                        ),
                      ),
                      if (item.isVip) ...[const SizedBox(width: 6), _buildVipBadge()],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(isSystem ? Icons.notifications_none : (isLike ? Icons.thumb_up : Icons.sms), size: 14, color: const Color(0xFFF5C644)),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          item.actionText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: Color(0xFF777777)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(item.timeAgo, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Color(0xFF888888))),
                const SizedBox(height: 10),
                Container(
                  width: 7.5,
                  height: 7.5,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: item.isRead ? Colors.transparent : const Color(0xFFE04F4F)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar(String avatarUrl) {
    if (avatarUrl.isNotEmpty) {
      final resolved = avatarUrl.startsWith('http://') || avatarUrl.startsWith('https://')
          ? avatarUrl
          : (avatarUrl.startsWith('/') ? '${Uri.parse(ApiConfig.baseUrl).origin}$avatarUrl' : '${ApiConfig.baseUrl}/$avatarUrl');
      return ClipOval(
        child: Image.network(resolved, width: 40, height: 40, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _buildDefaultEggAvatar()),
      );
    }
    return _buildDefaultEggAvatar();
  }

  Widget _buildDefaultEggAvatar() {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFF111111), width: 2.2)),
      child: Stack(
        children: [
          Positioned(
            left: 15,
            top: 8.5,
            child: Container(width: 17, height: 17, decoration: const BoxDecoration(color: Color(0xFFF5C644), shape: BoxShape.circle)),
          ),
        ],
      ),
    );
  }

  Widget _buildVipBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(color: const Color(0xFFF2F2F2), borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 13,
            height: 13,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Color(0xFFF5A623), shape: BoxShape.circle),
            child: const Text('S', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 3),
          const Text('VIP', style: TextStyle(color: Color(0xFF333333), fontSize: 10.5, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic)),
        ],
      ),
    );
  }
}
