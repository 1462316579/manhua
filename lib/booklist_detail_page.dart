import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'add_comic_to_booklist_page.dart';
import 'edit_booklist_page.dart';

class BookListComic {
  final String id;
  final String title;
  final String cover;

  BookListComic({required this.id, required this.title, required this.cover});

  factory BookListComic.fromJson(Map<String, dynamic> json) {
    return BookListComic(
      id: (json['id'] ?? json['manga_id'] ?? '').toString(),
      title: (json['title'] ?? json['name'] ?? '').toString(),
      cover: (json['cover'] ?? json['pic'] ?? '').toString(),
    );
  }
}

class BookListDetailData {
  final String id;
  final String name;
  final String description;
  final String statusText;
  final int views;
  final bool isPublic;
  final String? coverComicId;
  final String cover;
  final List<BookListComic> comics;

  BookListDetailData({required this.id, required this.name, required this.description, required this.statusText, required this.views, required this.isPublic, required this.coverComicId, required this.cover, required this.comics});

  factory BookListDetailData.fromJson(Map<String, dynamic> json) {
    final comicsRaw = (json['comics'] as List? ?? json['items'] as List? ?? []);
    final coverComicIdRaw = (json['cover_comic_id'] ?? json['coverComicId'] ?? '').toString();
    return BookListDetailData(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['title'] ?? '漫单').toString(),
      description: (json['description'] ?? json['intro'] ?? '').toString(),
      statusText: (json['statusText'] ?? json['status_text'] ?? '审核中').toString(),
      views: int.tryParse('${json['views'] ?? 0}') ?? 0,
      isPublic: (json['is_public'] ?? json['isPublic'] ?? 1).toString() != '0',
      coverComicId: coverComicIdRaw.isEmpty || coverComicIdRaw == '0' ? null : coverComicIdRaw,
      cover: (json['cover'] ?? json['pic'] ?? '').toString(),
      comics: comicsRaw.whereType<Map>().map((e) => BookListComic.fromJson(Map<String, dynamic>.from(e))).toList(),
    );
  }
}

class BookListDetailApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: 8);

  static Map<String, String> authHeaders() {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  static Future<BookListDetailData?> fetchDetail(String id) async {
    final res = await http.get(Uri.parse('$baseUrl/v1/user/booklist/detail?id=$id'), headers: authHeaders()).timeout(_timeout);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    if ((json['code'] ?? 0) != 1) return null;
    final data = (json['data'] ?? {}) as Map<String, dynamic>;
    return BookListDetailData.fromJson(Map<String, dynamic>.from(data));
  }

  static Future<(bool, String)> saveSort(String bookListId, List<String> comicIds) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/v1/user/booklist/sort'),
        headers: authHeaders(),
        body: {'id': bookListId, 'booklist_id': bookListId, 'comic_ids': comicIds.join(','), 'manga_ids': comicIds.join(',')},
      ).timeout(_timeout);
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      return (ok, (json['msg'] ?? (ok ? '保存成功' : '保存失败')).toString());
    } catch (e) {
      return (false, '保存失败：$e');
    }
  }

  static Future<(bool, String)> deleteBookList(String id) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/v1/user/booklist/delete'),
        headers: authHeaders(),
        body: {'id': id, 'booklist_id': id},
      ).timeout(_timeout);
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final ok = (json['code'] ?? 0) == 1;
      return (ok, (json['msg'] ?? (ok ? '删除成功' : '删除失败')).toString());
    } catch (e) {
      return (false, '删除失败：$e');
    }
  }

}


class BookListDetailPage extends StatefulWidget {
  final String bookListId;
  final bool readOnly;
  const BookListDetailPage({super.key, required this.bookListId, this.readOnly = false});

  @override
  State<BookListDetailPage> createState() => _BookListDetailPageState();
}

