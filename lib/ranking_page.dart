import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'comic_detail_page.dart';

// ============================================================================
// 1. 数据模型
// ============================================================================

class RankingComic {
  final String id;
  final int rank;
  final String title;
  final String cover;
  final String episode;
  final String popularity;

  RankingComic({
    required this.id,
    required this.rank,
    required this.title,
    required this.cover,
    required this.episode,
    required this.popularity,
  });

  factory RankingComic.fromJson(Map<String, dynamic> json) {
    return RankingComic(
      id: (json['id'] ?? json['manga_id'] ?? '').toString(),
      rank: int.tryParse('${json['rank'] ?? 0}') ?? 0,
      title: (json['title'] ?? json['manga_name'] ?? '').toString(),
      cover: (json['cover'] ?? json['manga_pic'] ?? '').toString(),
      episode: (json['episode'] ?? json['manga_remarks'] ?? '').toString(),
      popularity: (json['popularity'] ?? _formatHits(json['manga_hits'])).toString(),
    );
  }

  static String _formatHits(dynamic hits) {
    final n = int.tryParse('${hits ?? 0}') ?? 0;
    if (n >= 10000) {
      final w = (n / 10000).toStringAsFixed(1);
      return '${w}万';
    }
    return '$n';
  }
}

class RankingResponse {
  final String region;
  final List<RankingComic> top3;
  final List<RankingComic> rest;

  RankingResponse({
    required this.region,
    required this.top3,
    required this.rest,
  });
}

// ============================================================================
// 2. 排行榜 API 服务
// ============================================================================

class RankingApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const bool enableMockFallback = ApiConfig.enableMockFallback;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Future<List<String>> fetchRegions() async {
    try {
      // 地区扩展：优先从后端漫画数据提取地区；失败再从类型名兜底
      final res = await http
          .get(Uri.parse('$baseUrl/manga/get_list').replace(queryParameters: {'page': '1', 'limit': '100'}))
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final set = <String>{};
        for (final item in (json['list'] as List? ?? [])) {
          if (item is! Map) continue;
          final area = (item['manga_area'] ?? '').toString().trim();
          if (area.isEmpty) continue;
          for (final a in area.split(RegExp(r'[,，/| ]+'))) {
            final v = a.trim();
            if (v.isNotEmpty) set.add(v);
          }
        }
        if (set.isNotEmpty) return set.toList();
      }
      throw Exception('no regions');
    } catch (e) {
      if (enableMockFallback) return ['日漫', '国漫', '韩漫'];
      rethrow;
    }
  }

  static Future<RankingResponse> fetchRanking(String region) async {
    try {
      final uri = Uri.parse('$baseUrl/manga/get_list').replace(queryParameters: {
        'page': '1',
        'limit': '32',
        'order': 'hits',
        'area': region,
      });
      final res = await http.get(uri).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final list = (json['list'] as List? ?? []).whereType<Map>().toList();
        final comics = <RankingComic>[];
        for (var i = 0; i < list.length && i < 32; i++) {
          final m = Map<String, dynamic>.from(list[i]);
          m['rank'] = i + 1;
          comics.add(RankingComic.fromJson(m));
        }

        // 按展示顺序构造 top3：[第2, 第1, 第3]
        List<RankingComic> top3 = [];
        List<RankingComic> rest = [];
        if (comics.length >= 3) {
          top3 = [comics[1], comics[0], comics[2]];
          rest = comics.sublist(3);
        } else {
          // 不足3个时按原顺序展示
          top3 = comics;
          rest = [];
        }

        return RankingResponse(region: region, top3: top3, rest: rest);
      }
      throw Exception('HTTP ${res.statusCode}');
    } catch (e) {
      if (enableMockFallback) return _mockRanking(region);
      rethrow;
    }
  }

  static RankingResponse _mockRanking(String region) {
    RankingResponse build(String region, List<RankingComic> all) {
      final top3 = all.length >= 3 ? [all[1], all[0], all[2]] : all;
      final rest = all.length >= 3 ? all.sublist(3) : <RankingComic>[];
      return RankingResponse(region: region, top3: top3, rest: rest);
    }

    if (region == '日漫') {
      return build('日漫', [
        RankingComic(id: 'jp1', rank: 1, title: '葬送的芙莉莲', cover: 'https://picsum.photos/seed/jp_rank1/300/400', episode: '更新至第140话', popularity: '185.0万'),
        RankingComic(id: 'jp2', rank: 2, title: '我，当备胎女友就行了', cover: 'https://picsum.photos/seed/jp_rank2/300/400', episode: '更新至第58话', popularity: '98.2万'),
        RankingComic(id: 'jp3', rank: 3, title: '古见同学是沟通鲁蛇', cover: 'https://picsum.photos/seed/jp_rank3/300/400', episode: '更新至第480话', popularity: '92.4万'),
        RankingComic(id: 'jp4', rank: 4, title: '魔都精兵的奴隶', cover: 'https://picsum.photos/seed/jp_rank4/300/400', episode: '更新至第142话', popularity: '88.1万'),
      ]);
    }
    return build(region == '韩漫' ? '韩漫' : '国漫', [
      RankingComic(id: 'cn1', rank: 1, title: '我！天命大反派', cover: 'https://picsum.photos/seed/cn_rank1/300/400', episode: '更新至393话', popularity: '164.5万'),
      RankingComic(id: 'cn2', rank: 2, title: '一人之下', cover: 'https://picsum.photos/seed/cn_rank2/300/400', episode: '更新至850话', popularity: '119.4万'),
      RankingComic(id: 'cn3', rank: 3, title: '魔皇大管家', cover: 'https://picsum.photos/seed/cn_rank3/300/400', episode: '更新至970话', popularity: '119.0万'),
      RankingComic(id: 'cn4', rank: 4, title: '我的徒弟都是大反派', cover: 'https://picsum.photos/seed/cn_rank4/300/400', episode: '更新至601话', popularity: '85.6万'),
      RankingComic(id: 'cn5', rank: 5, title: '顶级气运，悄悄修炼千年', cover: 'https://picsum.photos/seed/cn_rank5/300/400', episode: '更新至307话', popularity: '80.0万'),
      RankingComic(id: 'cn6', rank: 6, title: '大爱仙尊', cover: 'https://picsum.photos/seed/cn_rank6/300/400', episode: '更新至35话', popularity: '77.5万'),
    ]);
  }
}

