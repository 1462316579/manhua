import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'comic_detail_page.dart';
import 'login_page.dart';

// ============================================================================
// 1. 数据模型
// ============================================================================

class BookshelfComic {
  final String id; // 记录ID（用于删除 favorite_id/history_id/ulog_id）
  final String comicId; // 内容ID（用于跳转详情）
  final String title;
  final String cover;
  final String latestEpisode;
  final String dateText; // 封面右下角日期，如 2026-12-15
  final int collectTime;

  BookshelfComic({
    required this.id,
    required this.comicId,
    required this.title,
    required this.cover,
    required this.latestEpisode,
    required this.dateText,
    required this.collectTime,
  });

  factory BookshelfComic.fromJson(Map<String, dynamic> json) {
    return BookshelfComic(
      id: json['id']?.toString() ?? '',
      comicId: json['comicId']?.toString() ?? json['id']?.toString() ?? '',
      title: json['title'] ?? '',
      cover: json['cover'] ?? '',
      latestEpisode: json['latestEpisode'] ?? '',
      dateText: json['dateText'] ?? json['updateDate'] ?? '',
      collectTime: json['collectTime'] ?? 0,
    );
  }
}

class BookshelfListResponse {
  final List<BookshelfComic> list;

  BookshelfListResponse({required this.list});

  factory BookshelfListResponse.fromJson(Map<String, dynamic> json) {
    return BookshelfListResponse(
      list: (json['list'] as List? ?? []).map((e) => BookshelfComic.fromJson(e)).toList(),
    );
  }
}

// ============================================================================
// 2. 书架 API 服务
// ============================================================================

class BookshelfApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const bool enableMockFallback = ApiConfig.enableMockFallback;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static List<BookshelfComic> _mapList(dynamic raw) {
    return (raw as List? ?? []).whereType<Map>().map((e) {
      final m = Map<String, dynamic>.from(e);
      final recordId = (m['favorite_id'] ?? m['history_id'] ?? m['ulog_id'] ?? m['id'] ?? '').toString();
      final comicId = (m['vod_id'] ?? m['manga_id'] ?? m['ulog_rid'] ?? m['id'] ?? '').toString();
      return BookshelfComic(
        id: recordId.isNotEmpty ? recordId : comicId,
        comicId: comicId.isNotEmpty ? comicId : recordId,
        title: (m['title'] ?? m['vod_name'] ?? m['manga_name'] ?? m['name'] ?? '').toString(),
        cover: (m['cover'] ?? m['vod_pic'] ?? m['manga_pic'] ?? m['pic'] ?? '').toString(),
        latestEpisode: (m['latestEpisode'] ?? m['vod_remarks'] ?? m['manga_remarks'] ?? m['remarks'] ?? '').toString(),
        dateText: (m['dateText'] ?? m['updateDate'] ?? m['ulog_time'] ?? m['add_time'] ?? '').toString(),
        collectTime: int.tryParse('${m['collectTime'] ?? m['ulog_time_ts'] ?? m['create_time'] ?? 0}') ?? 0,
      );
    }).toList();
  }

  static Future<bool> deleteFavorites(List<String> ids) async {
    bool ok = true;
    for (final id in ids) {
      try {
        final uri = Uri.parse('$baseUrl/v1/user/favorites/$id');
        final res = await http.delete(uri, headers: _authHeaders()).timeout(_timeout);
        if (res.statusCode != 200) ok = false;
      } catch (_) {
        ok = false;
      }
    }
    return ok;
  }

  static Future<bool> deleteHistory(List<String> ids) async {
    bool ok = true;
    for (final id in ids) {
      try {
        final uri = Uri.parse('$baseUrl/v1/user/history/$id');
        final res = await http.delete(uri, headers: _authHeaders()).timeout(_timeout);
        if (res.statusCode != 200) ok = false;
      } catch (_) {
        ok = false;
      }
    }
    return ok;
  }

  // 获取收藏列表（对接 maccms-go：v1/user/favorites）
  static Future<BookshelfListResponse> fetchFavorites({required String sort}) async {
    try {
      final uri = Uri.parse('$baseUrl/v1/user/favorites').replace(queryParameters: {
        'page': '1',
        'limit': '50',
        'mid': '12', // 漫画
        'sort': sort,
      });
      final res = await http.get(uri, headers: _authHeaders()).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        // 未登录/失败时回退
        if ((json['code'] ?? 0) != 1) {
          throw Exception(json['msg'] ?? 'not ok');
        }
        return BookshelfListResponse(list: _mapList(json['list']));
      }
      throw Exception('HTTP ${res.statusCode}');
    } catch (e) {
      if (enableMockFallback) {
        await Future.delayed(const Duration(milliseconds: 200));
        return _mockFavorites(sort);
      }
      rethrow;
    }
  }

  // 获取历史记录（对接 maccms-go：v1/user/history）
  static Future<BookshelfListResponse> fetchHistory() async {
    try {
      final uri = Uri.parse('$baseUrl/v1/user/history').replace(queryParameters: {
        'page': '1',
        'limit': '50',
        'mid': '12',
      });
      final res = await http.get(uri, headers: _authHeaders()).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if ((json['code'] ?? 0) != 1) {
          throw Exception(json['msg'] ?? 'not ok');
        }
        return BookshelfListResponse(list: _mapList(json['list']));
      }
      throw Exception('HTTP ${res.statusCode}');
    } catch (e) {
      if (enableMockFallback) {
        await Future.delayed(const Duration(milliseconds: 200));
        return BookshelfListResponse(list: []);
      }
      rethrow;
    }
  }

  static BookshelfListResponse _mockFavorites(String sort) {
    final windBreaker = BookshelfComic(
      id: '101',
      comicId: '101',
      title: 'WIND BREAKER',
      cover: 'https://picsum.photos/seed/windbreaker/300/400',
      latestEpisode: '更新至第240话',
      dateText: '2026-12-15',
      collectTime: 100,
    );
    final gangho = BookshelfComic(
      id: '102',
      comicId: '102',
      title: '最强传说姜海孝',
      cover: 'https://picsum.photos/seed/gangho/300/400',
      latestEpisode: '更新至第300话',
      dateText: '2026-02-27',
      collectTime: 200,
    );

    List<BookshelfComic> sorted;
    if (sort == 'latest_collect') {
      sorted = [gangho, windBreaker];
    } else if (sort == 'earliest_collect') {
      sorted = [windBreaker, gangho];
    } else {
      sorted = [windBreaker, gangho];
    }
    return BookshelfListResponse(list: sorted);
  }
}

// ============================================================================
// 3. 书架页面 (BookshelfPage)
// ============================================================================

class BookshelfPage extends StatefulWidget {
  const BookshelfPage({super.key});

  @override
  State<BookshelfPage> createState() => _BookshelfPageState();
}

class _BookshelfPageState extends State<BookshelfPage> {
  // 0: 收藏, 1: 历史记录
  int _mainTabIndex = 0;

  // 0: 最近更新, 1: 最新收藏, 2: 最早收藏
  final List<Map<String, String>> _sortOptions = [
    {'label': '最近更新', 'value': 'recent_update'},
    {'label': '最新收藏', 'value': 'latest_collect'},
    {'label': '最早收藏', 'value': 'earliest_collect'},
  ];
  int _selectedSortIndex = 0;

  List<BookshelfComic> _comics = [];
  bool _loading = false;

  // 编辑/批量选择模式
  bool _isEditMode = false;
  final Set<String> _selectedIds = {};

