import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'report_bottom_sheet.dart';
import 'booklist_detail_page.dart';
import 'mine_page.dart';
import 'post_detail_page.dart';
import 'select_comic_page.dart';

// ============================================================================
// 1. 社区数据模型
// ============================================================================

class ComicAttachment {
  final String title;
  final String cover;
  final String author;
  final List<String> tags;

  ComicAttachment({
    required this.title,
    required this.cover,
    required this.author,
    required this.tags,
  });

  factory ComicAttachment.fromJson(Map<String, dynamic> json) {
    return ComicAttachment(
      title: json['title'] ?? '',
      cover: json['cover'] ?? '',
      author: json['author'] ?? '',
      tags: List<String>.from(json['tags'] ?? []),
    );
  }
}

class CommunityPost {
  final String id;
  final String userId;
  final String userName;
  final String avatar;
  final bool isVip;
  final String timeAgo;
  final String content;
  final int views;
  final int comments;
  final int likes;
  final String attachmentType; // none | comic | list
  final ComicAttachment? comic;
  final List<ComicAttachment> comics;
  final String? bookListId;
  final String? bookListTitle;
  final String? bookListCover;
  final List<String> bookListPreviewTitles;

  CommunityPost({
    required this.id,
    this.userId = '',
    required this.userName,
    required this.avatar,
    required this.isVip,
    required this.timeAgo,
    required this.content,
    required this.views,
    required this.comments,
    required this.likes,
    required this.attachmentType,
    this.comic,
    this.comics = const [],
    this.bookListId,
    this.bookListTitle,
    this.bookListCover,
    this.bookListPreviewTitles = const [],
  });

  factory CommunityPost.fromJson(Map<String, dynamic> json) {
    final comics = (json['comics'] as List? ?? [])
        .whereType<Map>()
        .map((e) => ComicAttachment.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return CommunityPost(
      id: json['id']?.toString() ?? '',
      userId: (json['userId'] ?? json['user_id'] ?? '').toString(),
      userName: json['userName'] ?? '',
      avatar: json['avatar'] ?? '',
      isVip: json['isVip'] ?? false,
      timeAgo: json['timeAgo'] ?? '',
      content: json['content'] ?? '',
      views: json['views'] ?? 0,
      comments: json['comments'] ?? 0,
      likes: json['likes'] ?? 0,
      attachmentType: json['attachmentType'] ?? 'none',
      comic: json['comic'] != null ? ComicAttachment.fromJson(Map<String, dynamic>.from(json['comic'])) : null,
      comics: comics,
      bookListId: json['bookListId']?.toString() ?? json['book_list_id']?.toString(),
      bookListTitle: json['bookListTitle']?.toString(),
      bookListCover: json['bookListCover']?.toString(),
      bookListPreviewTitles: (json['bookListPreviewTitles'] as List? ?? []).map((e) => e.toString()).toList(),
    );
  }
}

class CommunityPostResponse {
  final List<CommunityPost> list;
  final bool hasMore;

  CommunityPostResponse({required this.list, required this.hasMore});

  factory CommunityPostResponse.fromJson(Map<String, dynamic> json) {
    return CommunityPostResponse(
      list: (json['list'] as List? ?? []).map((e) => CommunityPost.fromJson(e)).toList(),
      hasMore: json['hasMore'] ?? false,
    );
  }
}

// ============================================================================
// 2. 社区 API 服务
// ============================================================================

class CommunityApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const bool enableMockFallback = ApiConfig.enableMockFallback;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static String _mapChannelToType(String channel) {
    switch (channel) {
      case '分享':
        return 'share_comic';
      case '求书':
        return 'request_comic';
      case '日常':
        return 'daily';
      case '推荐':
      default:
        return '';
    }
  }

