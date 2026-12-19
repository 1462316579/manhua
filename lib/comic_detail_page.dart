import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'login_page.dart';
import 'report_bottom_sheet.dart';
import 'reader_page.dart';

// ============================================================================
// 1. 数据模型
// ============================================================================

class ChapterPreview {
  final String id;
  final String title;
  final String thumb; // 配置的封面/兜底封面
  final String sourceUrl; // 章节地址（可用于取正文首图）

  ChapterPreview({required this.id, required this.title, required this.thumb, this.sourceUrl = ''});
}

class RecommendComic {
  final String id;
  final String title;
  final String author;
  final String cover;

  RecommendComic({required this.id, required this.title, required this.author, required this.cover});

  factory RecommendComic.fromJson(Map<String, dynamic> json) {
    return RecommendComic(
      id: (json['id'] ?? json['manga_id'] ?? '').toString(),
      title: (json['title'] ?? json['manga_name'] ?? '').toString(),
      author: (json['author'] ?? json['manga_author'] ?? '').toString(),
      cover: (json['cover'] ?? json['manga_pic'] ?? '').toString(),
    );
  }
}

class ComicDetailData {
  final String id;
  final String title;
  final String bannerUrl;
  final String popularityText;
  final String scoreText;
  final String statusText;
  bool isCollected;
  final String regionTag;
  final String author;
  final List<String> tags;
  final String description;
  final List<ChapterPreview> chapters;
  final List<RecommendComic> recommendations;

  ComicDetailData({
    required this.id,
    required this.title,
    required this.bannerUrl,
    required this.popularityText,
    required this.scoreText,
    required this.statusText,
    required this.isCollected,
    required this.regionTag,
    required this.author,
    required this.tags,
    required this.description,
    required this.chapters,
    required this.recommendations,
  });
}

// ============================================================================
// 2. 详情 API 服务
// ============================================================================

class ComicDetailApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const bool enableMockFallback = ApiConfig.enableMockFallback;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static String _formatHits(dynamic hits) {
    final n = int.tryParse('${hits ?? 0}') ?? 0;
    if (n >= 10000) return '${(n / 10000).toStringAsFixed(1)}万人气值';
    return '$n人气值';
  }

  static Future<ComicDetailData> fetchDetail(String comicId) async {
    try {
      final results = await Future.wait([
        http.get(Uri.parse('$baseUrl/manga/get_detail').replace(queryParameters: {'id': comicId})).timeout(_timeout),
        http.get(Uri.parse('$baseUrl/manga/get_hot')).timeout(_timeout),
      ]);

      final detailRes = results[0];
      final hotRes = results[1];
      if (detailRes.statusCode != 200) throw Exception('HTTP ${detailRes.statusCode}');
      final json = jsonDecode(utf8.decode(detailRes.bodyBytes)) as Map<String, dynamic>;
      if ((json['code'] ?? 0) != 1) throw Exception(json['msg'] ?? 'error');
      final data = Map<String, dynamic>.from((json['data'] ?? {}) as Map);

      final title = (data['manga_name'] ?? '').toString();
      final cover = (data['manga_pic'] ?? '').toString();
      final author = (data['manga_author'] ?? '').toString();
      final area = (data['manga_area'] ?? '').toString();
      final status = ((data['manga_status'] ?? '').toString() == '1' || (data['manga_remarks'] ?? '').toString().contains('连载')) ? '连载' : '完结';
      final score = (data['manga_score'] ?? '').toString();
      final hits = data['manga_hits'];
      final desc = (data['manga_content'] ?? data['manga_blurb'] ?? '').toString().replaceAll(RegExp(r'<[^>]+>'), '').trim();

      final classStr = (data['manga_class'] ?? '').toString();
      final tags = classStr
          .split(RegExp(r'[,，/| ]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      // 章节（从 chapter_list/url 解析，保留完整目录）
      // 支持格式：title$url$thumb（thumb 为可选配置封面）
      final chapters = <ChapterPreview>[];
      final chapterListRaw = (data['manga_chapter_list'] as List? ?? []);
      for (final src in chapterListRaw) {
        if (src is! Map) continue;
        final url = (src['url'] ?? '').toString();
        if (url.isEmpty) continue;
        // 旧版章节分隔是换行；# 可能用于 标题#封面$地址
        List<String> segs = url.split(RegExp(r'[\r\n]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        if (segs.length <= 1) {
          // 兼容旧格式用 # 分隔多章：第1话$url#第2话$url
          final byHash = url.split('#').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          // 但不要把 "标题#封面$地址" 误拆
          if (byHash.length > 1 && !RegExp(r'^[^#\$]+#.+\$').hasMatch(url.trim())) {
            segs = byHash;
          } else {
            segs = url.split(RegExp(r'[\r\n]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          }
        };
        bool isImg(String v) {
          final ls = v.toLowerCase();
          return ls.contains('.jpg') || ls.contains('.jpeg') || ls.contains('.png') || ls.contains('.webp') || ls.contains('.gif');
        }
        bool isUrlLike(String v) => v.startsWith('http://') || v.startsWith('https://') || v.contains('/');
        for (int i = 0; i < segs.length; i++) {
          final s = segs[i];
          final parts = s.split('\$');
          // 格式：章节名#封面图$章节地址（同一段内，旧版换行分章）
          // 也兼容直连多图：章节名#封面图$图1$图2$图3（不使用#分隔图片）
          if (parts.length >= 2 && parts[0].contains('#')) {
            final left = parts[0];
            final hashIdx = left.indexOf('#');
            final title = left.substring(0, hashIdx).trim();
            final configuredThumb = left.substring(hashIdx + 1).trim();
            final rest = parts.sublist(1).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
            final sourceUrl = rest.join('\$');
            if (title.isNotEmpty) {
              chapters.add(ChapterPreview(
                id: sourceUrl.isNotEmpty ? sourceUrl : title,
                title: title,
                thumb: configuredThumb.isNotEmpty ? configuredThumb : cover,
                sourceUrl: sourceUrl,
              ));
            }
            continue;
          }
          // 格式：标题#封面$地址  （分割后变成 ["标题", "封面$地址"]）
          if (parts.length == 1 && !isImg(s) && i + 1 < segs.length && segs[i + 1].contains('\$')) {
            final next = segs[i + 1];
            final np = next.split('\$');
            final a = np.length > 1 ? np[0].trim() : '';
            final b = np.length > 2 ? np.sublist(1).join('\$').trim() : (np.length == 2 ? np[1].trim() : '');
            // next 形如 "封面$地址" 或 "地址$封面"
            String configuredThumb = '';
            String sourceUrl = '';
            if (np.length == 2) {
              final x = np[0].trim();
              final y = np[1].trim();
              if (isImg(x) && isUrlLike(y)) { configuredThumb = x; sourceUrl = y; }
              else if (isImg(y) && isUrlLike(x)) { configuredThumb = y; sourceUrl = x; }
              else { configuredThumb = x; sourceUrl = y; } // 默认 封面$地址
            } else {
              // 多段兜底
              configuredThumb = a;
              sourceUrl = b;
            }
            chapters.add(ChapterPreview(
              id: sourceUrl.isNotEmpty ? sourceUrl : s,
              title: s,
              thumb: configuredThumb.isNotEmpty ? configuredThumb : cover,
              sourceUrl: sourceUrl,
            ));
            i++; // consume next
            continue;
          }

          // 支持“封面使用#区分”：如果该段本身是图片URL且前一章无独立封面，则作为前一章封面
          if (parts.length == 1 && chapters.isNotEmpty && isImg(s) && isUrlLike(s)) {
            final prev = chapters.last;
            if (prev.thumb == cover) {
              chapters[chapters.length - 1] = ChapterPreview(id: prev.id, title: prev.title, thumb: s, sourceUrl: prev.sourceUrl);
            }
            continue;
          }
          if (parts.isEmpty) continue;
          final t = parts[0].trim();
          if (t.isEmpty) continue;
          String sourceUrl = parts.length > 1 ? parts[1].trim() : '';
          String configuredThumb = '';
          if (parts.length > 2) {
            final rest = parts.sublist(1).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
            final allImages = rest.isNotEmpty && rest.every((e) => isUrlLike(e));
            final hasMultiImages = rest.length >= 2 && allImages && !isImg(rest[0]) ? false : (rest.length >= 2 && allImages);
            // 旧版多图直连：标题$图1$图2$图3（不需要#）
            if (hasMultiImages && rest.where((e) => isImg(e)).length >= 2) {
              sourceUrl = rest.join('\$');
              configuredThumb = '';
            } else {
              final a = parts[1].trim();
              final b = parts[2].trim();
              // 支持两种格式：标题$封面$地址（用户指定） / 标题$地址$封面（兼容）
              if (isImg(a) && isUrlLike(b) && !isImg(b)) {
                configuredThumb = a;
                sourceUrl = b;
              } else if (isImg(b) && isUrlLike(a)) {
                configuredThumb = b;
                sourceUrl = a;
              } else {
                // 默认按用户指定：标题$封面$地址
                configuredThumb = a;
                sourceUrl = b;
              }
            }
          }
          chapters.add(ChapterPreview(
            id: sourceUrl.isNotEmpty ? sourceUrl : t,
            title: t,
            thumb: configuredThumb.isNotEmpty ? configuredThumb : cover,
            sourceUrl: sourceUrl,
          ));
        }
        if (chapters.isNotEmpty) break;
      }

      // 猜你喜欢：优先同分类推荐，兜底热门
      final recs = <RecommendComic>[];
      final typeId = (data['type_id'] ?? data['manga_type_id'] ?? '').toString();
      List<dynamic> recRaw = [];
      if (typeId.isNotEmpty && typeId != '0') {
        try {
          // 优先 classify（线上兼容），失败再试 manga/get_list
          final r = await http.get(Uri.parse('$baseUrl/v1/classify').replace(queryParameters: {
            'type_id': typeId, 'page': '1', 'limit': '12'
          })).timeout(_timeout);
          if (r.statusCode == 200) {
            final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
            recRaw = (j['list'] as List? ?? []);
          }
          if (recRaw.isEmpty) {
            final r2 = await http.get(Uri.parse('$baseUrl/manga/get_list').replace(queryParameters: {
              'type_id': typeId, 'page': '1', 'limit': '12'
            })).timeout(_timeout);
            if (r2.statusCode == 200) {
              final j2 = jsonDecode(utf8.decode(r2.bodyBytes)) as Map<String, dynamic>;
              recRaw = (j2['list'] as List? ?? []);
            }
          }
        } catch (_) {}
      }
      if (recRaw.isEmpty && hotRes.statusCode == 200) {
        final hotJson = jsonDecode(utf8.decode(hotRes.bodyBytes)) as Map<String, dynamic>;
        recRaw = (hotJson['list'] as List? ?? []);
      }
      for (final item in recRaw) {
        if (item is! Map) continue;
        final id = (item['manga_id'] ?? item['vod_id'] ?? '').toString();
        if (id == comicId) continue;
        recs.add(RecommendComic.fromJson(Map<String, dynamic>.from(item)));
        if (recs.length >= 6) break;
      }

      return ComicDetailData(
        id: comicId,
        title: title.isNotEmpty ? title : '漫画详情',
        bannerUrl: cover,
        popularityText: _formatHits(hits),
        scoreText: score.isNotEmpty ? '$score评分' : '0评分',
        statusText: status,
        isCollected: false,
        regionTag: area.isNotEmpty ? area : '漫画',
        author: author.isNotEmpty ? author : '未知作者',
        tags: tags,
        description: desc.isNotEmpty ? desc : '暂无简介',
        chapters: chapters,
        recommendations: recs,
      );
    } catch (e) {
      if (enableMockFallback) {
        await Future.delayed(const Duration(milliseconds: 220));
        return _mockDetail(comicId);
      }
      rethrow;
    }
  }

  static Future<bool> toggleCollect(String comicId, bool currentState) async {
    try {
      final uri = Uri.parse('$baseUrl/v1/user/favorites');
      final res = await http.post(uri, headers: _authHeaders(), body: {
        'vod_id': comicId,
        'mid': '12',
      }).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        return (json['code'] ?? 0) == 1;
      }
      return false;
    } catch (_) {
      return true;
    }
  }

  static ComicDetailData _mockDetail(String comicId) {
    return ComicDetailData(
      id: comicId,
      title: '葬送者芙莉莲',
      bannerUrl: 'https://picsum.photos/seed/frieren_banner/800/600',
      popularityText: '1049310人气值',
      scoreText: '9.5评分',
      statusText: '连载',
      isCollected: false,
      regionTag: '日漫',
      author: 'アベツカサ,山田钟人',
      tags: ['搞笑', '冒险'],
      description: '打倒魔王“之后”的勇者一行人中，身为魔法使的芙莉莲同时是一个精灵，她和另外三人有着不一样的地方。她对于生活在“之后”的世界、感受到的事情有着不一样的看法......',
      chapters: [
        ChapterPreview(id: 'ch11', title: '第11话', thumb: 'https://picsum.photos/seed/ch11/240/150'),
        ChapterPreview(id: 'ch12', title: '第12话', thumb: 'https://picsum.photos/seed/ch12/240/150'),
        ChapterPreview(id: 'ch13', title: '第13话', thumb: 'https://picsum.photos/seed/ch13/240/150'),
      ],
      recommendations: [
        RecommendComic(id: 'r1', title: '景虎君回不去了', author: '雪本愁二', cover: 'https://picsum.photos/seed/rec1/300/400'),
        RecommendComic(id: 'r2', title: '成为传怪的男娘...', author: 'けいじろー', cover: 'https://picsum.photos/seed/rec2/300/400'),
        RecommendComic(id: 'r3', title: '长骑美眉', author: '三宅大志', cover: 'https://picsum.photos/seed/rec3/300/400'),
      ],
    );
  }
}

// ============================================================================
// 3. 漫画详情页 (ComicDetailPage)
// ============================================================================

class ComicDetailPage extends StatefulWidget {
  final String comicId;
  const ComicDetailPage({super.key, required this.comicId});

  @override
  State<ComicDetailPage> createState() => _ComicDetailPageState();
}

class _ComicDetailPageState extends State<ComicDetailPage> {
  ComicDetailData? _detail;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    try {
      final data = await ComicDetailApiService.fetchDetail(widget.comicId);
      if (!mounted) return;
      setState(() {
        _detail = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _onToggleCollect() async {
    if (_detail == null) return;
    if (ApiConfig.authToken.isEmpty) {
      final result = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
      if (result == true && mounted) {
        // 登录成功后自动尝试收藏
        final ok = await ComicDetailApiService.toggleCollect(_detail!.id, false);
        if (ok && mounted) {
          setState(() => _detail!.isCollected = true);
        }
      }
      return;
    }
    final next = !_detail!.isCollected;
    setState(() => _detail!.isCollected = next);
    final ok = await ComicDetailApiService.toggleCollect(_detail!.id, !next);
    if (!ok && mounted) {
      setState(() => _detail!.isCollected = !next);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('收藏失败，请重试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _detail == null) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF111111) : Colors.white,
        body: const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644))),
      );
    }

    final data = _detail!;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF111111) : Colors.white,
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildBannerHeader(data),
                  const SizedBox(height: 14),
                  _buildTagsRow(data),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      data.description,
                      style: const TextStyle(
                        fontSize: 15,
                        color: Color(0xFF222222),
                        height: 1.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _buildHighlightSectionHeader(
                    '目录',
                    showMore: true,
                    onMore: () {
                      final d = _detail!;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChapterCatalogPage(
                            comicId: d.id,
                            comicTitle: d.title,
                            cover: d.bannerUrl,
                            chapters: d.chapters,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  _buildChapterPreviewList(data.chapters.take(12).toList()),
                  const SizedBox(height: 24),
                  _buildHighlightSectionHeader('猜你喜欢', showMore: false),
                  const SizedBox(height: 14),
                  _buildRecommendGrid(data.recommendations),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          _buildBottomActionBar(),
        ],
      ),
    );
  }

  Widget _buildBannerHeader(ComicDetailData data) {
    final topPadding = MediaQuery.of(context).padding.top;
    return SizedBox(
      height: 295,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            data.bannerUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: const Color(0xFF7A6A4A)),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withOpacity(0.72),
                  Colors.black.withOpacity(0.15),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.45, 0.85],
              ),
            ),
          ),
          Positioned(
            left: 4,
            right: 4,
            top: topPadding + 6,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left, color: Colors.white, size: 30),
                  onPressed: () => Navigator.pop(context),
                ),
                IconButton(
                  icon: const Icon(Icons.share_outlined, color: Colors.white, size: 22),
                  onPressed: () {},
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        data.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${data.popularityText}  |  ${data.scoreText}  |  ${data.statusText}',
                        style: const TextStyle(
                          color: Color(0xFFEAEAEA),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: _onToggleCollect,
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5C644),
                      borderRadius: BorderRadius.circular(17),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      data.isCollected ? '已收藏' : '+ 收藏',
                      style: const TextStyle(
                        color: Color(0xFF222222),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagsRow(ComicDetailData data) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _buildTagChip(data.regionTag, isYellow: true),
          const SizedBox(width: 8),
          _buildTagChip(data.author, isYellow: false),
          ...data.tags.map((t) => Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _buildTagChip(t, isYellow: false),
              )),
        ],
      ),
    );
  }

  Widget _buildTagChip(String label, {required bool isYellow}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5.5),
      decoration: BoxDecoration(
        color: isYellow ? const Color(0xFFFFF7DC) : const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isYellow ? const Color(0xFFD9A326) : const Color(0xFF777777),
        ),
      ),
    );
  }

  Widget _buildHighlightSectionHeader(String title, {bool showMore = false, VoidCallback? onMore}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 1,
                child: Container(height: 8, color: const Color(0xFFF8D568)),
              ),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF222222),
                ),
              ),
            ],
          ),
          if (showMore)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onMore,
              child: const Row(
                children: [
                  Text('更多', style: TextStyle(fontSize: 13.5, color: Color(0xFF888888))),
                  Icon(Icons.chevron_right, size: 18, color: Color(0xFF888888)),
                ],
              ),
            ),
        ],
      ),
    );
  }


  Widget _buildChapterPreviewList(List<ChapterPreview> chapters) {
    if (chapters.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Text('暂无章节', style: TextStyle(color: Color(0xFF888888))),
      );
    }
    final d = _detail!;
    return SizedBox(
      height: 98,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: chapters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final ch = chapters[index];
          return GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ReaderPage(comicId: d.id, comicTitle: d.title, cover: d.bannerUrl)),
              );
            },
            child: SizedBox(
              width: 112,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: _ChapterThumb(
                      comicId: d.id,
                      chapter: ch,
                      fallbackCover: d.bannerUrl,
                      width: 112,
                      height: 70,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ch.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF777777)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRecommendGrid(List<RecommendComic> list) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 12,
        childAspectRatio: 0.56,
      ),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final item = list[index];
        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: item.id)),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    item.cover,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEEEEEE)),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF222222),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF888888)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomActionBar() {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, bottomPadding + 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        border: Border(top: BorderSide(color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F2), width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: GestureDetector(
              onTap: () {
                final d = _detail;
                if (d == null) return;
                ReportBottomSheet.show(context, targetType: '漫画详情', targetId: d.id);
              },
              child: const Center(
                child: Text(
                  '举报',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF888888),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 7,
            child: GestureDetector(
              onTap: () {
                final d = _detail!;
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ReaderPage(comicId: d.id, comicTitle: d.title, cover: d.bannerUrl)),
                );
              },
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFF5C644),
                  borderRadius: BorderRadius.circular(22),
                ),
                alignment: Alignment.center,
                child: const Text(
                  '继续阅读',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF222222),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 4. 目录更多页面
// ============================================================================

class ChapterCatalogPage extends StatefulWidget {
  final String comicId;
  final String comicTitle;
  final String cover;
  final List<ChapterPreview> chapters;

  const ChapterCatalogPage({
    super.key,
    required this.comicId,
    required this.comicTitle,
    required this.cover,
    required this.chapters,
  });

  @override
  State<ChapterCatalogPage> createState() => _ChapterCatalogPageState();
}

class _ChapterCatalogPageState extends State<ChapterCatalogPage> {
  bool _ascending = true;

  @override
  Widget build(BuildContext context) {
    final chapters = _ascending ? widget.chapters : widget.chapters.reversed.toList();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF111111) : Colors.white,
      appBar: AppBar(
        backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111111) : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, color: Color(0xFF222222), size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: const Text(
          '目录',
          style: TextStyle(color: Color(0xFF222222), fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.comicTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, color: Color(0xFF888888)),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _ascending = !_ascending),
                  child: Row(
                    children: [
                      Icon(
                        _ascending ? Icons.arrow_downward : Icons.arrow_upward,
                        size: 16,
                        color: const Color(0xFF888888),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _ascending ? '正序' : '倒序',
                        style: const TextStyle(fontSize: 13.5, color: Color(0xFF888888)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '共 ${widget.chapters.length} 话',
              style: const TextStyle(fontSize: 13, color: Color(0xFF999999)),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: chapters.isEmpty
                ? const Center(child: Text('暂无章节', style: TextStyle(color: Color(0xFF888888))))
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 2.2,
                    ),
                    itemCount: chapters.length,
                    itemBuilder: (context, index) {
                      final ch = chapters[index];
                      return GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ReaderPage(
                                comicId: widget.comicId,
                                comicTitle: widget.comicTitle,
                                cover: widget.cover,
                              ),
                            ),
                          );
                        },
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF7F7F7),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFEEEEEE)),
                          ),
                          child: Text(
                            ch.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, color: Color(0xFF333333)),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ChapterThumb extends StatefulWidget {
  final String comicId;
  final ChapterPreview chapter;
  final String fallbackCover;
  final double width;
  final double height;

  const _ChapterThumb({
    required this.comicId,
    required this.chapter,
    required this.fallbackCover,
    required this.width,
    required this.height,
  });

  @override
  State<_ChapterThumb> createState() => _ChapterThumbState();
}