class _BookListDetailPageState extends State<BookListDetailPage> {
  BookListDetailData? _detail;
  bool _loading = true;
  String _error = '';
  OverlayEntry? _menuEntry;
  bool _menuOpen = false;
  bool _isFavorited = false;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  @override
  void dispose() {
    _closeMenu();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() { _loading = true; _error = ''; });
    try {
      final data = await BookListDetailApiService.fetchDetail(widget.bookListId);
      if (!mounted) return;
      setState(() { _detail = data; _loading = false; if (data == null) _error = '漫单不存在'; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = '加载失败'; });
    }
  }

  String? get _currentCoverUrl {
    final d = _detail;
    if (d == null) return null;
    if (d.cover.isNotEmpty) return d.cover;
    if (d.coverComicId == null) return null;
    for (final c in d.comics) {
      if (c.id == d.coverComicId) return c.cover;
    }
    return null;
  }

  void _toggleMoreMenu() {
    if (_menuEntry != null) { _closeMenu(); return; }
    setState(() => _menuOpen = true);
    final topPadding = MediaQuery.of(context).padding.top;
    const menuWidth = 118.0;

    _menuEntry = OverlayEntry(
      builder: (ctx) {
        return Stack(
          children: [
            Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: _closeMenu)),
            Positioned(
              right: 12,
              top: topPadding + 44,
              width: menuWidth,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 14, offset: const Offset(0, 4))],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildMenuItem(icon: Icons.edit_outlined, label: '编辑', color: const Color(0xFF222222), onTap: () async { _closeMenu(); await _openEditPage(); }),
                      _buildMenuItem(icon: Icons.grid_view, label: '排序', color: const Color(0xFF222222), onTap: () { _closeMenu(); _openSortSheet(); }),
                      _buildMenuItem(icon: Icons.delete_outline, label: '删除', color: const Color(0xFFE04F4F), onTap: () async { _closeMenu(); await _deleteBookList(); }),
                    ],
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
    if (mounted) setState(() => _menuOpen = false);
  }

  Widget _buildMenuItem({required IconData icon, required String label, required Color color, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 46,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [Icon(icon, size: 18, color: color), const SizedBox(width: 10), Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: color))]),
        ),
      ),
    );
  }

  Future<void> _openEditPage() async {
    if (_detail == null) return;
    final updated = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => EditBookListPage(
          bookListId: widget.bookListId,
          initialName: _detail!.name,
          initialDesc: _detail!.description,
          initialPublic: _detail!.isPublic,
          comics: _detail!.comics,
          initialCoverComicId: _detail!.coverComicId,
        ),
      ),
    );
    if (updated != null && mounted) {
      await _loadDetail();
    }
  }

  Future<void> _deleteBookList() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除漫单'),
        content: const Text('确定要删除这个漫单吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
        ],
      ),
    );
    if (confirm != true) return;
    final (ok, msg) = await BookListDetailApiService.deleteBookList(widget.bookListId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _openSortSheet() async {
    if (_detail == null || _detail!.comics.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('暂无漫画可排序')));
      return;
    }
    final sorted = await showModalBottomSheet<List<BookListComic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.45),
      builder: (_) => ReorderBookListSheet(initialList: List<BookListComic>.from(_detail!.comics)),
    );
    if (sorted != null && mounted) {
      final (ok, msg) = await BookListDetailApiService.saveSort(widget.bookListId, sorted.map((e) => e.id).toList());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      if (ok) {
        setState(() {
          _detail = BookListDetailData(id: _detail!.id, name: _detail!.name, description: _detail!.description, statusText: _detail!.statusText, views: _detail!.views, isPublic: _detail!.isPublic, coverComicId: _detail!.coverComicId, cover: _detail!.cover, comics: sorted);
        });
      }
    }
  }

  Future<void> _addComics() async {
    final result = await Navigator.push<Set<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => AddComicToBookListPage(
          bookListId: widget.bookListId,
          initialSelectedIds: _detail!.comics.map((e) => e.id).toSet(),
        ),
      ),
    );
    if (result != null && mounted) {
      _loadDetail();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFA6A6A6),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFF5C644)))
          : (_detail == null
              ? Center(child: Text(_error.isNotEmpty ? _error : '加载失败', style: const TextStyle(color: Colors.white)))
              : Stack(
                  children: [
                    if (_currentCoverUrl != null)
                      Container(
                        height: 290,
                        width: double.infinity,
                        decoration: BoxDecoration(image: DecorationImage(image: NetworkImage(_currentCoverUrl!), fit: BoxFit.cover)),
                        child: Container(color: Colors.black.withOpacity(0.42)),
                      )
                    else
                      Container(height: 290, width: double.infinity, color: const Color(0xFFA6A6A6), child: CustomPaint(painter: _BigEggBackgroundPainter())),
                    Positioned(
                      top: 0, left: 0, right: 0, height: 260,
                      child: SafeArea(
                        bottom: false,
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(icon: const Icon(Icons.chevron_left, color: Colors.white, size: 30), onPressed: () => Navigator.pop(context, true)),
                                if (!widget.readOnly)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: GestureDetector(
                                      onTap: _toggleMoreMenu,
                                      child: Container(
                                        width: 34, height: 34,
                                        decoration: BoxDecoration(color: _menuOpen ? Colors.black26 : Colors.transparent, shape: BoxShape.circle),
                                        alignment: Alignment.center,
                                        child: const Icon(Icons.more_vert, color: Colors.white, size: 22),
                                      ),
                                    ),
                                  )
                                else
                                  const SizedBox(width: 42, height: 34),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                children: [
                                  _buildSquareCover(_detail!.views),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(_detail!.name, style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: Colors.white)),
                                        const SizedBox(height: 8),
                                        Text(_detail!.description.isNotEmpty ? _detail!.description : _detail!.statusText, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Colors.white70)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (widget.readOnly) ...[
                              const Spacer(),
                              Padding(
                                padding: const EdgeInsets.only(right: 16, bottom: 8),
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: GestureDetector(
                                    onTap: () => setState(() => _isFavorited = !_isFavorited),
                                    child: Container(
                                      height: 32,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF5C644),
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(_isFavorited ? Icons.favorite : Icons.favorite_border, size: 15, color: Colors.white),
                                          const SizedBox(width: 4),
                                          Text(_isFavorited ? '已收藏' : '收藏', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 255, left: 0, right: 0, bottom: 0,
                      child: Container(
                        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 16),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Text('共${_detail!.comics.length}部漫画', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF888888))),
                            ),
                            const SizedBox(height: 14),
                            Expanded(
                              child: GridView.builder(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                physics: const BouncingScrollPhysics(),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 14, childAspectRatio: 0.56),
                                itemCount: _detail!.comics.length + (widget.readOnly ? 0 : 1),
                                itemBuilder: (context, index) {
                                  if (!widget.readOnly && index == _detail!.comics.length) return _buildAddComicCard();
                                  final comic = _detail!.comics[index];
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: comic.cover.isNotEmpty
                                              ? Image.network(comic.cover, fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEAEAEA)))
                                              : Container(color: const Color(0xFFEAEAEA)),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(comic.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF222222))),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                )),
    );
  }

  Widget _buildSquareCover(int views) {
    final coverUrl = _currentCoverUrl;
    return Container(
      width: 72, height: 72,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (coverUrl != null && coverUrl.isNotEmpty)
            Image.network(coverUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: CustomPaint(size: const Size(46, 38), painter: _MiniEggPainter())))
          else
            Center(child: CustomPaint(size: const Size(46, 38), painter: _MiniEggPainter())),
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: Container(
              height: 22, padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black.withOpacity(0.45), Colors.transparent])),
              child: Row(children: [const Icon(Icons.visibility_outlined, size: 12, color: Colors.white), const SizedBox(width: 3), Text('$views', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600))]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddComicCard() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _addComics,
      child: Column(
        children: [
          Expanded(child: Container(width: double.infinity, decoration: BoxDecoration(color: const Color(0xFFEAEAEA), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.add, size: 28, color: Color(0xFF777777)))),
          const SizedBox(height: 6),
          const Center(child: Text('新增漫画', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Color(0xFF777777)))),
        ],
      ),
    );
  }
}

