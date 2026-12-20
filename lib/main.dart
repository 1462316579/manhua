import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'community_page.dart';
import 'bookshelf_page.dart';
import 'mine_page.dart';
import 'splash_page.dart';
import 'reader_page.dart';
import 'comic_detail_page.dart';
import 'ranking_page.dart';
import 'reading_history.dart';
import 'theme_controller.dart';
import 'announcement_dialog.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.load();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
  runApp(const ComicApp());
}

class ComicApp extends StatelessWidget {
  const ComicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ThemeController.isDark,
      builder: (context, isDark, _) {
        SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        ));
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: '漫画App',
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          theme: ThemeData(
            brightness: Brightness.light,
            scaffoldBackgroundColor: const Color(0xFFF8F8F8),
            fontFamily: 'PingFang SC',
            colorScheme: const ColorScheme.light(primary: Color(0xFFF5C644)),
            useMaterial3: false,
          ),
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF111111),
            fontFamily: 'PingFang SC',
            colorScheme: const ColorScheme.dark(primary: Color(0xFFF5C644), surface: Color(0xFF1C1C1E)),
            useMaterial3: false,
          ),
          home: const SplashPage(nextPage: MainScaffold()),
        );
      },
    );
  }
}

// ============================================================================
// 1. 数据模型层 (Models)
// ============================================================================

class ComicItem {
  final String id;
  final String title;
  final String cover;
  final String? episode; // 如 "更新至36话"
  final String? rank;    // 如 "1"

  ComicItem({
    required this.id,
    required this.title,
    required this.cover,
    this.episode,
    this.rank,
  });

  factory ComicItem.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? json['manga_id'] ?? json['vod_id'] ?? '').toString();
    final title = (json['title'] ?? json['manga_name'] ?? json['vod_name'] ?? '').toString();
    final cover = (json['cover'] ?? json['manga_pic'] ?? json['vod_pic'] ?? json['image_url'] ?? '').toString();
    final episode = (json['episode'] ?? json['manga_remarks'] ?? json['vod_remarks'])?.toString();
    final rank = json['rank']?.toString();
    return ComicItem(
      id: id,
      title: title,
      cover: cover,
      episode: (episode != null && episode.isNotEmpty) ? episode : null,
      rank: (rank != null && rank.isNotEmpty) ? rank : null,
    );
  }
}

class BannerData {
  final String id;
  final String title;
  final String subTitle;
  final String imageUrl;

  BannerData({required this.id, required this.title, required this.subTitle, required this.imageUrl});

  factory BannerData.fromJson(Map<String, dynamic> json) {
    return BannerData(
      id: (json['id'] ?? json['manga_id'] ?? json['vod_id'] ?? '').toString(),
      title: (json['title'] ?? json['manga_name'] ?? json['vod_name'] ?? '').toString(),
      subTitle: (json['subTitle'] ?? json['subtitle'] ?? json['manga_remarks'] ?? json['vod_remarks'] ?? '').toString(),
      imageUrl: (json['imageUrl'] ?? json['cover'] ?? json['manga_pic'] ?? json['vod_pic'] ?? '').toString(),
    );
  }
}

class HomeData {
  final List<String> tabs;
  final BannerData? banner;
  final List<ComicItem> hotJapanese;
  final List<ComicItem> selectedChinese;
  final List<ComicItem> selectedKorean;

  HomeData({
    required this.tabs,
    required this.banner,
    required this.hotJapanese,
    required this.selectedChinese,
    required this.selectedKorean,
  });

  factory HomeData.fromJson(Map<String, dynamic> json) {
    final bannerJson = json['banner'];
    return HomeData(
      tabs: List<String>.from(json['tabs'] ?? []),
      banner: bannerJson is Map<String, dynamic> ? BannerData.fromJson(bannerJson) : null,
      hotJapanese: (json['hotJapanese'] as List? ?? []).map((e) => ComicItem.fromJson(e)).toList(),
      selectedChinese: (json['selectedChinese'] as List? ?? []).map((e) => ComicItem.fromJson(e)).toList(),
      selectedKorean: (json['selectedKorean'] as List? ?? []).map((e) => ComicItem.fromJson(e)).toList(),
    );
  }
}

class CategoryMeta {
  final List<String> genres;
  final List<String> regions;
  final List<String> statuses;

  CategoryMeta({required this.genres, required this.regions, required this.statuses});

  factory CategoryMeta.fromJson(Map<String, dynamic> json) {
    return CategoryMeta(
      genres: List<String>.from(json['genres'] ?? []),
      regions: List<String>.from(json['regions'] ?? []),
      statuses: List<String>.from(json['statuses'] ?? []),
    );
  }
}

class ComicListResponse {
  final List<ComicItem> list;
  final bool hasMore;

  ComicListResponse({required this.list, required this.hasMore});

  factory ComicListResponse.fromJson(Map<String, dynamic> json) {
    return ComicListResponse(
      list: (json['list'] as List? ?? []).map((e) => ComicItem.fromJson(e)).toList(),
      hasMore: json['hasMore'] ?? false,
    );
  }
}