class _ChapterThumbState extends State<_ChapterThumb> {
  static final Map<String, String> _cache = {};
  String? _resolved;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  String get _cacheKey => '${widget.comicId}__${widget.chapter.id}__${widget.chapter.title}';

  bool _isImageUrl(String url) {
    final u = url.toLowerCase();
    return u.startsWith('http://') || u.startsWith('https://');
  }

  Future<void> _resolve() async {
    final ch = widget.chapter;
    // 1) 配置了章节封面（非回退封面）
    if (ch.thumb.isNotEmpty && ch.thumb != widget.fallbackCover && _isImageUrl(ch.thumb)) {
      _set(ch.thumb);
      return;
    }

    // 缓存
    final cached = _cache[_cacheKey];
    if (cached != null && cached.isNotEmpty) {
      _set(cached);
      return;
    }

    // 2) 尝试从章节正文取第一张图
    try {
      final res = await ReaderApiService.fetchChapterContent(
        comicId: widget.comicId,
        chapterId: ch.sourceUrl.isNotEmpty ? ch.sourceUrl : ch.id,
        line: '默认线路',
      );
      if (res.images.isNotEmpty) {
        final first = res.images.first;
        _cache[_cacheKey] = first;
        _set(first);
        return;
      }
    } catch (_) {}

    // 2b) 如果章节地址本身就是图片，直接用
    if (ch.sourceUrl.isNotEmpty && _isImageUrl(ch.sourceUrl)) {
      final u = ch.sourceUrl;
      final lower = u.toLowerCase();
      if (lower.contains('.jpg') || lower.contains('.jpeg') || lower.contains('.png') || lower.contains('.webp') || lower.contains('.gif')) {
        _cache[_cacheKey] = u;
        _set(u);
        return;
      }
    }

    // 3) 回退漫画封面
    _set(widget.fallbackCover);
  }

  void _set(String url) {
    if (!mounted) return;
    setState(() => _resolved = url);
  }

  @override
  Widget build(BuildContext context) {
    final url = _resolved ?? (widget.chapter.thumb.isNotEmpty ? widget.chapter.thumb : widget.fallbackCover);
    if (url.isEmpty) {
      return Container(width: widget.width, height: widget.height, color: const Color(0xFFEEEEEE));
    }
    return Image.network(
      url,
      width: widget.width,
      height: widget.height,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        width: widget.width,
        height: widget.height,
        color: const Color(0xFFEEEEEE),
      ),
    );
  }
}