  static String _formatTime(dynamic ts) {
    final n = int.tryParse('${ts ?? ''}') ?? 0;
    if (n <= 0) return ts?.toString() ?? '';
    final dt = DateTime.fromMillisecondsSinceEpoch(n * 1000);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 30) return '${diff.inDays}天前';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  static Future<CommunityPostResponse> fetchPosts({
    required String channel,
    required String sort,
    int page = 1,
    int pageSize = 10,
  }) async {
    try {
      // 对接 maccms-go 社区接口：/v1/community/list
      final query = <String, String>{
        'page': page.toString(),
        'limit': pageSize.toString(),
      };
      final type = _mapChannelToType(channel);
      if (type.isNotEmpty) query['type'] = type;
      if (sort == '最热') query['order'] = 'hot';

      final uri = Uri.parse('$baseUrl/v1/community/list').replace(queryParameters: query);
      final res = await http.get(uri, headers: _authHeaders()).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if ((json['code'] ?? 0) != 1) {
          throw Exception(json['msg'] ?? 'error');
        }
        final list = (json['list'] as List? ?? []).whereType<Map>().map((e) {
          final m = Map<String, dynamic>.from(e);
          final shareType = (m['share_type'] ?? '').toString();
          final shareTitle = (m['share_title'] ?? '').toString();
          final sharePic = (m['share_pic'] ?? '').toString();
          final hasShare = shareTitle.isNotEmpty && sharePic.isNotEmpty;
          final preview = (m['share_preview_titles'] as List? ?? (m['booklist_preview_titles'] as List? ?? []))
              .map((x) => x.toString()).where((x) => x.trim().isNotEmpty).toList();
          final comic = hasShare && shareType != 'booklist'
              ? ComicAttachment(
                  title: shareTitle,
                  cover: sharePic,
                  author: (m['share_author'] ?? '分享').toString(),
                  tags: [
                    if ((m['post_type_name'] ?? '').toString().isNotEmpty) (m['post_type_name'] ?? '').toString(),
                  ],
                )
              : null;
          return CommunityPost(
            id: (m['post_id'] ?? m['id'] ?? '').toString(),
            userId: (m['user_id'] ?? m['uid'] ?? '').toString(),
            userName: (m['user_name'] ?? '匿名用户').toString(),
            avatar: (m['user_avatar'] ?? '').toString(),
            isVip: false,
            timeAgo: _formatTime(m['post_time']),
            content: (m['post_content'] ?? m['post_title'] ?? '').toString(),
            views: int.tryParse('${m['post_hits'] ?? m['views'] ?? 0}') ?? 0,
            comments: int.tryParse('${m['comment_num'] ?? 0}') ?? 0,
            likes: int.tryParse('${m['post_up'] ?? m['likes'] ?? 0}') ?? 0,
            attachmentType: hasShare ? (shareType == 'booklist' ? 'list' : 'comic') : 'none',
            comic: comic,
            comics: comic != null ? [comic] : const [],
            bookListId: (m['share_id'] ?? m['booklist_id'] ?? '').toString(),
            bookListTitle: hasShare && shareType == 'booklist' ? shareTitle : null,
            bookListCover: hasShare && shareType == 'booklist' ? sharePic : null,
            bookListPreviewTitles: preview,
          );
        }).toList();
        final total = int.tryParse('${json['total'] ?? 0}') ?? 0;
        final curPage = int.tryParse('${json['page'] ?? page}') ?? page;
        final limit = int.tryParse('${json['limit'] ?? pageSize}') ?? pageSize;
        final hasMore = (curPage * limit) < total ? true : list.length >= pageSize;
        return CommunityPostResponse(list: list, hasMore: hasMore);
      }
      throw Exception('HTTP ${res.statusCode}');
    } catch (e) {
      if (enableMockFallback) {
        await Future.delayed(const Duration(milliseconds: 250));
        return _mockPosts(channel, sort, page);
      }
      rethrow;
    }
  }

  static Future<(bool, String)> createPost({
    required String channel,
    required String content,
    List<Map<String, String>>? comics,
  }) async {
    try {
      final type = _mapChannelToType(channel);
      final uri = Uri.parse('$baseUrl/v1/community/create');
      final body = <String, String>{
        'post_type': type.isEmpty ? 'daily' : type,
        'post_content': content,
        'content': content,
      };
      if (comics != null && comics.isNotEmpty) {
        body['manga_ids'] = comics.map((e) => e['id'] ?? '').where((e) => e.isNotEmpty).join(',');
        body['comic_ids'] = body['manga_ids']!;
        body['attachment_type'] = 'comic';
        // 兼容后端：传漫画标题/信息
        body['comic_title'] = comics.length == 1 ? (comics.first['title'] ?? '') : '已选${comics.length}部漫画';
      }
      final res = await http.post(
        uri,
        headers: _authHeaders(),
        body: body,
      ).timeout(_timeout);
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      return (ok, (json['msg'] ?? (ok ? '发布成功' : '发布失败')).toString());
    } catch (e) {
      return (false, '网络错误：$e');
    }
  }

  static CommunityPostResponse _mockPosts(String channel, String sort, int page) {
    final all = <CommunityPost>[
      CommunityPost(
        id: '1',
        userName: 'ffututur',
        avatar: '',
        isVip: false,
        timeAgo: '47分钟前',
        content: '喵的，好想谈恋爱啊',
        views: 1,
        comments: 0,
        likes: 1,
        attachmentType: 'none',
      ),
      CommunityPost(
        id: '2',
        userName: '落后雨',
        avatar: '',
        isVip: false,
        timeAgo: '54分钟前',
        content: '怎么老是看不了视频得免费时长',
        views: 0,
        comments: 0,
        likes: 0,
        attachmentType: 'none',
      ),
      CommunityPost(
        id: '3',
        userName: '落花雾',
        avatar: 'https://picsum.photos/seed/avatar3/100/100',
        isVip: false,
        timeAgo: '56分钟前',
        content: '真男人都选天花',
        views: 3,
        comments: 0,
        likes: 1,
        attachmentType: 'comic',
        comic: ComicAttachment(
          title: '魔都精兵的奴隶',
          cover: 'https://picsum.photos/seed/slave/200/280',
          author: '竹村洋平,タカヒロ',
          tags: ['冒险', '魔幻'],
        ),
      ),
      CommunityPost(
        id: '4',
        userName: '东南西北......',
        avatar: '',
        isVip: true,
        timeAgo: '1小时前',
        content: '翻译点旧的韩漫',
        views: 7,
        comments: 0,
        likes: 0,
        attachmentType: 'none',
      ),
      CommunityPost(
        id: '5',
        userName: 'ZJ1425',
        avatar: '',
        isVip: false,
        timeAgo: '1小时前',
        content: '有没有看过这部漫画的大佬们有女主吗？能说一下吗，谢谢',
        views: 54,
        comments: 2,
        likes: 0,
        attachmentType: 'comic',
        comic: ComicAttachment(
          title: '笑脸-AI翻译',
          cover: 'https://picsum.photos/seed/smile/200/280',
          author: '이저넥',
          tags: ['动作', '奇幻', '热血'],
        ),
      ),
      CommunityPost(
        id: '6',
        userName: '读者354791',
        avatar: '',
        isVip: false,
        timeAgo: '1小时前',
        content: '求画风好的漫画 最好是纯爱 或者大女主😋😋',
        views: 48,
        comments: 2,
        likes: 1,
        attachmentType: 'none',
      ),
    ];
    return CommunityPostResponse(list: all, hasMore: page < 3);
  }
}