  bool get _isLoggedIn => ApiConfig.authToken.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_isLoggedIn) _loadCurrentTab();
  }

  Future<void> _goToLogin() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    if (result == true && mounted) {
      setState(() {});
      _loadCurrentTab();
    }
  }

  void _toggleEditMode() {
    if (!_isLoggedIn) {
      _goToLogin();
      return;
    }
    if (_comics.isEmpty) return;
    setState(() {
      _isEditMode = !_isEditMode;
      if (!_isEditMode) _selectedIds.clear();
    });
  }

  void _toggleSelectItem(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedIds.length == _comics.length) {
        _selectedIds.clear();
      } else {
        _selectedIds.addAll(_comics.map((e) => e.id));
      }
    });
  }

  Future<void> _handleDelete() async {
    if (_selectedIds.isEmpty) return;
    final ids = _selectedIds.toList();
    bool ok;
    if (_mainTabIndex == 0) {
      ok = await BookshelfApiService.deleteFavorites(ids);
    } else {
      ok = await BookshelfApiService.deleteHistory(ids);
    }
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('删除失败，请重试'), duration: Duration(milliseconds: 900)));
    }
    setState(() {
      _comics.removeWhere((item) => ids.contains(item.id));
      _selectedIds.clear();
      if (_comics.isEmpty) _isEditMode = false;
    });
  }

  List<BookshelfComic> _applySort(List<BookshelfComic> list) {
    final sorted = List<BookshelfComic>.from(list);
    int collectTs(BookshelfComic c) {
      // dateText may be timestamp string or date; try parse
      final t = int.tryParse(c.dateText) ?? 0;
      if (t > 0) return t;
      final dt = DateTime.tryParse(c.dateText);
      return dt?.millisecondsSinceEpoch ?? c.collectTime;
    }
    int updateTs(BookshelfComic c) {
      final dt = DateTime.tryParse(c.dateText);
      return dt?.millisecondsSinceEpoch ?? collectTs(c);
    }

    if (_selectedSortIndex == 1) {
      // 最新收藏
      sorted.sort((a, b) => collectTs(b).compareTo(collectTs(a)));
    } else if (_selectedSortIndex == 2) {
      // 最早收藏
      sorted.sort((a, b) => collectTs(a).compareTo(collectTs(b)));
    } else {
      // 最近更新（按更新时间/日期倒序）
      sorted.sort((a, b) => updateTs(b).compareTo(updateTs(a)));
    }
    return sorted;
  }

  Future<void> _loadCurrentTab() async {
    if (!_isLoggedIn) {
      setState(() {
        _comics = [];
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      BookshelfListResponse res;
      if (_mainTabIndex == 0) {
        res = await BookshelfApiService.fetchFavorites(
          sort: _sortOptions[_selectedSortIndex]['value']!,
        );
      } else {
        res = await BookshelfApiService.fetchHistory();
      }
      if (!mounted) return;
      final list = _mainTabIndex == 0 ? _applySort(res.list) : res.list;
      setState(() {
        _comics = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _comics = [];
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF111111) : Colors.white;
    return Container(
      color: bg,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),
            _buildTopHeader(),
            const SizedBox(height: 16),
            if (_isLoggedIn && _mainTabIndex == 0 && !_isEditMode) _buildSortBar(),
            Expanded(
              child: !_isLoggedIn
                  ? _buildGuestLoginPrompt()
                  : (_loading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
                      : RefreshIndicator(
                          onRefresh: _loadCurrentTab,
                          child: _buildBody(),
                        )),
            ),
            if (_isEditMode) _buildBatchBottomBar(),
          ],
        ),
      ),
    );
  }

  // 顶部：收藏 / 历史记录 + 编辑/完成
  Widget _buildTopHeader() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _buildMainTabItem('收藏', 0),
          const SizedBox(width: 24),
          _buildMainTabItem('历史记录', 1),
          const Spacer(),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleEditMode,
            child: _isEditMode
                ? const Text(
                    '完成',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: Color(0xFFE5B83B)),
                  )
                : Icon(Icons.edit_square, color: isDark ? const Color(0xFF8E8E93) : const Color(0xFF999999), size: 22),
          ),
        ],
      ),
    );
  }

  Widget _buildMainTabItem(String title, int index) {
    final isSelected = _mainTabIndex == index;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    final unselectedColor = isDark ? const Color(0xFF8E8E93) : const Color(0xFF999999);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_mainTabIndex == index) return;
        setState(() {
          _mainTabIndex = index;
          _isEditMode = false;
          _selectedIds.clear();
        });
        if (_isLoggedIn) {
          _loadCurrentTab();
        } else {
          setState(() => _comics = []);
        }
      },
      child: Text(
        title,
        style: TextStyle(
          fontSize: isSelected ? 21 : 18,
          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
          color: isSelected ? selectedColor : unselectedColor,
        ),
      ),
    );
  }

  // 二级排序胶囊栏
  Widget _buildSortBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Row(
        children: List.generate(_sortOptions.length, (index) {
          final isSelected = _selectedSortIndex == index;
          return GestureDetector(
            onTap: () {
              if (_selectedSortIndex == index) return;
              setState(() => _selectedSortIndex = index);
              _loadCurrentTab();
            },
            child: Container(
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: isSelected ? (isDark ? const Color(0xFF2A2A2C) : const Color(0xFFF6F6F6)) : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                _sortOptions[index]['label']!,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? (isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222))
                      : (isDark ? const Color(0xFF8E8E93) : const Color(0xFF777777)),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // 未登录提示
  Widget _buildGuestLoginPrompt() {
    return Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _goToLogin,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 11),
          decoration: BoxDecoration(
            color: const Color(0xFFF5C644),
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Text(
            '请先登录',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Color(0xFF222222)),
          ),
        ),
      ),
    );
  }


  // 主体内容（空状态 / 历史列表 / 收藏网格）
  Widget _buildBody() {
    if (_comics.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.35),
          Center(
            child: Text(
              _mainTabIndex == 1 ? '暂无历史记录' : '暂无收藏漫画',
              style: TextStyle(
                fontSize: 15.5,
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF8E8E93) : const Color(0xFF777777),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      );
    }

    if (_mainTabIndex == 1) {
      // 历史记录：列表样式（按设计稿）
      return ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        itemCount: _comics.length,
        separatorBuilder: (_, __) => const SizedBox(height: 18),
        itemBuilder: (context, index) {
          final item = _comics[index];
          return _buildHistoryItem(item, _selectedIds.contains(item.id));
        },
      );
    }

    // 收藏：网格
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 16,
        childAspectRatio: 0.56,
      ),
      itemCount: _comics.length,
      itemBuilder: (context, index) {
        return _buildComicGridItem(_comics[index]);
      },
    );
  }

  Widget _buildHistoryItem(BookshelfComic item, bool isSelected) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
    final subColor = isDark ? const Color(0xFF8E8E93) : const Color(0xFF777777);
    final timeColor = isDark ? const Color(0xFF8E8E93) : const Color(0xFF999999);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_isEditMode) {
          _toggleSelectItem(item.id);
        } else {
          Navigator.push(context, MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: item.comicId)));
        }
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (_isEditMode) ...[
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? const Color(0xFFF5C644) : Colors.transparent,
                border: Border.all(color: isSelected ? const Color(0xFFF5C644) : const Color(0xFFE5E5E5), width: 1.5),
              ),
              child: isSelected ? const Icon(Icons.check, size: 13, color: Colors.white) : null,
            ),
            const SizedBox(width: 12),
          ],
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              item.cover,
              width: 74,
              height: 102,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(width: 74, height: 102, color: const Color(0xFFEEEEEE)),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: SizedBox(
              height: 102,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: textColor)),
                  const SizedBox(height: 6),
                  Text(item.latestEpisode.isNotEmpty ? item.latestEpisode : '已阅读',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: subColor)),
                  const Spacer(),
                  Text(_formatHistoryTime(item.dateText),
                      style: TextStyle(fontSize: 13.5, color: timeColor)),
                ],
              ),
            ),
          ),
          if (!_isEditMode) ...[
            const SizedBox(width: 10),
            GestureDetector(
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: item.comicId)));
              },
              child: Container(
                width: 62,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isDark ? Colors.transparent : Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: const Color(0xFFE5B83B), width: 1.2),
                ),
                child: const Text('续看', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFFE5B83B))),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatHistoryTime(String raw) {
    if (raw.isEmpty) return '';
    final n = int.tryParse(raw);
    if (n != null && n > 0) {
      final ms = n > 1000000000000 ? n : n * 1000;
      final dt = DateTime.fromMillisecondsSinceEpoch(ms);
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 1) return '刚刚';
      if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
      if (diff.inHours < 24) return '${diff.inHours}小时前';
      if (diff.inDays < 30) return '${diff.inDays}天前';
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    }
    return raw;
  }

  Widget _buildComicGridItem(BookshelfComic item) {
    final isSelected = _selectedIds.contains(item.id);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_isEditMode) {
          _toggleSelectItem(item.id);
          return;
        }
        Navigator.push(context, MaterialPageRoute(builder: (_) => ComicDetailPage(comicId: item.comicId)));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    item.cover,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(color: const Color(0xFFF0F0F0)),
                  ),
                  if (item.dateText.isNotEmpty)
                    Positioned(
                      left: 0, right: 0, bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(6, 14, 6, 5),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Colors.black.withOpacity(0.65), Colors.transparent],
                          ),
                        ),
                        alignment: Alignment.bottomRight,
                        child: Text(
                          _mainTabIndex == 0 ? _formatDateLabel(item.dateText) : _formatHistoryTime(item.dateText),
                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600, shadows: [Shadow(color: Colors.black54, blurRadius: 2)]),
                        ),
                      ),
                    ),
                  if (_isEditMode)
                    Positioned(
                      top: 6, right: 6,
                      child: Container(
                        width: 20, height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected ? const Color(0xFFF5C644) : Colors.white.withOpacity(0.85),
                          border: Border.all(color: isSelected ? const Color(0xFFF5C644) : const Color(0xFFE5E5E5), width: 1.5),
                        ),
                        child: isSelected ? const Icon(Icons.check, size: 13, color: Colors.white) : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222))),
          const SizedBox(height: 2),
          Text(item.latestEpisode, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: isDark ? const Color(0xFF8E8E93) : const Color(0xFF777777))),
        ],
      ),
    );
  }

  String _formatDateLabel(String raw) {
    final n = int.tryParse(raw);
    if (n != null && n > 0) {
      final ms = n > 1000000000000 ? n : n * 1000;
      final dt = DateTime.fromMillisecondsSinceEpoch(ms);
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    }
    return raw;
  }

  Widget _buildBatchBottomBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAllSelected = _comics.isNotEmpty && _selectedIds.length == _comics.length;
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        border: Border(top: BorderSide(color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F2), width: 1)),
      ),
      child: Row(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleSelectAll,
            child: Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isAllSelected ? const Color(0xFFF5C644) : Colors.transparent,
                    border: Border.all(color: isAllSelected ? const Color(0xFFF5C644) : const Color(0xFFE5E5E5), width: 1.5),
                  ),
                  child: isAllSelected ? const Icon(Icons.check, size: 13, color: Colors.white) : null,
                ),
                const SizedBox(width: 10),
                Text('全选', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: isDark ? const Color(0xFFF2F2F7) : const Color(0xFF222222))),
              ],
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _selectedIds.isEmpty ? null : _handleDelete,
            child: Container(
              width: 72,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _selectedIds.isEmpty ? const Color(0xFFF2A7A2) : const Color(0xFFE5736D),
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Text('删除', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}
