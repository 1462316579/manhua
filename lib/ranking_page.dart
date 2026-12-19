import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'comic_detail_page.dart';

class RankingComic {
  final String id;
  final int rank;
  final String title;
  final String cover;
  final String episode;
  final String popularity;

  RankingComic({required this.id, required this.rank, required this.title, required this.cover, required this.episode, required this.popularity});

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
    if (n >= 10000) return '${(n / 10000).toStringAsFixed(1)}万';
    return '$n';
  }
}

class RankingResponse {
  final String category;
  final List<RankingComic> top3;
  final List<RankingComic> rest;
  RankingResponse({required this.category, required this.top3, required this.rest});
}

class RankingCategory {
  final String id;
  final String name;
  const RankingCategory({required this.id, required this.name});
}

class RankingApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Future<List<RankingCategory>> fetchCategories() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/v1/types').replace(queryParameters: {'type_mid': '12'})).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final list = (json['list'] as List? ?? []).whereType<Map>().map((e) {
          return RankingCategory(
            id: (e['type_id'] ?? '').toString(),
            name: (e['type_name'] ?? '').toString(),
          );
        }).where((e) => e.name.isNotEmpty && e.id.isNotEmpty).toList();
        if (list.isNotEmpty) return list;
      }
    } catch (_) {}
    return const [];
  }

  static Future<RankingResponse> fetchRanking(RankingCategory category) async {
    final uri = Uri.parse('$baseUrl/manga/get_list').replace(queryParameters: {
      'page': '1',
      'limit': '32',
      'order': 'hits',
      'type_id': category.id,
    });
    final res = await http.get(uri).timeout(_timeout);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final list = (json['list'] as List? ?? []).whereType<Map>().toList();
    final comics = <RankingComic>[];
    for (var i = 0; i < list.length && i < 32; i++) {
      final m = Map<String, dynamic>.from(list[i]);
      m['rank'] = i + 1;
      comics.add(RankingComic.fromJson(m));
    }
    List<RankingComic> top3 = [];
    List<RankingComic> rest = [];
    if (comics.length >= 3) {
      top3 = [comics[1], comics[0], comics[2]];
      rest = comics.sublist(3);
    } else {
      top3 = comics;
      rest = [];
    }
    return RankingResponse(category: category.name, top3: top3, rest: rest);
  }
}

