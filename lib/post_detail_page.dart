import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'report_bottom_sheet.dart';

class PostComment {
  final String id;
  final String userName;
  final String content;
  final String timeAgo;
  int likes;

  PostComment({required this.id, required this.userName, required this.content, required this.timeAgo, required this.likes});

  factory PostComment.fromJson(Map<String, dynamic> json) {
    return PostComment(
      id: (json['comment_id'] ?? json['id'] ?? '').toString(),
      userName: (json['user_name'] ?? json['comment_name'] ?? '用户').toString(),
      content: (json['comment_content'] ?? json['content'] ?? '').toString(),
      timeAgo: (json['comment_time'] ?? json['timeAgo'] ?? '').toString(),
      likes: int.tryParse('${json['comment_up'] ?? json['likes'] ?? 0}') ?? 0,
    );
  }
}

class PostDetailData {
  final String id;
  final String userName;
  final String content;
  final int views;
  final int likes;
  final List<PostComment> comments;

  PostDetailData({required this.id, required this.userName, required this.content, required this.views, required this.likes, required this.comments});
}

class PostDetailApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);
  static const int _mid = 99; // 社区帖子评论使用的mid

  static Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static Future<PostDetailData> fetchDetail(String postId) async {
    String userName = '';
    String content = '';
    int views = 0;
    int likes = 0;
    try {
      final res = await http.get(Uri.parse('$baseUrl/v1/community/detail').replace(queryParameters: {'id': postId})).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? {}) as Map;
        userName = (data['user_name'] ?? '').toString();
        content = (data['post_content'] ?? data['post_title'] ?? '').toString();
        views = int.tryParse('${data['post_hits'] ?? 0}') ?? 0;
        likes = int.tryParse('${data['post_up'] ?? 0}') ?? 0;
      }
    } catch (_) {}

    List<PostComment> comments = [];
    try {
      final res = await http.get(Uri.parse('$baseUrl/comment/get_list').replace(queryParameters: {
        'rid': postId,
        'mid': '$_mid',
        'page': '1',
        'limit': '50',
      })).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        comments = (json['list'] as List? ?? []).whereType<Map>().map((e) => PostComment.fromJson(Map<String, dynamic>.from(e))).toList();
      }
    } catch (_) {}

    return PostDetailData(id: postId, userName: userName.isNotEmpty ? userName : '用户', content: content, views: views, likes: likes, comments: comments);
  }

  static Future<(bool, String)> postComment(String postId, String content) async {
    try {
      final res = await http.post(Uri.parse('$baseUrl/comment/submit'), headers: _authHeaders(), body: {
        'mid': '$_mid',
        'rid': postId,
        'pid': '0',
        'content': content,
      }).timeout(_timeout);
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      return (ok, (json['msg'] ?? (ok ? '评论成功' : '评论失败')).toString());
    } catch (e) {
      return (false, '网络错误');
    }
  }
}

class PostDetailPage extends StatefulWidget {
  final String postId;
  const PostDetailPage({super.key, required this.postId});

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage> {
  PostDetailData? _detail;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final data = await PostDetailApiService.fetchDetail(widget.postId);
    if (!mounted) return;
    setState(() {
      _detail = data;
      _loading = false;
    });
  }

