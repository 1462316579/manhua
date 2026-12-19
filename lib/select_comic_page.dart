import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class SimpleComic {
  final String id;
  final String title;
  final String cover;
  final String episode;

  SimpleComic({required this.id, required this.title, required this.cover, required this.episode});

  factory SimpleComic.fromJson(Map<String, dynamic> json) {
    return SimpleComic(
      id: (json['id'] ?? json['manga_id'] ?? json['vod_id'] ?? '').toString(),
      title: (json['title'] ?? json['manga_name'] ?? json['vod_name'] ?? '').toString(),
      cover: (json['cover'] ?? json['manga_pic'] ?? json['vod_pic'] ?? '').toString(),
      episode: (json['episode'] ?? json['manga_remarks'] ?? json['vod_remarks'] ?? '').toString(),
    );
  }
}

class ComicSearchApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Future<List<SimpleComic>> searchComics(String keyword) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return [];
    final uri = Uri.parse('$baseUrl/manga/get_list').replace(queryParameters: {
      'wd': kw,
      'page': '1',
      'limit': '20',
    });
    final res = await http.get(uri).timeout(_timeout);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final list = (data['list'] as List? ?? []).whereType<Map>().map((e) => SimpleComic.fromJson(Map<String, dynamic>.from(e))).toList();
    return list;
  }
}

class SelectComicPage extends StatefulWidget {
  final List<SimpleComic> initialSelected;
  final int maxSelectCount;

  const SelectComicPage({super.key, this.initialSelected = const [], this.maxSelectCount = 10});

  @override
  State<SelectComicPage> createState() => _SelectComicPageState();
}

class _SelectComicPageState extends State<SelectComicPage> {
  final TextEditingController _searchController = TextEditingController();
  late final Map<String, SimpleComic> _selectedMap;
  List<SimpleComic> _resultList = [];
  bool _hasSearched = false;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _selectedMap = {for (var c in widget.initialSelected) c.id: c};
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _doSearch() async {
    final keyword = _searchController.text.trim();
    FocusScope.of(context).unfocus();
    if (keyword.isEmpty) {
      setState(() {
        _hasSearched = true;
        _resultList = [];
        _searching = false;
      });
      return;
    }
    setState(() {
      _searching = true;
      _hasSearched = true;
    });
    try {
      final list = await ComicSearchApiService.searchComics(keyword);
      if (!mounted) return;
      setState(() {
        _resultList = list;
        _searching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _resultList = [];
        _searching = false;
      });
    }
  }

  void _toggleSelect(SimpleComic comic) {
    setState(() {
      if (_selectedMap.containsKey(comic.id)) {
        _selectedMap.remove(comic.id);
      } else {
        if (_selectedMap.length >= widget.maxSelectCount) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('最多只能选择 ${widget.maxSelectCount} 部漫画'), duration: const Duration(milliseconds: 1000)));
          return;
        }
        _selectedMap[comic.id] = comic;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _selectedMap.length;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(selectedCount),
            const SizedBox(height: 8),
            _buildSearchBar(),
            const SizedBox(height: 12),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(int selectedCount) {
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
          Text(
            '选择漫画 ($selectedCount/${widget.maxSelectCount})',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFF222222)),
          ),
          Positioned(
            right: 16,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context, _selectedMap.values.toList()),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('确定', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Color(0xFFF5C644))),
              ),
            ),
          ),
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
      return const Center(child: Text('搜索漫画，可选择最多10部', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: Color(0xFF888888))));
    }
    if (_searching) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)));
    }
    if (_resultList.isEmpty) {
      return const Center(child: Text('未找到相关漫画', style: TextStyle(fontSize: 15, color: Color(0xFF888888))));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      itemCount: _resultList.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final item = _resultList[index];
        final isSelected = _selectedMap.containsKey(item.id);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _toggleSelect(item),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.network(item.cover, width: 56, height: 76, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(width: 56, height: 76, color: const Color(0xFFEEEEEE))),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Color(0xFF222222))),
                    const SizedBox(height: 6),
                    Text(item.episode, style: const TextStyle(fontSize: 13, color: Color(0xFF888888))),
                  ],
                ),
              ),
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? const Color(0xFFF5C644) : Colors.transparent,
                  border: Border.all(color: isSelected ? const Color(0xFFF5C644) : const Color(0xFFCCCCCC), width: 1.5),
                ),
                child: isSelected ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
              ),
            ],
          ),
        );
      },
    );
  }
}