class RankingPage extends StatefulWidget {
  const RankingPage({super.key});

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage> {
  List<RankingCategory> _categories = [];
  int _selectedIndex = 0;
  RankingResponse? _data;
  bool _loading = true;
  bool _loadingCategories = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() { _loadingCategories = true; _loading = true; });
    try {
      final categories = await RankingApiService.fetchCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _loadingCategories = false;
        _selectedIndex = 0;
      });
      if (_categories.isNotEmpty) {
        await _loadRanking();
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() { _categories = []; _loadingCategories = false; _loading = false; });
    }
  }

  Future<void> _loadRanking() async {
    if (_categories.isEmpty) return;
    setState(() => _loading = true);
    try {
      final res = await RankingApiService.fetchRanking(_categories[_selectedIndex]);
      if (!mounted) return;
      setState(() { _data = res; _loading = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF111111) : Colors.white;
    final titleColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(
              height: 50,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 4,
                    child: IconButton(
                      icon: Icon(Icons.chevron_left, size: 28, color: titleColor),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  Text('排行榜', style: TextStyle(fontSize: 18.5, fontWeight: FontWeight.w800, color: titleColor)),
                ],
              ),
            ),
            Expanded(
              child: _loadingCategories
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
                  : _categories.isEmpty
                      ? Center(child: Text('暂无分类', style: TextStyle(color: isDark ? const Color(0xFF8E8E93) : const Color(0xFF888888))))
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLeftSidebar(isDark),
                            Expanded(
                              child: _loading
                                  ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
                                  : _data == null
                                      ? Center(child: Text('暂无数据', style: TextStyle(color: isDark ? const Color(0xFF8E8E93) : const Color(0xFF888888))))
                                      : RefreshIndicator(
                                          onRefresh: _loadRanking,
                                          child: SingleChildScrollView(
                                            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                                            child: Padding(
                                              padding: const EdgeInsets.fromLTRB(10, 8, 14, 20),
                                              child: Column(children: [_buildTop3Podium(_data!.top3), const SizedBox(height: 18), _buildRestList(_data!.rest)]),
                                            ),
                                          ),
                                        ),
                            ),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeftSidebar(bool isDark) {
    return Container(
      width: 72,
      color: isDark ? const Color(0xFF161616) : const Color(0xFFF8F8F8),
      child: ListView.builder(
        itemCount: _categories.length,
        itemBuilder: (context, index) {
          final isSelected = index == _selectedIndex;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_selectedIndex == index) return;
              setState(() => _selectedIndex = index);
              _loadRanking();
            },
            child: Container(
              height: 56,
              color: isSelected ? (isDark ? const Color(0xFF111111) : Colors.white) : Colors.transparent,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (isSelected)
                    Positioned(left: 0, top: 14, bottom: 14, child: Container(width: 3, decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(2)))),
                  Text(
                    _categories[index].name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                      color: isSelected ? (isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222)) : (isDark ? const Color(0xFF8E8E93) : const Color(0xFF888888)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTop3Podium(List<RankingComic> top3) {
    if (top3.isEmpty) return const SizedBox.shrink();
    final List<RankingComic?> ordered = top3.length >= 3 ? [top3[0], top3[1], top3[2]] : [null, top3.isNotEmpty ? top3[0] : null, top3.length > 1 ? top3[1] : null];
    const heights = [138.0, 170.0, 124.0];
    const margins = [0.0, 0.0, 0.0];
    const badgeTexts = ['2', '1', '3'];
    const badgeColors = [Color(0xFFB9C6D8), Color(0xFFF2C04A), Color(0xFFB98567)];

    return SizedBox(
      height: 245,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(3, (i) {
          final comic = ordered[i];
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: i == 1 ? 4 : 0, right: i == 1 ? 4 : 0, top: margins[i]),
              child: comic == null ? const SizedBox() : _buildTop3Item(comic: comic, imageHeight: heights[i], badgeText: badgeTexts[i], badgeColor: badgeColors[i], isCenter: i == 1),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildTop3Item({required RankingComic comic, required double imageHeight, required String badgeText, required Color badgeColor, required bool isCenter}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nameColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    final subColor = isDark ? const Color(0xFF8E8E93) : const Color(0xFF999999);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: comic.id))),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(comic.cover, width: double.infinity, height: imageHeight, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(width: double.infinity, height: imageHeight, color: const Color(0xFFEEEEEE))),
              ),
              Positioned(left: -2, bottom: -10, child: _buildRankBadge(badgeText, badgeColor, big: isCenter)),
            ],
          ),
          const SizedBox(height: 14),
          Text(comic.title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
              style: TextStyle(fontSize: isCenter ? 15.5 : 14.5, fontWeight: FontWeight.w700, color: nameColor)),
          const SizedBox(height: 4),
          Text('人气 ${comic.popularity}', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: subColor, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildRankBadge(String text, Color color, {bool big = false}) {
    return SizedBox(
      width: big ? 34 : 30,
      height: big ? 34 : 30,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.bookmark, size: big ? 36 : 32, color: color),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildRestList(List<RankingComic> rest) {
    if (rest.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    final subColor = isDark ? const Color(0xFF8E8E93) : const Color(0xFF777777);
    final rankColor = isDark ? const Color(0xFF9A9A9A) : const Color(0xFFB8B8B8);
    return Column(
      children: rest.map((comic) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: comic.id))),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(comic.cover, width: 112, height: 150, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(width: 112, height: 150, color: const Color(0xFFEEEEEE))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 150,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 2),
                        Text(comic.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: titleColor)),
                        const SizedBox(height: 8),
                        Text(comic.episode, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: subColor)),
                        const Spacer(),
                        Row(
                          children: [
                            const Icon(Icons.local_fire_department, size: 16, color: Color(0xFFFF6A3D)),
                            const SizedBox(width: 4),
                            Expanded(child: Text('人气 ${comic.popularity}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: subColor, fontWeight: FontWeight.w500))),
                            Text('${comic.rank}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: rankColor, fontStyle: FontStyle.italic)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
