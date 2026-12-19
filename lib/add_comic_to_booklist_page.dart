import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class AddComicSearchItem {
  final String id;
  final String title;
  final String author;
  final String status;
  final String cover;

  AddComicSearchItem({required this.id, required this.title, required this.author, required this.status, required this.cover});

  factory AddComicSearchItem.fromJson(Map<String, dynamic> json) {
    return AddComicSearchItem(
      id: (json['id'] ?? json['manga_id'] ?? json['vod_id'] ?? '').toString(),
      title: (json['title'] ?? json['manga_name'] ?? json['vod_name'] ?? '').toString(),
      author: (json['author'] ?? json['manga_author'] ?? json['vod_author'] ?? json['vod_actor'] ?? '').toString(),
      status: (json['status'] ?? json['manga_remarks'] ?? json['vod_remarks'] ?? '').toString(),
      cover: (json['cover'] ?? json['manga_pic'] ?? json['vod_pic'] ?? '').toString(),
    );
  }
}

class AddComicApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: 8);

  static Map<String, String> _authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static Future<List<AddComicSearchItem>> search(String keyword) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return [];
    final uri = Uri.parse('$baseUrl/manga/get_list').replace(queryParameters: {'wd': kw, 'page': '1', 'limit': '20'});
    final res = await http.get(uri).timeout(_timeout);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final list = (data['list'] as List? ?? []);
    return list.whereType<Map>().map((e) => AddComicSearchItem.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  static Future<bool> toggleComicInBookList({
    required String bookListId,
    required AddComicSearchItem comic,
    required bool isAdd,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/v1/user/booklist/toggle_comic'),
      headers: _authHeaders(),
      body: {
        'id': bookListId,
        'booklist_id': bookListId,
        'manga_id': comic.id,
        'comic_id': comic.id,
        'title': comic.title,
        'cover': comic.cover,
        'action': isAdd ? 'add' : 'remove',
      },
    ).timeout(_timeout);
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return (json['code'] ?? 0) == 1;
  }
}

class AddComicToBookListPage extends StatefulWidget {
  final String bookListId;
  final Set<String> initialSelectedIds;

  const AddComicToBookListPage({super.key, required this.bookListId, this.initialSelectedIds = const {}});

  @override
  State<AddComicToBookListPage> createState() => _AddComicToBookListPageState();
}

class _AddComicToBookListPageState extends State<AddComicToBookListPage> {
  final TextEditingController _searchController = TextEditingController();
  late final Set<String> _selectedIds;

  List<AddComicSearchItem> _results = [];
  bool _hasSearched = false;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _selectedIds = Set<String>.from(widget.initialSelectedIds);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _doSearch() async {
    final keyword = _searchController.text.trim();
    FocusScope.of(context).unfocus();
    if (keyword.isEmpty) return;

    setState(() { _searching = true; _hasSearched = true; });
    try {
      final list = await AddComicApiService.search(keyword);
      if (!mounted) return;
      setState(() { _results = list; _searching = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _results = []; _searching = false; });
    }
  }

  Future<void> _toggleComic(AddComicSearchItem item) async {
    final isCurrentlySelected = _selectedIds.contains(item.id);
    setState(() {
      if (isCurrentlySelected) {
        _selectedIds.remove(item.id);
      } else {
        _selectedIds.add(item.id);
      }
    });

    try {
      final ok = await AddComicApiService.toggleComicInBookList(bookListId: widget.bookListId, comic: item, isAdd: !isCurrentlySelected);
      if (!ok && mounted) {
        // revert
        setState(() {
          if (isCurrentlySelected) {
            _selectedIds.add(item.id);
          } else {
            _selectedIds.remove(item.id);
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('操作失败，请稍后重试'), duration: Duration(milliseconds: 1000)));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (isCurrentlySelected) {
          _selectedIds.add(item.id);
        } else {
          _selectedIds.remove(item.id);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('操作失败，请稍后重试'), duration: Duration(milliseconds: 1000)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            const SizedBox(height: 8),
            _buildSearchBar(),
            const SizedBox(height: 14),
            Expanded(child: _buildBody()),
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
              onPressed: () => Navigator.pop(context, _selectedIds),
            ),
          ),
          const Text('新增漫画', style: TextStyle(fontSize: 18.5, fontWeight: FontWeight.w800, color: Color(0xFF222222))),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 40,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          const Icon(Icons.search, color: Color(0xFF999999), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _doSearch(),
              style: const TextStyle(fontSize: 15.5, color: Color(0xFF222222)),
              decoration: const InputDecoration(
                hintText: '请输入关键词',
                hintStyle: TextStyle(fontSize: 15.5, color: Color(0xFF999999)),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 9),
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _doSearch,
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(15)),
              child: const Text('搜索', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (!_hasSearched) {
      return const Center(child: Text('搜索并添加漫画到漫单', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: Color(0xFF888888))));
    }
    if (_searching) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)));
    }
    if (_results.isEmpty) {
      return const Center(child: Text('未找到相关漫画', style: TextStyle(fontSize: 15, color: Color(0xFF888888))));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      physics: const BouncingScrollPhysics(),
      itemCount: _results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 18),
      itemBuilder: (context, index) {
        final item = _results[index];
        final isSelected = _selectedIds.contains(item.id);
        return _buildComicRow(item, isSelected);
      },
    );
  }

  Widget _buildComicRow(AddComicSearchItem item, bool isSelected) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleComic(item),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: item.cover.isNotEmpty
                ? Image.network(item.cover, width: 74, height: 102, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 74, height: 102, color: const Color(0xFFEEEEEE)))
                : Container(width: 74, height: 102, color: const Color(0xFFEEEEEE)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 102,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF222222))),
                  const SizedBox(height: 6),
                  Text(item.author.isNotEmpty ? item.author : '未知作者', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Color(0xFF777777))),
                  const Spacer(),
                  Text(item.status.isNotEmpty ? item.status : '', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Color(0xFF777777))),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected ? const Color(0xFFF5C644) : Colors.transparent,
              border: Border.all(color: isSelected ? const Color(0xFFF5C644) : const Color(0xFF888888), width: 1.6),
            ),
            alignment: Alignment.center,
            child: isSelected ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
          ),
        ],
      ),
    );
  }
}