// ============================================================================
// 2. 后端 API 服务层 (ApiService)
// ============================================================================

class ApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const bool enableMockFallback = ApiConfig.enableMockFallback;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Uri _uri(String path, [Map<String, String>? query]) {
    final uri = Uri.parse('$baseUrl$path');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query);
  }

  static List<ComicItem> _mapComicList(dynamic raw) {
    final list = (raw as List? ?? []);
    return list
        .whereType<Map>()
        .map((e) => ComicItem.fromJson(Map<String, dynamic>.from(e)))
        .where((c) => c.id.isNotEmpty && c.title.isNotEmpty && c.cover.isNotEmpty)
        .toList();
  }

  // 获取首页数据（对接 maccms-go：manga/get_hot + manga/get_latest + v1/types + 推荐9轮播）
  static Future<HomeData> fetchHomeData() async {
    try {
      final results = await Future.wait([
        http.get(_uri('/manga/get_hot')).timeout(_timeout),
        http.get(_uri('/manga/get_latest')).timeout(_timeout),
        http.get(_uri('/v1/types', {'type_mid': '12'})).timeout(_timeout),
        http.get(_uri('/manga/get_list', {'level': '9', 'limit': '5', 'page': '1'})).timeout(_timeout),
      ]);

      final hotRes = results[0];
      final latestRes = results[1];
      final typesRes = results[2];
      final bannerRes = results[3];

      if (hotRes.statusCode != 200 || latestRes.statusCode != 200) {
        throw Exception('HTTP ${hotRes.statusCode}/${latestRes.statusCode}');
      }

      final hotJson = jsonDecode(utf8.decode(hotRes.bodyBytes)) as Map<String, dynamic>;
      final latestJson = jsonDecode(utf8.decode(latestRes.bodyBytes)) as Map<String, dynamic>;

      final hotList = _mapComicList(hotJson['list']);
      final latestList = _mapComicList(latestJson['list']);

      // tabs 来自后端漫画分类（type_mid=12），不使用硬编码
      List<String> tabs = ['推荐'];
      if (typesRes.statusCode == 200) {
        final typesJson = jsonDecode(utf8.decode(typesRes.bodyBytes)) as Map<String, dynamic>;
        final typeList = (typesJson['list'] as List? ?? [])
            .whereType<Map>()
            .map((e) => (e['type_name'] ?? '').toString())
            .where((e) => e.isNotEmpty)
            .toList();
        if (typeList.isNotEmpty) {
          tabs = ['推荐', ...typeList];
        }
      }

      // 轮播图：后端推荐9（manga_level=9），没有则不显示
      BannerData? banner;
      if (bannerRes.statusCode == 200) {
        final bannerJson = jsonDecode(utf8.decode(bannerRes.bodyBytes)) as Map<String, dynamic>;
        final raw = (bannerJson['list'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        // 仅当存在真正的推荐9(level=9)数据时才显示轮播图（且数据有效）
        final level9 = raw.where((m) {
          final level = '${m['manga_level'] ?? m['level'] ?? ''}' == '9';
          final id = (m['manga_id'] ?? m['vod_id'] ?? m['id'] ?? '').toString().trim();
          final name = (m['manga_name'] ?? m['vod_name'] ?? m['name'] ?? '').toString().trim();
          final cover = (m['manga_pic'] ?? m['vod_pic'] ?? m['cover'] ?? '').toString().trim();
          return level && id.isNotEmpty && name.isNotEmpty && cover.isNotEmpty;
        }).toList();
        if (level9.isNotEmpty) {
          final m = level9.first;
          final b = ComicItem.fromJson(m);
          banner = BannerData(
            id: b.id,
            title: (m['manga_remarks'] ?? m['vod_remarks'] ?? '').toString(),
            subTitle: b.title,
            imageUrl: b.cover,
          );
        }
      }

      // 将真实数据分组填充到首页各区块（不足时复用）
      List<ComicItem> pick(List<ComicItem> src, int start, int count) {
        if (src.isEmpty) return [];
        final out = <ComicItem>[];
        for (var i = 0; i < count; i++) {
          out.add(src[(start + i) % src.length]);
        }
        return out;
      }

      final hotJapanese = hotList.isNotEmpty ? pick(hotList, 0, 4) : <ComicItem>[];
      final selectedChinese = latestList.isNotEmpty ? pick(latestList, 0, 4) : <ComicItem>[];
      final selectedKorean = (latestList.length > 4 ? latestList.sublist(4) : latestList).isNotEmpty
          ? pick(latestList.length > 4 ? latestList.sublist(4) : latestList, 0, 3)
          : <ComicItem>[];

      // 给热播区第一项补 rank
      if (hotJapanese.isNotEmpty) {
        hotJapanese[0] = ComicItem(
          id: hotJapanese[0].id,
          title: hotJapanese[0].title,
          cover: hotJapanese[0].cover,
          episode: hotJapanese[0].episode,
          rank: '1',
        );
      }

      return HomeData(
        tabs: tabs,
        banner: banner,
        hotJapanese: hotJapanese,
        selectedChinese: selectedChinese,
        selectedKorean: selectedKorean,
      );
    } catch (e) {
      if (enableMockFallback) return _mockHomeData();
      rethrow;
    }
  }

  // 获取分类筛选标签（后端：v1/types + manga/get_list 提取扩展分类/地区/状态）
  static Future<CategoryMeta> fetchCategoryMeta() async {
    try {
      final results = await Future.wait([
        http.get(_uri('/v1/types', {'type_mid': '12'})).timeout(_timeout),
        http.get(_uri('/manga/get_list', {'page': '1', 'limit': '100'})).timeout(_timeout),
      ]);

      final typesRes = results[0];
      final listRes = results[1];

      final typeNames = <String>{};
      if (typesRes.statusCode == 200) {
        final json = jsonDecode(utf8.decode(typesRes.bodyBytes)) as Map<String, dynamic>;
        for (final t in (json['list'] as List? ?? [])) {
          if (t is! Map) continue;
          final name = (t['type_name'] ?? '').toString().trim();
          if (name.isNotEmpty) typeNames.add(name);
        }
      }

      final classSet = <String>{};
      final regionsSet = <String>{};
      final statusesSet = <String>{};
      if (listRes.statusCode == 200) {
        final json = jsonDecode(utf8.decode(listRes.bodyBytes)) as Map<String, dynamic>;
        for (final item in (json['list'] as List? ?? [])) {
          if (item is! Map) continue;
          final cls = (item['manga_class'] ?? item['vod_class'] ?? '').toString().trim();
          if (cls.isNotEmpty) {
            for (final c in cls.split(RegExp(r'[,，/| ]+'))) {
              final v = c.trim();
              if (v.isEmpty) continue;
              if (v == '连载中' || v == '已完结' || v == '完结') {
                statusesSet.add(v == '完结' ? '已完结' : v);
                continue;
              }
              classSet.add(v);
            }
          }
          final area = (item['manga_area'] ?? item['area'] ?? '').toString().trim();
          if (area.isNotEmpty) {
            for (final a in area.split(RegExp(r'[,，/| ]+'))) {
              final v = a.trim();
              if (v.isNotEmpty) regionsSet.add(v);
            }
          }
          final statusRaw = (item['manga_status'] ?? '').toString().trim();
          final serial = (item['manga_serial'] ?? '').toString().trim();
          final remarks = (item['manga_remarks'] ?? '').toString();
          if (statusRaw == '1' || serial == '1' || remarks.contains('连载') || remarks.contains('更新')) {
            statusesSet.add('连载中');
          }
          if (statusRaw == '0' && (serial == '0' || serial.isEmpty) || remarks.contains('完结') || remarks.contains('全')) {
            statusesSet.add('已完结');
          }
        }
      }

      // 分类页显示：顶级分类 + 扩展分类（manga_class 标签）
      final genres = <String>['全部', ...typeNames, ...classSet.where((c) => !typeNames.contains(c))];
      final regions = ['全部', ...regionsSet];
      final statuses = ['全部', ...(statusesSet.isEmpty ? <String>{} : statusesSet)];

      if (genres.length <= 1 && regions.length <= 1) {
        throw Exception('empty meta');
      }
      return CategoryMeta(genres: genres, regions: regions, statuses: statuses.isEmpty ? ['全部'] : statuses);
    } catch (e) {
      if (enableMockFallback) return _mockCategoryMeta();
      rethrow;
    }
  }

  // 获取分类漫画列表（兼容线上后端：优先 classify，必要时客户端过滤）
  static Future<ComicListResponse> fetchCategoryComics({
    required String genre,
    required String region,
    required String status,
    int page = 1,
    int pageSize = 12,
  }) async {
    try {
      String typeId = '';
      final typeNames = <String>{};
      try {
        final typesRes = await http.get(_uri('/v1/types', {'type_mid': '12'})).timeout(_timeout);
        if (typesRes.statusCode == 200) {
          final typesJson = jsonDecode(utf8.decode(typesRes.bodyBytes)) as Map<String, dynamic>;
          for (final t in (typesJson['list'] as List? ?? [])) {
            if (t is! Map) continue;
            final name = (t['type_name'] ?? '').toString();
            final id = (t['type_id'] ?? '').toString();
            if (name.isNotEmpty) typeNames.add(name);
            if (genre != '全部' && name == genre) typeId = id;
          }
        }
      } catch (_) {}

      final isTypeGenre = genre != '全部' && typeId.isNotEmpty;
      final isClassGenre = genre != '全部' && !isTypeGenre; // manga_class 标签

      List<ComicItem> list = [];
      bool hasMore = false;

      if (isTypeGenre) {
        // 顶级分类（国漫/韩漫/日漫）用 classify 接口，后端支持 type_id
        final res = await http.get(_uri('/v1/classify', {
          'type_id': typeId,
          'page': '$page',
          'limit': '$pageSize',
        })).timeout(_timeout);
        if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        list = _mapComicList(json['list']);
        final pageCount = int.tryParse('${json['pages'] ?? json['pagecount'] ?? 0}') ?? 0;
        final curPage = int.tryParse('${json['page'] ?? page}') ?? page;
        final total = int.tryParse('${json['total'] ?? 0}') ?? 0;
        hasMore = pageCount > 0 ? curPage < pageCount : (total > page * pageSize);
      } else {
        // 扩展分类（manga_class 标签）或“全部”：拉列表后客户端过滤
        final fetchPage = isClassGenre ? 1 : page;
        final fetchLimit = isClassGenre ? 100 : pageSize;
        final res = await http.get(_uri('/manga/get_list', {
          'page': '$fetchPage',
          'limit': '$fetchLimit',
        })).timeout(_timeout);
        if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final rawList = (json['list'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

        bool match(Map<String, dynamic> m) {
          if (isClassGenre) {
            final cls = (m['manga_class'] ?? m['vod_class'] ?? '').toString();
            final parts = cls.split(RegExp(r'[,，/| ]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
            if (!parts.contains(genre)) return false;
          }
          if (region != '全部') {
            final area = (m['manga_area'] ?? m['area'] ?? '').toString();
            final parts = area.split(RegExp(r'[,，/| ]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
            if (parts.isNotEmpty && !parts.contains(region)) return false;
          }
          if (status != '全部') {
            final remarks = (m['manga_remarks'] ?? '').toString();
            final serial = (m['manga_serial'] ?? '').toString();
            final st = (m['manga_status'] ?? '').toString();
            final isSerial = remarks.contains('连载') || remarks.contains('更新') || serial == '1' || st == '1';
            final isEnd = remarks.contains('完结') || remarks.contains('全') || serial == '0' || st == '0';
            if (status == '连载中' || status == '连载') {
              if (!isSerial) return false;
            } else if (status == '已完结' || status == '完结') {
              if (!isEnd) return false;
            }
          }
          return true;
        }

        final filtered = rawList.where(match).toList();
        if (isClassGenre) {
          final start = (page - 1) * pageSize;
          final end = start + pageSize;
          final pageItems = start >= filtered.length ? <Map<String, dynamic>>[] : filtered.sublist(start, end > filtered.length ? filtered.length : end);
          list = _mapComicList(pageItems);
          hasMore = end < filtered.length;
        } else {
          // "全部"（可带地区/状态筛选）
          if (region != '全部' || status != '全部') {
            final start = (page - 1) * pageSize;
            final end = start + pageSize;
            final pageItems = start >= filtered.length ? <Map<String, dynamic>>[] : filtered.sublist(start, end > filtered.length ? filtered.length : end);
            list = _mapComicList(pageItems);
            hasMore = end < filtered.length;
          } else {
            list = _mapComicList(rawList);
            final pageCount = int.tryParse('${json['pagecount'] ?? 0}') ?? 0;
            final curPage = int.tryParse('${json['page'] ?? page}') ?? page;
            hasMore = pageCount > 0 ? curPage < pageCount : list.length >= pageSize;
          }
        }
      }

      // classify 结果也可能需要按地区/状态客户端过滤（后端不支持）
      if (isTypeGenre && (region != '全部' || status != '全部')) {
        // 重新拉取更多并过滤（简单处理）
        final res = await http.get(_uri('/v1/classify', {
          'type_id': typeId,
          'page': '1',
          'limit': '100',
        })).timeout(_timeout);
        if (res.statusCode == 200) {
          final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          final rawList = (json['list'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          bool match(Map<String, dynamic> m) {
            if (region != '全部') {
              final area = (m['manga_area'] ?? m['area'] ?? m['vod_area'] ?? '').toString();
              final parts = area.split(RegExp(r'[,，/| ]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
              if (parts.isNotEmpty && !parts.contains(region)) return false;
              if (parts.isEmpty) return false; // 有筛选条件但数据无地区字段时不误显示
            }
            if (status != '全部') {
              final remarks = (m['manga_remarks'] ?? m['vod_remarks'] ?? '').toString();
              final serial = (m['manga_serial'] ?? m['vod_serial'] ?? '').toString();
              final st = (m['manga_status'] ?? m['vod_status'] ?? '').toString();
              final hasStatusInfo = remarks.isNotEmpty || serial.isNotEmpty || st.isNotEmpty;
              if (hasStatusInfo) {
                final isSerial = remarks.contains('连载') || remarks.contains('更新') || serial == '1' || st == '1';
                final isEnd = remarks.contains('完结') || remarks.contains('全') || serial == '0' || st == '0';
                if (status == '连载中' || status == '连载') { if (!isSerial) return false; }
                else if (status == '已完结' || status == '完结') { if (!isEnd) return false; }
              }
              // 字段缺失时不强行过滤，避免误判为空
            }
            return true;
          }
          final filtered = rawList.where(match).toList();
          final start = (page - 1) * pageSize;
          final end = start + pageSize;
          final pageItems = start >= filtered.length ? <Map<String, dynamic>>[] : filtered.sublist(start, end > filtered.length ? filtered.length : end);
          list = _mapComicList(pageItems);
          hasMore = end < filtered.length;
        }
      }

      return ComicListResponse(list: list, hasMore: hasMore);
    } catch (e) {
      if (enableMockFallback) {
        await Future.delayed(const Duration(milliseconds: 300));
        return _mockComics(genre, region, status, page);
      }
      rethrow;
    }
  }

  // ---------------- Mock 数据兜底 ----------------
  static HomeData _mockHomeData() {
    return HomeData(
      tabs: ['推荐', '冒险', '恋爱', '玄幻', '修真', '搞笑', '科幻'],
      banner: BannerData(
        id: '1',
        title: '这是打倒魔王之后的故事——',
        subTitle: '葬送的芙莉莲',
        imageUrl: 'https://picsum.photos/seed/frieren/800/400',
      ),
      hotJapanese: [
        ComicItem(id: '1', title: '我，当备胎女友就行了', cover: 'https://picsum.photos/seed/jp1/400/260', rank: '1'),
        ComicItem(id: '2', title: '葬送者芙莉莲', cover: 'https://picsum.photos/seed/jp2/400/260'),
        ComicItem(id: '3', title: '某天男主掉进了我家-AI翻译', cover: 'https://picsum.photos/seed/jp3/400/260'),
        ComicItem(id: '4', title: '古见同学是沟通鲁蛇。', cover: 'https://picsum.photos/seed/jp4/400/260'),
      ],
      selectedChinese: [
        ComicItem(id: '11', title: '我！天命大反派', cover: 'https://picsum.photos/seed/cn1/400/260'),
        ComicItem(id: '12', title: '一人之下', cover: 'https://picsum.photos/seed/cn2/400/260'),
        ComicItem(id: '13', title: '魔皇大管家', cover: 'https://picsum.photos/seed/cn3/400/260'),
        ComicItem(id: '14', title: '我的徒弟都是大反派', cover: 'https://picsum.photos/seed/cn4/400/260'),
      ],
      selectedKorean: [
        ComicItem(id: '21', title: '健身馆教练', cover: 'https://picsum.photos/seed/kr1/300/400', episode: '更新至第177话'),
        ComicItem(id: '22', title: '铁血剑家猎犬的回归', cover: 'https://picsum.photos/seed/kr2/300/400', episode: '更新至第187话'),
        ComicItem(id: '23', title: '深夜噪音', cover: 'https://picsum.photos/seed/kr3/300/400', episode: '更新至第173话'),
      ],
    );
  }

  static CategoryMeta _mockCategoryMeta() {
    return CategoryMeta(
      genres: [
        '全部', '热血', '格斗', '武侠', '魔幻',
        '魔法', '冒险', '爱情', '搞笑', '校园',
        '科幻', '后宫', '励志', '职场', '美食',
        '社会', '黑道', '战争', '历史'
      ],
      regions: ['全部', '国漫', '日漫', '韩漫', '美漫'],
      statuses: ['全部', '连载', '完结'],
    );
  }

  static ComicListResponse _mockComics(String genre, String region, String status, int page) {
    final base = [
      ComicItem(id: '101', title: '不后悔的第二次...', cover: 'https://picsum.photos/seed/cat1/300/400', episode: '更新至36话'),
      ComicItem(id: '102', title: '关于和皇帝秘密...', cover: 'https://picsum.photos/seed/cat2/300/400', episode: '更新至52话'),
      ComicItem(id: '103', title: '方便皇妃辞职了...', cover: 'https://picsum.photos/seed/cat3/300/400', episode: '更新至19话'),
      ComicItem(id: '104', title: '我要和女主的妹...', cover: 'https://picsum.photos/seed/cat4/300/400', episode: '更新至118话'),
      ComicItem(id: '105', title: '执剑之花', cover: 'https://picsum.photos/seed/cat5/300/400', episode: '更新至73话'),
      ComicItem(id: '106', title: '那堆垃圾就是我...', cover: 'https://picsum.photos/seed/cat6/300/400', episode: '更新至52话'),
    ];
    return ComicListResponse(list: base, hasMore: page < 3);
  }
}

// ============================================================================
// 3. 主框架与底部导航
// ============================================================================

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _currentIndex = 0;
  final Set<int> _loadedTabs = {0};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ann = await AnnouncementApiService.fetchLatestAnnouncement();
      if (!mounted || ann == null) return;
      await AnnouncementDialog.show(context, ann);
    });
  }

  Widget _buildPage(int index) {
    if (!_loadedTabs.contains(index)) {
      return const SizedBox.shrink();
    }
    switch (index) {
      case 0:
        return HomePage(
          onOpenCommunity: () {
            setState(() {
              _currentIndex = 2;
              _loadedTabs.add(2);
            });
          },
        );
      case 1:
        return const CategoryPage();
      case 2:
        return const CommunityPage();
      case 3:
        return const BookshelfPage();
      case 4:
        return const MinePage();
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navBg = isDark ? const Color(0xFF141414) : Colors.white;
    final navBorder = isDark ? const Color(0xFF222222) : const Color(0xFFF2F2F2);
    final selectedColor = isDark ? Colors.white : const Color(0xFF222222);
    final unselectedColor = isDark ? const Color(0xFF666666) : const Color(0xFF888888);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: IndexedStack(
        index: _currentIndex,
        children: List.generate(5, _buildPage),
      ),
      bottomNavigationBar: Container(
        height: 54 + MediaQuery.of(context).padding.bottom,
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
        decoration: BoxDecoration(
          color: navBg,
          border: Border(top: BorderSide(color: navBorder, width: 1)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(5, (index) {
            final titles = ['首页', '分类', '社区', '书架', '我的'];
            final isSelected = _currentIndex == index;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() {
                _currentIndex = index;
                _loadedTabs.add(index);
              }),
              child: Container(
                alignment: Alignment.center,
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  titles[index],
                  style: TextStyle(
                    fontSize: isSelected ? 16 : 15,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                    color: isSelected ? selectedColor : unselectedColor,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

// 公共搜索栏
class CustomSearchBar extends StatelessWidget {
  const CustomSearchBar({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 42,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(21),
      ),
      child: Row(
        children: [
          Icon(Icons.search, color: isDark ? const Color(0xFF8E8E93) : const Color(0xFFB0B0B0), size: 20),
          const SizedBox(width: 6),
          Expanded(
            child: Text('搜漫画 作者名', style: TextStyle(color: isDark ? const Color(0xFF8E8E93) : const Color(0xFF999999), fontSize: 15)),
          ),
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFF5C644),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Text('搜索', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 4. 首页 (数据从 ApiService.fetchHomeData 获取)
// ============================================================================

class HomePage extends StatefulWidget {
  final VoidCallback? onOpenCommunity;
  const HomePage({super.key, this.onOpenCommunity});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedTab = 0;
  late Future<HomeData> _homeFuture;
  ReadingHistoryItem? _lastRead;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadLastRead();
  }

  void _loadData() {
    setState(() {
      _homeFuture = ApiService.fetchHomeData();
    });
    _loadLastRead();
  }

  Future<void> _loadLastRead() async {
    final item = await ReadingHistoryService.getLastRead();
    if (!mounted) return;
    setState(() => _lastRead = item);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0xFF1A1710), Color(0xFF141311), Color(0xFF111111)]
              : const [Color(0xFFFFF2C2), Color(0xFFFFFAE8), Color(0xFFFFFFFF)],
          stops: const [0.0, 0.28, 0.45],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: FutureBuilder<HomeData>(
          future: _homeFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)));
            }
            if (snapshot.hasError) {
              return _buildErrorView(_loadData);
            }
            final data = snapshot.data!;
            final sections = <Widget>[
              const SizedBox(height: 8),
              const CustomSearchBar(),
              const SizedBox(height: 16),
              _buildTopCategoryTabs(data.tabs),
              if (data.banner != null) ...[
                const SizedBox(height: 14),
                _buildBanner(data.banner!),
                const SizedBox(height: 12),
              ] else ...[
                const SizedBox(height: 14),
              ],
              _buildFeatureCards(_lastRead),
              const SizedBox(height: 22),
              _buildSectionHeader('热播日漫'),
              const SizedBox(height: 12),
              _buildTwoColGrid(data.hotJapanese),
              const SizedBox(height: 24),
              _buildSectionHeader('精选国漫'),
              const SizedBox(height: 12),
              _buildTwoColGrid(data.selectedChinese),
              const SizedBox(height: 24),
              _buildSectionHeader('精选韩漫'),
              const SizedBox(height: 12),
              _buildThreeColGrid(data.selectedKorean),
              const SizedBox(height: 24),
            ];

            return RefreshIndicator(
              onRefresh: () async => _loadData(),
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                itemCount: sections.length,
                itemBuilder: (context, index) => sections[index],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildErrorView(VoidCallback onRetry) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('加载失败，请检查网络', style: TextStyle(color: Color(0xFF888888))),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }

  Widget _buildTopCategoryTabs(List<String> tabs) {
    return SizedBox(
      height: 32,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: tabs.length,
        itemBuilder: (context, index) {
          final isSelected = _selectedTab == index;
          return GestureDetector(
            onTap: () => setState(() => _selectedTab = index),
            child: Padding(
              padding: const EdgeInsets.only(right: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    tabs[index],
                    style: TextStyle(
                      fontSize: isSelected ? 17 : 15.5,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? (isSelected ? const Color(0xFFF2F2F7) : const Color(0xFFAAAAAA))
                          : (isSelected ? const Color(0xFF222222) : const Color(0xFF555555)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (isSelected)
                    Container(
                      width: 18,
                      height: 3,
                      decoration: BoxDecoration(
                        color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFFF2F2F7) : const Color(0xFF222222),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    )
                  else
                    const SizedBox(height: 3),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBanner(BannerData banner) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (banner.id.isNotEmpty) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: banner.id)));
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        height: 195,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: const Color(0xFFEAEAEA),
          image: banner.imageUrl.isNotEmpty
              ? DecorationImage(image: NetworkImage(banner.imageUrl), fit: BoxFit.cover)
              : null,
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.center,
              colors: [Colors.black.withOpacity(0.45), Colors.transparent],
            ),
          ),
          padding: const EdgeInsets.all(12),
          alignment: Alignment.bottomLeft,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  banner.title,
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                banner.subTitle,
                style: const TextStyle(color: Color(0xFFA8F0E0), fontSize: 22, fontWeight: FontWeight.w900),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureCards(ReadingHistoryItem? lastRead) {
    final hasRead = lastRead != null && (lastRead.title.isNotEmpty || lastRead.comicId.isNotEmpty);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const RankingPage()));
              },
              child: Container(
                height: 112,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFF2BE), Color(0xFFFFE394)],
                  ),
                ),
                child: Stack(
                  children: [
                    const Text(
                      '高分排行榜\n盛宴开启',
                      style: TextStyle(color: Color(0xFFB57C1E), fontSize: 14, fontWeight: FontWeight.w800, height: 1.25),
                    ),
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Icon(Icons.emoji_events, size: 54, color: Colors.amber.withOpacity(0.45)),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: const Color(0xFFEAC775), width: 1),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('漫画TOP 榜强势出炉', style: TextStyle(color: Color(0xFF8C5D12), fontSize: 11.5, fontWeight: FontWeight.w700)),
                            Icon(Icons.chevron_right, size: 16, color: Color(0xFF8C5D12)),
                          ],
                        ),
                      ),
                    )
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (hasRead) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReaderPage(
                            comicId: lastRead.comicId,
                            comicTitle: lastRead.title,
                            cover: lastRead.cover,
                          ),
                        ),
                      ).then((_) => _loadLastRead());
                    }
                  },
                  child: Container(
                    height: 52,
                    padding: EdgeInsets.symmetric(horizontal: hasRead ? 8 : 0),
                    alignment: hasRead ? Alignment.centerLeft : Alignment.center,
                    decoration: BoxDecoration(color: const Color(0xFFEEF5FC), borderRadius: BorderRadius.circular(10)),
                    child: hasRead
                        ? Row(
                            children: [
                              if (lastRead.cover.isNotEmpty)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: Image.network(
                                    lastRead.cover,
                                    width: 30,
                                    height: 40,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 30,
                                      height: 40,
                                      color: const Color(0xFFDDEAF7),
                                    ),
                                  ),
                                )
                              else
                                Container(width: 30, height: 40, decoration: BoxDecoration(color: const Color(0xFFDDEAF7), borderRadius: BorderRadius.circular(4))),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  lastRead.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xFF3E86C9), fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.2),
                                ),
                              ),
                            ],
                          )
                        : const Text('你还没阅读过漫画哦', style: TextStyle(color: Color(0xFF3E86C9), fontSize: 13.5, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(color: const Color(0xFFFFF5F0), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      const Icon(Icons.access_time, size: 18, color: Color(0xFFD9784B)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          hasRead ? (lastRead.chapterTitle.isNotEmpty ? lastRead.chapterTitle : '最近在看') : '最近在看',
                          style: const TextStyle(color: Color(0xFF8A5A44), fontSize: 12.5, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          widget.onOpenCommunity?.call();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                          child: const Text('查看', style: TextStyle(color: Color(0xFF8A5A44), fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                      )
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
              Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222))),
            ],
          ),
          Row(
            children: [
              Text('更多', style: TextStyle(fontSize: 13.5, color: isDark ? const Color(0xFF8E8E93) : const Color(0xFF888888))),
              Icon(Icons.chevron_right, size: 18, color: isDark ? const Color(0xFF8E8E93) : const Color(0xFF888888)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTwoColGrid(List<ComicItem> items) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,   // 列间距
        mainAxisSpacing: 16,    // 行间距
        childAspectRatio: 1.30, // 横版卡片宽高比（宽/总高）
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: item.id)),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 10, // 横版封面 16:10
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        item.cover,
                        fit: BoxFit.cover,
                        cacheWidth: 560,
                        errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEEEEEE)),
                      ),
                      if (item.rank != null && item.rank!.isNotEmpty)
                        Positioned(
                          left: 6,
                          top: 2,
                          child: Text(
                            item.rank!,
                            style: const TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFD6456B),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.8,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFFF2F2F7) : const Color(0xFF222222),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildThreeColGrid(List<ComicItem> items) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.56,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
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
                  child: Image.network(item.cover, fit: BoxFit.cover, width: double.infinity),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFFF2F2F7) : const Color(0xFF222222)),
              ),
              const SizedBox(height: 2),
              Text(
                item.episode ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF8E8E93) : const Color(0xFF888888)),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 5. 分类页 (元数据 + 列表 + 筛选重载 + 分页加载 全部走后端)