// ============================================================================
// 3. 社区页面 (CommunityPage)
// ============================================================================

class CommunityPage extends StatefulWidget {
  const CommunityPage({super.key});

  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  final List<String> _channels = ['推荐', '分享', '求书', '日常'];
  int _selectedChannelIndex = 0;

  final List<String> _sorts = ['最新', '最热'];
  int _selectedSortIndex = 0;

  final List<CommunityPost> _posts = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadPosts(refresh: true);
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 120) {
        _loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadPosts({bool refresh = false}) async {
    if (refresh) {
      setState(() {
        _page = 1;
        _loading = true;
      });
    }
    try {
      final res = await CommunityApiService.fetchPosts(
        channel: _channels[_selectedChannelIndex],
        sort: _sorts[_selectedSortIndex],
        page: 1,
      );
      if (!mounted) return;
      setState(() {
        _posts
          ..clear()
          ..addAll(res.list);
        _hasMore = res.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final res = await CommunityApiService.fetchPosts(
        channel: _channels[_selectedChannelIndex],
        sort: _sorts[_selectedSortIndex],
        page: nextPage,
      );
      if (!mounted) return;
      setState(() {
        _page = nextPage;
        _posts.addAll(res.list);
        _hasMore = res.hasMore;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111111) : Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const SizedBox(height: 8),
            _buildTopHeader(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
                  : RefreshIndicator(
                      onRefresh: () => _loadPosts(refresh: true),
                      child: ListView.separated(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        itemCount: _posts.length + (_loadingMore ? 1 : 0),
                        separatorBuilder: (_, __) => Container(
                          height: 8,
                          color: const Color(0xFFF7F8FA),
                        ),
                        itemBuilder: (context, index) {
                          if (index >= _posts.length) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(
                                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF5C644)),
                              ),
                            );
                          }
                          return _buildPostItem(_posts[index]);
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: GestureDetector(
        onTap: () async {
          final ok = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => PublishPostPage(
                initialChannel: _channels[_selectedChannelIndex] == '推荐' ? '日常' : _channels[_selectedChannelIndex],
              ),
            ),
          );
          if (ok == true) {
            _loadPosts(refresh: true);
          }
        },
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0xFFF5C644),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFF5C644).withOpacity(0.4),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(Icons.add, color: Colors.white, size: 28),
        ),
      ),
    );
  }

  // 顶部导航 + 最新/最热切换
  Widget _buildTopHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        children: [
          // 左侧频道 Tab
          Expanded(
            child: Row(
              children: List.generate(_channels.length, (index) {
                final isSelected = _selectedChannelIndex == index;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() => _selectedChannelIndex = index);
                    _loadPosts(refresh: true);
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(right: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _channels[index],
                          style: TextStyle(
                            fontSize: isSelected ? 19 : 16,
                            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                            color: isSelected
                                ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF222222))
                                : (Theme.of(context).brightness == Brightness.dark ? const Color(0xFFCCCCCC) : const Color(0xFF333333)),
                          ),
                        ),
                        const SizedBox(height: 5),
                        if (isSelected)
                          Container(
                            width: 18,
                            height: 3.5,
                            decoration: BoxDecoration(
                              color: Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF222222),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          )
                        else
                          const SizedBox(height: 3.5),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
          // 右侧排序切换胶囊
          Builder(builder: (context) {
            final isDarkMode = Theme.of(context).brightness == Brightness.dark;
            return Container(
              height: 36,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: isDarkMode ? const Color(0xFF1E1E1E) : const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(_sorts.length, (index) {
                  final isSelected = _selectedSortIndex == index;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() => _selectedSortIndex = index);
                      _loadPosts(refresh: true);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFFF5C644) : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        _sorts[index],
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? Colors.white
                              : (isDarkMode ? const Color(0xFF888888) : const Color(0xFF555555)),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            );
          }),
        ],
      ),
    );
  }

  // 单条帖子卡片
  Widget _buildPostItem(CommunityPost post) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => PostDetailPage(postId: post.id)));
      },
      child: Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 用户信息行
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => UserHomePage(
                    profile: UserProfile(userId: post.userId, avatar: post.avatar, nickname: post.userName, level: 0, points: 0, coins: 0, inviteCode: ''),
                    isSelf: false,
                    viewUserId: post.userId,
                  )));
                },
                child: _buildAvatar(post.avatar),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            post.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF222222),
                            ),
                          ),
                        ),
                        if (post.isVip) ...[
                          const SizedBox(width: 6),
                          _buildVipBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      post.timeAgo,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF888888)),
                    ),
                  ],
                ),
              ),
              PostMoreMenuButton(
                onReport: () => ReportBottomSheet.show(context, targetType: '社区帖子', targetId: post.id),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 正文内容
          Text(
            post.content,
            style: const TextStyle(
              fontSize: 15.5,
              color: Color(0xFF222222),
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          // 附件卡片
          if (post.attachmentType == 'comic' && post.comic != null) ...[
            const SizedBox(height: 12),
            _buildComicAttachmentCard(post.comic!),
          ] else if (post.attachmentType == 'list' && post.bookListTitle != null) ...[
            const SizedBox(height: 12),
            _buildListAttachmentCard(post),
          ],
          const SizedBox(height: 16),
          // 底部浏览/评论/点赞
          Row(
            children: [
              _buildStatItem(Icons.visibility_outlined, post.views),
              const SizedBox(width: 30),
              _buildStatItem(Icons.chat_bubble_outline, post.comments),
              const SizedBox(width: 30),
              _buildStatItem(Icons.thumb_up_alt_outlined, post.likes),
            ],
          ),
        ],
      ),
    ),
    );
  }

  // 头像组件（空则绘制默认荷包蛋/月牙头像）
  Widget _buildAvatar(String avatarUrl) {
    if (avatarUrl.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          avatarUrl,
          width: 38,
          height: 38,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildDefaultEggAvatar(),
        ),
      );
    }
    return _buildDefaultEggAvatar();
  }

  Widget _buildDefaultEggAvatar() {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF111111), width: 2),
      ),
      child: Stack(
        children: [
          // 内部黄色偏右圆块，复刻截图特征
          Positioned(
            left: 14,
            top: 8,
            child: Container(
              width: 17,
              height: 17,
              decoration: const BoxDecoration(
                color: Color(0xFFF5C644),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // S VIP 徽章
  Widget _buildVipBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 13,
            height: 13,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFF5A623),
              shape: BoxShape.circle,
            ),
            child: const Text(
              'S',
              style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(width: 3),
          const Text(
            'VIP',
            style: TextStyle(
              color: Color(0xFF333333),
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  // 漫画推荐卡片
  Widget _buildComicAttachmentCard(ComicAttachment comic) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.network(
              comic.cover,
              width: 74,
              height: 102,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 74,
                height: 102,
                color: const Color(0xFFF0F0F0),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  comic.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF222222),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildGrayTag(comic.author),
                    ...comic.tags.map((t) => _buildGrayTag(t)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrayTag(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 11.5, color: Color(0xFF666666)),
      ),
    );
  }

  // 漫单卡片
  Widget _buildListAttachmentCard(CommunityPost post) {
    final cover = (post.bookListCover ?? post.avatar).trim();
    final titles = post.bookListPreviewTitles.isNotEmpty
        ? post.bookListPreviewTitles.take(2).toList()
        : <String>[post.bookListTitle ?? '漫单'];
    return GestureDetector(
      onTap: () {
        final id = (post.bookListId ?? '').trim();
        if (id.isEmpty) return;
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => BookListDetailPage(bookListId: id)),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 88,
              height: 108,
              child: Stack(
                children: [
                  Positioned(
                    left: 14,
                    top: 0,
                    child: Transform.rotate(
                      angle: 0.02,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: cover.isNotEmpty
                            ? Image.network(
                                cover,
                                width: 72,
                                height: 102,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(width: 72, height: 102, color: const Color(0xFFE8D8C8)),
                              )
                            : Container(width: 72, height: 102, color: const Color(0xFFE8D8C8)),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 4,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 6, offset: const Offset(2, 2)),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: cover.isNotEmpty
                            ? Image.network(
                                cover,
                                width: 70,
                                height: 100,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(width: 70, height: 100, color: const Color(0xFFEEEEEE)),
                              )
                            : Container(width: 70, height: 100, color: const Color(0xFFEEEEEE)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(titles.length, (index) {
                  final numStr = (index + 1).toString().padLeft(2, '0');
                  return Padding(
                    padding: EdgeInsets.only(bottom: index == titles.length - 1 ? 0 : 12),
                    child: Row(
                      children: [
                        Text(numStr, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF888888))),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            titles[index],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF222222)),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(IconData icon, int count) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: const Color(0xFF666666)),
        const SizedBox(width: 5),
        Text(
          '$count',
          style: const TextStyle(fontSize: 13, color: Color(0xFF666666)),
        ),
      ],
    );
  }
}

// ============================================================================
// 4. 发布帖子页面
// ============================================================================

class PublishPostPage extends StatefulWidget {
  final String initialChannel;
  const PublishPostPage({super.key, this.initialChannel = '日常'});

  @override
  State<PublishPostPage> createState() => _PublishPostPageState();
}

class _PublishPostPageState extends State<PublishPostPage> {
  final TextEditingController _contentCtrl = TextEditingController();
  late String _channel;
  bool _submitting = false;
  List<SimpleComic> _selectedComics = [];

  final List<String> _channels = ['日常', '分享', '求书'];

  @override
  void initState() {
    super.initState();
    _channel = _channels.contains(widget.initialChannel) ? widget.initialChannel : '日常';
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickComic() async {
    final selected = await Navigator.push<List<SimpleComic>>(
      context,
      MaterialPageRoute(builder: (_) => SelectComicPage(initialSelected: _selectedComics, maxSelectCount: 10)),
    );
    if (selected != null && mounted) {
      setState(() => _selectedComics = selected);
    }
  }

  Future<void> _submit() async {
    final content = _contentCtrl.text.trim();
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请输入内容')));
      return;
    }
    setState(() => _submitting = true);
    final comics = _selectedComics.map((c) => {'id': c.id, 'title': c.title}).toList();
    final (ok, msg) = await CommunityApiService.createPost(channel: _channel, content: content, comics: comics);
    if (!mounted) return;
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF111111) : Colors.white;
    final textColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close, color: textColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('发布帖子', style: TextStyle(color: textColor, fontSize: 17, fontWeight: FontWeight.w700)),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 10, bottom: 10),
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF5C644),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: _submitting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('发布', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              children: _channels.map((c) {
                final selected = c == _channel;
                return ChoiceChip(
                  label: Text(c),
                  selected: selected,
                  selectedColor: const Color(0xFFFFF3C4),
                  onSelected: (_) => setState(() => _channel = c),
                  labelStyle: TextStyle(
                    color: selected ? const Color(0xFFD4A024) : (isDark ? const Color(0xFFBBBBBB) : const Color(0xFF666666)),
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  side: BorderSide(color: selected ? const Color(0xFFF0D078) : const Color(0xFFE5E5E5)),
                  backgroundColor: bg,
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: TextField(
                controller: _contentCtrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: TextStyle(color: textColor),
                decoration: InputDecoration(
                  hintText: '分享你的想法、求书或日常...',
                  hintStyle: TextStyle(color: isDark ? const Color(0xFF777777) : const Color(0xFFBBBBBB)),
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _pickComic,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF7F7F7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.menu_book_outlined, color: isDark ? const Color(0xFFBBBBBB) : const Color(0xFF666666)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _selectedComics.isEmpty
                            ? '关联漫画（可选，最多10部）'
                            : '已选 ${_selectedComics.length} 部漫画：${_selectedComics.map((e) => e.title).take(2).join('、')}${_selectedComics.length > 2 ? '...' : ''}',
                        style: TextStyle(
                          fontSize: 14,
                          color: _selectedComics.isEmpty ? (isDark ? const Color(0xFF888888) : const Color(0xFF888888)) : textColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.chevron_right, color: isDark ? const Color(0xFF888888) : const Color(0xFF999999)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


// ============================================================================
// 帖子右上角“三个点 + 举报气泡菜单”组件
// ============================================================================

class PostMoreMenuButton extends StatefulWidget {
  final VoidCallback? onReport;
  const PostMoreMenuButton({super.key, this.onReport});

  @override
  State<PostMoreMenuButton> createState() => _PostMoreMenuButtonState();
}

class _PostMoreMenuButtonState extends State<PostMoreMenuButton> {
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

    const menuWidth = 116.0;
    const menuHeight = 50.0;

    double left = buttonOffset.dx + buttonSize.width - menuWidth + 6;
    if (left + menuWidth > screenWidth - 12) {
      left = screenWidth - 12 - menuWidth;
    }
    if (left < 12) left = 12;
    final double top = buttonOffset.dy + buttonSize.height + 4;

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
                      widget.onReport?.call();
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Icon(Icons.outlined_flag, size: 18, color: Color(0xFF222222)),
                          SizedBox(width: 8),
                          Text('举报', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF222222))),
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
    if (mounted) {
      setState(() => _isPressed = false);
    }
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
        child: const Icon(Icons.more_vert, color: Color(0xFF999999), size: 20),
      ),
    );
  }
}