  Future<void> _openWriteCommentDialog() async {
    final controller = TextEditingController();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Row(
            children: [
              Expanded(
                child: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(hintText: '写评论...', border: OutlineInputBorder(), isDense: true)),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF5C644), foregroundColor: const Color(0xFF222222)),
                onPressed: () => Navigator.pop(ctx, controller.text.trim()),
                child: const Text('发送', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        );
      },
    );

    if (result != null && result.isNotEmpty && _detail != null) {
      final (ok, msg) = await PostDetailApiService.postComment(_detail!.id, result);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1000)));
      if (ok) _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _detail == null) {
      return const Scaffold(backgroundColor: Colors.white, body: Center(child: CircularProgressIndicator(color: Color(0xFFF5C644))));
    }
    final data = _detail!;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopBar(data),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                      child: Text(data.content, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, color: Color(0xFF222222), height: 1.4)),
                    ),
                    Container(height: 8, color: const Color(0xFFF7F8FA)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                      child: Text('全部评论 ${data.comments.length}', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Color(0xFF222222))),
                    ),
                    if (data.comments.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 30),
                        child: Center(child: Text('暂无评论', style: TextStyle(color: Color(0xFF888888)))),
                      )
                    else
                      ...data.comments.map((c) => _buildCommentItem(c)),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 26),
                      child: Center(child: Text('没有更多了', style: TextStyle(fontSize: 14.5, color: Color(0xFF888888)))),
                    ),
                    const SizedBox(height: 30),
                  ]),
                ),
              ),
            ),
            _buildBottomBar(data),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(PostDetailData data) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: Colors.white,
      child: Row(children: [
        IconButton(icon: const Icon(Icons.chevron_left, size: 28, color: Color(0xFF222222)), onPressed: () => Navigator.pop(context)),
        const SizedBox(width: 2),
        _buildDefaultEggAvatar(size: 26),
        const SizedBox(width: 8),
        Expanded(child: Text(data.userName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: Color(0xFF222222)))),
        IconButton(
          icon: const Icon(Icons.more_vert, size: 22, color: Color(0xFF222222)),
          onPressed: () => ReportBottomSheet.show(context, targetType: '社区帖子', targetId: data.id),
        ),
      ]),
    );
  }

  Widget _buildCommentItem(PostComment comment) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: _buildDefaultEggAvatar(size: 32)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(comment.userName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF222222)))),
              const Icon(Icons.thumb_up_alt_outlined, size: 16, color: Color(0xFF888888)),
              const SizedBox(width: 4),
              Text('${comment.likes}', style: const TextStyle(fontSize: 13.5, color: Color(0xFF888888))),
            ]),
            const SizedBox(height: 6),
            Text(comment.content, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF222222), height: 1.45)),
            const SizedBox(height: 10),
            Row(children: [
              Text(comment.timeAgo, style: const TextStyle(fontSize: 13, color: Color(0xFF888888))),
              const SizedBox(width: 16),
              GestureDetector(onTap: _openWriteCommentDialog, child: const Text('回复', style: TextStyle(fontSize: 13, color: Color(0xFF888888)))),
              const Spacer(),
              GestureDetector(
                onTap: () => ReportBottomSheet.show(context, targetType: '评论', targetId: comment.id),
                child: const Icon(Icons.more_vert, size: 17, color: Color(0xFF888888)),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _buildBottomBar(PostDetailData data) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, bottomPadding > 0 ? bottomPadding : 10),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFF2F2F2), width: 1))),
      child: Row(children: [
        Expanded(
          child: GestureDetector(
            onTap: _openWriteCommentDialog,
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(19)),
              child: const Row(children: [
                Icon(Icons.edit_outlined, size: 16, color: Color(0xFF999999)),
                SizedBox(width: 6),
                Text('写评论...', style: TextStyle(fontSize: 14.5, color: Color(0xFF999999))),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 14),
        _buildBottomStat(Icons.visibility_outlined, '${data.views}'),
        const SizedBox(width: 14),
        _buildBottomStat(Icons.chat_bubble_outline, '${data.comments.length}'),
        const SizedBox(width: 14),
        _buildBottomStat(Icons.thumb_up_alt_outlined, '${data.likes}'),
      ]),
    );
  }

  Widget _buildBottomStat(IconData icon, String count) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 20, color: const Color(0xFF555555)),
      const SizedBox(height: 2),
      Text(count, style: const TextStyle(fontSize: 11.5, color: Color(0xFF666666))),
    ]);
  }

  Widget _buildDefaultEggAvatar({required double size}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFF111111), width: size * 0.055)),
      child: Stack(children: [
        Positioned(
          left: size * 0.36,
          top: size * 0.22,
          child: Container(width: size * 0.44, height: size * 0.44, decoration: const BoxDecoration(color: Color(0xFFF5C644), shape: BoxShape.circle)),
        ),
      ]),
    );
  }
}