// ============================================================================

class CategoryPage extends StatefulWidget {
  const CategoryPage({super.key});

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  CategoryMeta? _meta;
  bool _metaLoading = true;
  bool _expandedGenres = false;

  // 当前选中的筛选项
  String _selectedGenre = '全部';
  String _selectedRegion = '全部';
  String _selectedStatus = '全部';

  // 列表状态
  final List<ComicItem> _comics = [];
  bool _listLoading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  String? _errorMsg;

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _initPage();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 100) {
        _loadMoreComics();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initPage() async {
    try {
      final meta = await ApiService.fetchCategoryMeta();
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _metaLoading = false;
      });
      _refreshComics();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _metaLoading = false;
        _errorMsg = '分类标签加载失败';
      });
    }
  }

  // 筛选条件变化时重新请求第一页
  Future<void> _refreshComics() async {
    setState(() {
      _page = 1;
      _listLoading = true;
      _errorMsg = null;
    });
    try {
      final res = await ApiService.fetchCategoryComics(
        genre: _selectedGenre,
        region: _selectedRegion,
        status: _selectedStatus,
        page: 1,
      );
      if (!mounted) return;
      setState(() {
        _comics
          ..clear()
          ..addAll(res.list);
        _hasMore = res.hasMore;
        _listLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _listLoading = false;
        _errorMsg = '漫画列表加载失败，点击重试';
      });
    }
  }

  // 滚动到底部加载下一页
  Future<void> _loadMoreComics() async {
    if (_loadingMore || !_hasMore || _listLoading) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final res = await ApiService.fetchCategoryComics(
        genre: _selectedGenre,
        region: _selectedRegion,
        status: _selectedStatus,
        page: nextPage,
      );
      if (!mounted) return;
      setState(() {
        _page = nextPage;
        _comics.addAll(res.list);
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
    return Container(
      color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111111) : Colors.white,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const SizedBox(height: 8),
            const CustomSearchBar(),
            const SizedBox(height: 10),
            Expanded(child: _buildComicContent()),
          ],
        ),
      ),
    );
  }

  Widget _buildComicContent() {
    Widget buildFilterHeader() {
      return Column(
        children: [
          if (_metaLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: CircularProgressIndicator(color: Color(0xFFF5C644)),
            )
          else if (_meta != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  _buildGenreGrid(_meta!.genres),
                  const SizedBox(height: 6),
                  _buildFilterRow(_meta!.regions, _selectedRegion, (val) {
                    setState(() => _selectedRegion = val);
                    _refreshComics();
                  }),
                  const SizedBox(height: 10),
                  _buildFilterRow(_meta!.statuses, _selectedStatus, (val) {
                    setState(() => _selectedStatus = val);
                    _refreshComics();
                  }),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Divider(height: 1, color: Colors.grey.withOpacity(0.15)),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _refreshComics,
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          SliverToBoxAdapter(child: buildFilterHeader()),
          if (_listLoading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator(color: Color(0xFFF5C644))),
            )
          else if (_errorMsg != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: GestureDetector(
                  onTap: _refreshComics,
                  child: Text(_errorMsg!, style: const TextStyle(color: Color(0xFF888888))),
                ),
              ),
            )
          else if (_comics.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('暂无符合条件的漫画', style: TextStyle(color: Color(0xFF888888)))),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 14,
                  childAspectRatio: 0.56,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    if (index >= _comics.length) {
                      return const Center(child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF5C644)));
                    }
                    final item = _comics[index];
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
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
                                errorBuilder: (_, __, ___) => Container(color: const Color(0xFFF0F0F0)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF222222)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.episode ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF888888)),
                          ),
                        ],
                      ),
                    );
                  },
                  childCount: _comics.length + (_loadingMore ? 3 : 0),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // 5列类型筛选（支持展开/收起）
  Widget _buildGenreGrid(List<String> allGenres) {
    final showExpandBtn = allGenres.length > 20;
    final displayList = _expandedGenres || !showExpandBtn
        ? List<String>.from(allGenres)
        : allGenres.sublist(0, 19);
    if (showExpandBtn) {
      displayList.add(_expandedGenres ? '收起' : '展开');
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        mainAxisSpacing: 6,
        crossAxisSpacing: 4,
        childAspectRatio: 2.3,
      ),
      itemCount: displayList.length,
      itemBuilder: (context, index) {
        final label = displayList[index];
        final isSelected = label == _selectedGenre;
        if (label == '展开' || label == '收起') {
          return GestureDetector(
            onTap: () => setState(() => _expandedGenres = !_expandedGenres),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF888888))),
                    Icon(
                      label == '展开' ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up,
                      size: 16,
                      color: const Color(0xFF888888),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return GestureDetector(
          onTap: () {
            setState(() => _selectedGenre = label);
            _refreshComics();
          },
          child: Container(
            alignment: Alignment.center,
            decoration: isSelected
                ? BoxDecoration(
                    color: const Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF0D078), width: 1),
                  )
                : null,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? const Color(0xFFD4A024) : const Color(0xFF222222),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterRow(List<String> items, String selected, Function(String) onSelect) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((label) {
          final isSelected = selected == label;
          return GestureDetector(
            onTap: () => onSelect(label),
            child: Container(
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              height: 28,
              alignment: Alignment.center,
              decoration: isSelected
                  ? BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFF0D078), width: 1),
                    )
                  : null,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? const Color(0xFFD4A024) : const Color(0xFF222222),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