class ReorderBookListSheet extends StatefulWidget {
  final List<BookListComic> initialList;
  const ReorderBookListSheet({super.key, required this.initialList});

  @override
  State<ReorderBookListSheet> createState() => _ReorderBookListSheetState();
}

class _ReorderBookListSheetState extends State<ReorderBookListSheet> {
  late List<BookListComic> _list;

  @override
  void initState() {
    super.initState();
    _list = List<BookListComic>.from(widget.initialList);
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _list.removeAt(oldIndex);
      _list.insert(newIndex, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      height: screenHeight * 0.78,
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      child: Column(
        children: [
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Text('长按拖拽排序', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: Color(0xFF888888))),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 64,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFDDDDDD), width: 1)),
                    child: const Text('取消', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Color(0xFF222222))),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => Navigator.pop(context, _list),
                  child: Container(
                    width: 64,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(16)),
                    child: const Text('保存', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: ReorderableListView.builder(
              padding: EdgeInsets.only(bottom: bottomPadding + 20),
              physics: const BouncingScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _list.length,
              onReorder: _onReorder,
              proxyDecorator: (child, index, animation) {
                return AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) {
                    return Material(
                      color: Colors.transparent,
                      elevation: 0,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.10), blurRadius: 14, offset: const Offset(0, 4))],
                        ),
                        child: child,
                      ),
                    );
                  },
                  child: child,
                );
              },
              itemBuilder: (context, index) {
                final item = _list[index];
                return Padding(
                  key: ValueKey(item.id),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: SizedBox(
                    height: 58,
                    child: Row(
                      children: [
                        ReorderableDelayedDragStartListener(
                          index: index,
                          child: const Padding(padding: EdgeInsets.symmetric(horizontal: 4, vertical: 12), child: _DragHandleIcon()),
                        ),
                        const SizedBox(width: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: item.cover.isNotEmpty
                              ? Image.network(item.cover, width: 40, height: 56, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 40, height: 56, color: const Color(0xFFEEEEEE)))
                              : Container(width: 40, height: 56, color: const Color(0xFFEEEEEE)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(child: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF222222)))),
                      ],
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

class _DragHandleIcon extends StatelessWidget {
  const _DragHandleIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 14,
      height: 14,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(height: 2, width: 12, color: const Color(0xFF777777)),
          Container(height: 2, width: 12, color: const Color(0xFF777777)),
        ],
      ),
    );
  }
}

class _BigEggBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.44);
    final borderPaint = Paint()
      ..color = const Color(0xFF111111)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 26;
    final yellowPaint = Paint()..color = const Color(0xFFB59B1E);
    final eggPath = Path()..addOval(Rect.fromCenter(center: center, width: size.width * 0.76, height: size.height * 0.62));
    canvas.save();
    canvas.clipPath(eggPath);
    canvas.drawCircle(Offset(size.width * 0.58, size.height * 0.42), size.width * 0.28, yellowPaint);
    canvas.restore();
    canvas.drawPath(eggPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MiniEggPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(center: Offset(size.width * 0.5, size.height * 0.5), width: size.width * 0.92, height: size.height * 0.84);
    final path = Path()..addOval(rect);
    canvas.save();
    canvas.clipPath(path);
    canvas.drawCircle(Offset(size.width * 0.58, size.height * 0.52), size.width * 0.32, Paint()..color = const Color(0xFFF5C644));
    canvas.restore();
    canvas.drawPath(path, Paint()..color = const Color(0xFF1A1A1A)..style = PaintingStyle.stroke..strokeWidth = 3.2);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