// ============================================================================
// 3. 排行榜页面 (RankingPage)
// ============================================================================

class RankingPage extends StatefulWidget {
  const RankingPage({super.key});

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage> {
  List<String> _regions = [];
  int _selectedIndex = 0;

  RankingResponse? _data;
  bool _loading = true;
  bool _loadingRegions = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() {
      _loadingRegions = true;
      _loading = true;
    });
    try {
      final regions = await RankingApiService.fetchRegions();
      if (!mounted) return;
      setState(() {
        _regions = regions;
        _loadingRegions = false;
        _selectedIndex = 0;
      });
      if (_regions.isNotEmpty) {
        await _loadRanking();
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _regions = [];
        _loadingRegions = false;
        _loading = false;
      });
    }
  }

  Future<void> _loadRanking() async {
    if (_regions.isEmpty) return;
    setState(() => _loading = true);
    try {
      final res = await RankingApiService.fetchRanking(_regions[_selectedIndex]);
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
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
            // 顶部 AppBar
            SizedBox(
              height: 50,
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
                  const Text(
                    '排行榜',
                    style: TextStyle(
                      fontSize: 18.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF222222),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // 地区 Tab（来自后端地区扩展）
            if (_regions.isNotEmpty) _buildRegionTabs(),
            const SizedBox(height: 22),
            // 内容区
            Expanded(
              child: (_loading || _loadingRegions)
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
                  : (_data == null || (_data!.top3.isEmpty && _data!.rest.isEmpty))
                      ? const Center(child: Text('暂无排行数据', style: TextStyle(color: Color(0xFF888888))))
                      : RefreshIndicator(
                          onRefresh: _loadRanking,
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
                            children: [
                              if (_data!.top3.isNotEmpty) _buildTop3Podium(_data!.top3),
                              const SizedBox(height: 20),
                              ..._data!.rest.map((comic) => _buildRestItem(comic)),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  // 地区切换 Tab
  Widget _buildRegionTabs() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(_regions.length, (index) {
          final isSelected = _selectedIndex == index;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_selectedIndex == index) return;
              setState(() => _selectedIndex = index);
              _loadRanking();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                children: [
                  Text(
                    _regions[index],
                    style: TextStyle(
                      fontSize: isSelected ? 17.5 : 16,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                      color: isSelected ? const Color(0xFF222222) : const Color(0xFF777777),
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (isSelected)
                    Container(
                      width: 18,
                      height: 3,
                      decoration: BoxDecoration(
                        color: const Color(0xFF222222),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    )
                  else
                    const SizedBox(height: 3),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  // 前三名领奖台区域
  Widget _buildTop3Podium(List<RankingComic> top3) {
    if (top3.length < 3) {
      // 少于3个时简单横排展示
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < top3.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: _buildPodiumColumn(top3[i], coverHeight: 150)),
          ],
        ],
      );
    }
    final second = top3[0];
    final first = top3[1];
    final third = top3[2];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _buildPodiumColumn(second, coverHeight: 138),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildPodiumColumn(first, coverHeight: 162),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _buildPodiumColumn(third, coverHeight: 138),
          ),
        ),
      ],
    );
  }

  Widget _buildPodiumColumn(RankingComic comic, {required double coverHeight}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: comic.id)));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: coverHeight,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    comic.cover,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEEEEEE)),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(6, 16, 6, 5),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withOpacity(0.62),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: _buildPopularityBadge(comic.popularity),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            comic.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF222222),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            comic.episode,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF888888),
            ),
          ),
        ],
      ),
    );
  }

  // 第4名及以后列表项
  Widget _buildRestItem(RankingComic comic) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: comic.id)));
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 74,
                height: 102,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      comic.cover,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEEEEEE)),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withOpacity(0.65),
                              Colors.transparent,
                            ],
                          ),
                        ),
                        child: _buildPopularityBadge(comic.popularity, iconSize: 11, fontSize: 10.5),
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
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    comic.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF222222),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    comic.episode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF888888),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${comic.rank}',
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                color: Color(0xFF9E9E9E),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 火苗 + 人气文字
  Widget _buildPopularityBadge(String popularity, {double iconSize = 13, double fontSize = 11.5}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.local_fire_department, size: iconSize, color: Colors.white),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            popularity,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              shadows: const [Shadow(color: Colors.black45, blurRadius: 2)],
            ),
          ),
        ),
      ],
    );
  }
}
