import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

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
  final String? bookListTitle;

  CommunityPost({
    required this.id,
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
    this.bookListTitle,
  });

  factory CommunityPost.fromJson(Map<String, dynamic> json) {
    return CommunityPost(
      id: json['id']?.toString() ?? '',
      userName: json['userName'] ?? '',
      avatar: json['avatar'] ?? '',
      isVip: json['isVip'] ?? false,
      timeAgo: json['timeAgo'] ?? '',
      content: json['content'] ?? '',
      views: json['views'] ?? 0,
      comments: json['comments'] ?? 0,
      likes: json['likes'] ?? 0,
      attachmentType: json['attachmentType'] ?? 'none',
      comic: json['comic'] != null ? ComicAttachment.fromJson(json['comic']) : null,
      bookListTitle: json['bookListTitle'],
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

  static Future<CommunityPostResponse> fetchPosts({
    required String channel,
    required String sort,
    int page = 1,
    int pageSize = 10,
  }) async {
    try {
      // 对接 maccms-go 留言/社区接口：gbook/get_list
      final uri = Uri.parse('$baseUrl/gbook/get_list').replace(queryParameters: {
        'page': page.toString(),
        'limit': pageSize.toString(),
      });
      final res = await http.get(uri).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final list = (json['list'] as List? ?? []).whereType<Map>().map((e) {
          final m = Map<String, dynamic>.from(e);
          // gbook 字段映射到社区帖子模型
          return CommunityPost(
            id: (m['gbook_id'] ?? m['id'] ?? '').toString(),
            userName: (m['user_name'] ?? (m['user_id'] != null ? '用户${m['user_id']}' : '匿名用户')).toString(),
            avatar: (m['avatar'] ?? m['user_portrait'] ?? '').toString(),
            isVip: false,
            timeAgo: (m['gbook_time'] ?? m['timeAgo'] ?? '').toString(),
            content: (m['gbook_content'] ?? m['content'] ?? '').toString(),
            views: int.tryParse('${m['views'] ?? 0}') ?? 0,
            comments: (m['gbook_reply'] != null && m['gbook_reply'].toString().isNotEmpty) ? 1 : 0,
            likes: int.tryParse('${m['likes'] ?? 0}') ?? 0,
            attachmentType: 'none',
          );
        }).toList();
        final pageCount = int.tryParse('${json['pagecount'] ?? 0}') ?? 0;
        final curPage = int.tryParse('${json['page'] ?? page}') ?? page;
        final hasMore = pageCount > 0 ? curPage < pageCount : list.length >= pageSize;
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
      backgroundColor: Colors.white,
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
      floatingActionButton: Container(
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
                            color: const Color(0xFF222222),
                          ),
                        ),
                        const SizedBox(height: 5),
                        if (isSelected)
                          Container(
                            width: 18,
                            height: 3.5,
                            decoration: BoxDecoration(
                              color: const Color(0xFF222222),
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
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F5F5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(_sorts.length, (index) {
                final isSelected = _selectedSortIndex == index;
                return GestureDetector(
                  onTap: () {
                    setState(() => _selectedSortIndex = index);
                    _loadPosts(refresh: true);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFFF5C644) : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _sorts[index],
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? Colors.white : const Color(0xFF555555),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  // 单条帖子卡片
  Widget _buildPostItem(CommunityPost post) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 用户信息行
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _buildAvatar(post.avatar),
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
              const Icon(Icons.more_vert, color: Color(0xFF999999), size: 20),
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
            _buildListAttachmentCard(post.bookListTitle!),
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
  Widget _buildListAttachmentCard(String title) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: Row(
        children: [
          _buildDefaultEggAvatar(),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF222222),
              ),
            ),
          ),
          const Icon(Icons.chevron_right, color: Color(0xFF888888), size: 20),
        ],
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
