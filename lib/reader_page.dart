import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'reading_history.dart';

// ============================================================================
// 1. 数据模型
// ============================================================================

class ChapterItem {
  final String id;
  final String title;

  ChapterItem({required this.id, required this.title});

  factory ChapterItem.fromJson(Map<String, dynamic> json) {
    return ChapterItem(
      id: json['id']?.toString() ?? '',
      title: json['title'] ?? '',
    );
  }
}

class ComicChaptersResponse {
  final String comicId;
  final String comicTitle;
  final List<String> lines; // 显示名称
  final List<String> lineCodes; // 实际编码
  final List<ChapterItem> chapters;

  ComicChaptersResponse({
    required this.comicId,
    required this.comicTitle,
    required this.lines,
    required this.lineCodes,
    required this.chapters,
  });

  factory ComicChaptersResponse.fromJson(Map<String, dynamic> json) {
    final lines = List<String>.from(json['lines'] ?? ['默认线路']);
    final codes = List<String>.from(json['lineCodes'] ?? json['lines'] ?? ['默认线路']);
    return ComicChaptersResponse(
      comicId: json['comicId'] ?? '',
      comicTitle: json['comicTitle'] ?? '',
      lines: lines,
      lineCodes: codes,
      chapters: (json['chapters'] as List? ?? []).map((e) => ChapterItem.fromJson(e)).toList(),
    );
  }
}

class ChapterContentResponse {
  final String chapterId;
  final String chapterTitle;
  final List<String> images;

  ChapterContentResponse({
    required this.chapterId,
    required this.chapterTitle,
    required this.images,
  });

  factory ChapterContentResponse.fromJson(Map<String, dynamic> json) {
    return ChapterContentResponse(
      chapterId: json['chapterId'] ?? '',
      chapterTitle: json['chapterTitle'] ?? '',
      images: List<String>.from(json['images'] ?? []),
    );
  }
}

// ============================================================================
// 2. 阅读器 API 服务
// ============================================================================

class ReaderApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const bool enableMockFallback = ApiConfig.enableMockFallback;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Future<ComicChaptersResponse> fetchChapters(String comicId) async {
    try {
      // 对接 maccms-go：manga/get_detail（包含章节信息）
      final res = await http
          .get(Uri.parse('$baseUrl/manga/get_detail').replace(queryParameters: {'id': comicId}))
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if ((json['code'] ?? 0) != 1) throw Exception(json['msg'] ?? 'error');
        final data = Map<String, dynamic>.from((json['data'] ?? {}) as Map);
        final comicTitle = (data['manga_name'] ?? data['comicTitle'] ?? '').toString();

        // maccms-go 章节结构：manga_chapter_list = [{sid,from,url,note,...}]
        final chapterListRaw = (data['manga_chapter_list'] as List? ?? []);
        final lines = <String>[];
        final lineCodes = <String>[];
        final chapters = <ChapterItem>[];

        for (final src in chapterListRaw) {
          if (src is! Map) continue;
          final from = (src['from'] ?? '').toString().trim();
          final note = (src['note'] ?? '').toString().trim();
          final name = (src['name'] ?? src['source_name'] ?? '').toString().trim();
          final code = from.isNotEmpty ? from : '默认线路';
          // 显示名称优先级：name/note > 可读名称 > 线路N（避免显示编码）
          String display = name.isNotEmpty ? name : (note.isNotEmpty ? note : '');
          if (display.isEmpty) {
            final isCodeLike = RegExp(r'^[a-zA-Z0-9_\-]+$').hasMatch(code) && !RegExp(r'[\u4e00-\u9fff]').hasMatch(code);
            if (code == '默认线路' || !isCodeLike) {
              display = code;
            } else {
              display = '线路${lines.length + 1}';
            }
          }
          if (code.isNotEmpty) {
            lines.add(display);
            lineCodes.add(code);
          }
          final url = (src['url'] ?? '').toString();
          // url 常见格式："第1话$xxx#第2话$xxx" 或 JSON/其它格式；做 best-effort 解析
          if (url.isNotEmpty && chapters.isEmpty) {
            // 旧版章节分隔是换行；# 可能用于 标题#封面$地址
            List<String> segs = url.split(RegExp(r'[\r\n]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
            if (segs.length <= 1) {
              final byHash = url.split('#').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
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
                final rest = parts.sublist(1).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                final id = rest.join('\$'); // 地址或多图直链
                if (title.isNotEmpty) {
                  chapters.add(ChapterItem(id: id.isNotEmpty ? id : title, title: title));
                }
                continue;
              }
              // 格式：标题#封面$地址 => ["标题", "封面$地址"]
              if (parts.length == 1 && !isImg(s) && i + 1 < segs.length && segs[i + 1].contains('\$')) {
                final np = segs[i + 1].split('\$');
                String id = s;
                if (np.length >= 2) {
                  final x = np[0].trim();
                  final y = np[1].trim();
                  if (isImg(x) && isUrlLike(y)) id = y;
                  else if (isImg(y) && isUrlLike(x)) id = x;
                  else id = y; // 默认 封面$地址 => 地址在后
                }
                chapters.add(ChapterItem(id: id.isNotEmpty ? id : s, title: s));
                i++;
                continue;
              }
              // 图片段（#封面）跳过
              if (parts.length == 1 && isImg(s)) continue;
              if (parts.isEmpty) continue;
              final title = parts[0].trim();
              String id = parts.length > 1 ? parts[1].trim() : title;
              if (parts.length > 2) {
                final rest = parts.sublist(1).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                final imgCount = rest.where((e) => isImg(e) || isUrlLike(e)).length;
                // 旧版多图直连：标题$图1$图2$图3（不需要#）
                if (rest.length >= 2 && imgCount == rest.length && rest.where(isImg).length >= 2) {
                  id = rest.join('\$');
                } else {
                  final a = parts[1].trim();
                  final b = parts[2].trim();
                  if (isImg(a) && isUrlLike(b)) id = b;       // 标题$封面$地址
                  else if (isImg(b) && isUrlLike(a)) id = a;  // 标题$地址$封面
                  else id = b; // 默认 标题$封面$地址
                }
              }
              if (title.isNotEmpty) {
                chapters.add(ChapterItem(id: id.isNotEmpty ? id : title, title: title));
              }
            }
          }
        }

        return ComicChaptersResponse(
          comicId: comicId,
          comicTitle: comicTitle.isNotEmpty ? comicTitle : '漫画',
          lines: lines.isNotEmpty ? lines : ['默认线路'],
          lineCodes: lineCodes.isNotEmpty ? lineCodes : ['默认线路'],
          chapters: chapters,
        );
      }
      throw Exception('HTTP ${res.statusCode}');
    } catch (e) {
      if (enableMockFallback) {
        await Future.delayed(const Duration(milliseconds: 200));
        return _mockChapters(comicId);
      }
      rethrow;
    }
  }

  static Future<void> reportHistory({
    required String comicId,
    String chapterId = '',
  }) async {
    final token = ApiConfig.authToken;
    if (token.isEmpty) return;
    try {
      final uri = Uri.parse('$baseUrl/v1/user/history');
      await http.post(uri, headers: {
        'Authorization': 'Bearer $token',
      }, body: {
        'vod_id': comicId,
        'mid': '12',
        'episode_index': chapterId,
        'req_id': '${comicId}_${chapterId}_${DateTime.now().millisecondsSinceEpoch}',
        'client_ts': DateTime.now().millisecondsSinceEpoch.toString(),
      }).timeout(_timeout);
    } catch (_) {}
  }

  static List<String> _parseDirectImages(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return [];
    // 支持旧版多图直连：$图1$图2$图3 或 图1$图2$图3
    final parts = s.split('\$').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    bool isImg(String v) {
      final l = v.toLowerCase();
      return l.startsWith('http://') || l.startsWith('https://');
    }
    final imgs = parts.where(isImg).toList();
    if (imgs.length >= 2) return imgs;
    if (imgs.length == 1 && parts.length <= 2) return imgs;
    // 单个直链图片
    if (isImg(s)) return [s];
    return [];
  }

  static Future<ChapterContentResponse> fetchChapterContent({
    required String comicId,
    required String chapterId,
    required String line,
  }) async {
    try {
      // 兼容旧版多图直连：$图1$图2$图3（不需要#）
      final direct = _parseDirectImages(chapterId);
      if (direct.isNotEmpty) {
        return ChapterContentResponse(
          chapterId: chapterId,
          chapterTitle: '',
          images: direct,
        );
      }
      // maccms-go 漫画图片内容接口因站点/源不同差异较大，这里预留对接点；
      // 若后端提供标准图片列表接口可在此映射。当前优先尝试通用接口。
      final uri = Uri.parse('$baseUrl/manga/get_chapter').replace(queryParameters: {
        'id': comicId,
        'chapter_id': chapterId,
        'line': line,
      });
      final res = await http.get(uri).timeout(_timeout);
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = (json['data'] ?? json) as Map;
        final images = (data['images'] as List? ?? []).map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
        if (images.isNotEmpty) {
          return ChapterContentResponse(
            chapterId: chapterId,
            chapterTitle: (data['chapterTitle'] ?? data['title'] ?? '').toString(),
            images: images,
          );
        }
      }
      throw Exception('no images');
    } catch (e) {
      if (enableMockFallback) {
        await Future.delayed(const Duration(milliseconds: 200));
        final index = int.tryParse(chapterId.replaceAll(RegExp(r'[^0-9]'), '')) ?? 1;
        return ChapterContentResponse(
          chapterId: chapterId,
          chapterTitle: '第0$index话',
          images: [
            'https://picsum.photos/seed/read_${chapterId}_1/800/1400',
            'https://picsum.photos/seed/read_${chapterId}_2/800/1200',
            'https://picsum.photos/seed/read_${chapterId}_3/800/1300',
          ],
        );
      }
      rethrow;
    }
  }

  static ComicChaptersResponse _mockChapters(String comicId) {
    final titles = [
      '第1话', '第2话', '第3话', '第5话', '第6话', '第4话',
      '第7话', '第8话', '第9话', '第10话', '第11话', '第12话',
      '第13话', '第14话', '第15话', '第16话', '第17话'
    ];
    return ComicChaptersResponse(
      comicId: comicId,
      comicTitle: '不要骚扰上司',
      lines: ['默认线路', '备用线路A', '备用线路B'],
      lineCodes: ['默认线路', '备用线路A', '备用线路B'],
      chapters: List.generate(
        titles.length,
        (i) => ChapterItem(id: 'ch${i + 1}', title: titles[i]),
      ),
    );
  }
}

// ============================================================================
// 3. 阅读器页面 (ReaderPage)
// ============================================================================

class ReaderPage extends StatefulWidget {
  final String comicId;
  final String? comicTitle;
  final String? cover;
  const ReaderPage({super.key, this.comicId = 'c1', this.comicTitle, this.cover});

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  // 漫画数据
  ComicChaptersResponse? _chaptersData;
  int _currentChapterIndex = 0;
  String _currentLine = '默认线路';
  List<String> _currentImages = [];
  bool _loadingContent = true;
  String? _errorMsg;

  // 浮层显隐状态
  bool _showControls = false;
  bool _showSettingsSheet = false;
  bool _showCatalogDrawer = false;

  // 阅读设置项
  // 0: 上下滚动, 1: 普通模式(右翻), 2: 日漫模式(左翻)
  int _readMode = 0;
  Color _bgColor = Colors.white;
  bool _allowZoom = true;
  bool _disableTapScroll = false;
  bool _isAscending = true;

  final ScrollController _scrollController = ScrollController();
  final Set<String> _precachedUrls = {};
  ChapterContentResponse? _nextChapterCache;
  bool _preloadingNextChapter = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _scrollController.addListener(_onScroll);
    _initReader();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0) return;
    final progress = pos.pixels / pos.maxScrollExtent;
    // 接近底部时预加载下一话
    if (progress > 0.75) {
      _preloadNextChapter();
    }
  }

  void _precacheImage(String url) {
    if (!mounted || url.isEmpty || _precachedUrls.contains(url)) return;
    _precachedUrls.add(url);
    // ignore: discarded_futures
    precacheImage(NetworkImage(url), context).catchError((_) {
      _precachedUrls.remove(url);
    });
  }

  void _preloadImagesAround(int index, {int ahead = 3}) {
    if (_currentImages.isEmpty) return;
    final start = index;
    final end = (index + ahead).clamp(0, _currentImages.length - 1);
    for (var i = start; i <= end; i++) {
      _precacheImage(_currentImages[i]);
    }
  }

  Future<void> _preloadNextChapter() async {
    if (_preloadingNextChapter || _chaptersData == null) return;
    final nextIndex = _currentChapterIndex + 1;
    if (nextIndex < 0 || nextIndex >= _chaptersData!.chapters.length) return;
    final nextChapter = _chaptersData!.chapters[nextIndex];
    // 已缓存
    if (_nextChapterCache != null && _nextChapterCache!.chapterId == nextChapter.id) return;

    _preloadingNextChapter = true;
    try {
      final content = await ReaderApiService.fetchChapterContent(
        comicId: widget.comicId,
        chapterId: nextChapter.id,
        line: _currentLine,
      );
      _nextChapterCache = content;
      // 预加载下一话前几张图
      for (final url in content.images.take(2)) {
        _precacheImage(url);
      }
    } catch (_) {
      // 预加载失败忽略
    } finally {
      _preloadingNextChapter = false;
    }
  }

  Future<void> _initReader() async {
    setState(() {
      _loadingContent = true;
      _errorMsg = null;
    });
    try {
      final data = await ReaderApiService.fetchChapters(widget.comicId);
      if (!mounted) return;
      if (data.chapters.isEmpty) {
        setState(() {
          _chaptersData = data;
          _loadingContent = false;
          _errorMsg = '暂无章节内容';
        });
        return;
      }
      setState(() {
        _chaptersData = data;
        _currentLine = data.lines.isNotEmpty ? data.lines.first : '默认线路';
      });
      await _loadChapter(0);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingContent = false;
        _errorMsg = '加载失败，请检查网络或稍后重试';
      });
    }
  }

  Future<void> _loadChapter(int index) async {
    if (_chaptersData == null) return;
    if (index < 0 || index >= _chaptersData!.chapters.length) return;
    final ch = _chaptersData!.chapters[index];

    // 优先使用预加载缓存
    ChapterContentResponse? content;
    if (_nextChapterCache != null && _nextChapterCache!.chapterId == ch.id) {
      content = _nextChapterCache;
      _nextChapterCache = null;
    }

    setState(() {
      _currentChapterIndex = index;
      _loadingContent = content == null;
      _errorMsg = null;
    });

    try {
      content ??= await ReaderApiService.fetchChapterContent(
        comicId: widget.comicId,
        chapterId: ch.id,
        line: _currentLine,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _currentImages = [];
        _loadingContent = false;
        _errorMsg = '章节加载失败，请稍后重试';
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _currentImages = content!.images;
      _loadingContent = false;
      _errorMsg = _currentImages.isEmpty ? '暂无章节图片' : null;
    });

    // 保存最近阅读记录
    // ignore: discarded_futures
    ReadingHistoryService.saveLastRead(ReadingHistoryItem(
      comicId: widget.comicId,
      title: widget.comicTitle ?? _chaptersData?.comicTitle ?? '',
      cover: widget.cover ?? '',
      chapterTitle: ch.title,
    ));
    // 上报后端历史记录（Redis/后端存储）
    // ignore: discarded_futures
    ReaderApiService.reportHistory(comicId: widget.comicId, chapterId: ch.title);

    // 预加载当前章节前几张 + 下一章
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _preloadImagesAround(0, ahead: 4);
      _preloadNextChapter();
    });

    // 切章后回到顶部
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusBarHeight = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: _bgColor,
      body: Stack(
        children: [
          // 1. 底层漫画阅读区
          _buildReaderContent(),

          // 2. 中间点击热区（控制显隐浮层）
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                if (_showSettingsSheet || _showCatalogDrawer) {
                  setState(() {
                    _showSettingsSheet = false;
                    _showCatalogDrawer = false;
                  });
                } else {
                  setState(() => _showControls = !_showControls);
                }
              },
            ),
          ),

          // 3. 阅读控制栏浮层（图2）
          if (_showControls && !_showSettingsSheet && !_showCatalogDrawer)
            _buildControlsOverlay(statusBarHeight, bottomPadding),

          // 4. 阅读设置底部弹窗遮罩与面板（图3）
          if (_showSettingsSheet) _buildSettingsOverlay(bottomPadding),

          // 5. 章节目录右侧抽屉（图4）
          if (_showCatalogDrawer) _buildCatalogDrawer(statusBarHeight, bottomPadding),
        ],
      ),
    );
  }

  // ---------------- 底层阅读内容 ----------------
  Widget _buildReaderContent() {
    if (_loadingContent) {
      return const Center(
        child: CircularProgressIndicator(
          color: Color(0xFFF5C644),
        ),
      );
    }

    if (_errorMsg != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_errorMsg!, style: const TextStyle(color: Color(0xFF888888), fontSize: 14)),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () {
                  if (_chaptersData == null || _chaptersData!.chapters.isEmpty) {
                    _initReader();
                  } else {
                    _loadChapter(_currentChapterIndex);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  decoration: BoxDecoration(color: const Color(0xFFF5C644), borderRadius: BorderRadius.circular(18)),
                  child: const Text('重试', style: TextStyle(color: Color(0xFF222222), fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget scrollContent = ListView.builder(
      controller: _scrollController,
      physics: _disableTapScroll ? const NeverScrollableScrollPhysics() : const BouncingScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: _currentImages.length,
      // 懒加载：builder 仅构建可视区域附近的图片
      itemBuilder: (context, index) {
        // 预加载后面几张
        _preloadImagesAround(index + 1, ahead: 2);
        return Image.network(
          _currentImages[index],
          width: double.infinity,
          fit: BoxFit.fitWidth,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Container(
              height: 420,
              color: _bgColor,
              alignment: Alignment.center,
              child: CircularProgressIndicator(
                value: loadingProgress.expectedTotalBytes != null
                    ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!
                    : null,
                color: const Color(0xFFF5C644),
                strokeWidth: 2.5,
              ),
            );
          },
          errorBuilder: (_, __, ___) => Container(
            height: 360,
            color: const Color(0xFFEEEEEE),
            alignment: Alignment.center,
            child: const Text('图片加载失败', style: TextStyle(color: Colors.grey)),
          ),
        );
      },
    );

    if (_allowZoom) {
      scrollContent = InteractiveViewer(
        minScale: 1.0,
        maxScale: 3.0,
        child: scrollContent,
      );
    }

    // 普通模式 / 日漫模式采用横向 PageView（懒加载 + 预加载）
    if (_readMode != 0) {
      final isRtl = _readMode == 2;
      final pages = isRtl ? _currentImages.reversed.toList() : _currentImages;
      return PageView.builder(
        reverse: isRtl,
        itemCount: pages.length,
        onPageChanged: (index) {
          // 预加载后续页面
          for (var i = index + 1; i <= index + 2 && i < pages.length; i++) {
            _precacheImage(pages[i]);
          }
          // 翻到末尾附近时预加载下一话
          if (index >= pages.length - 2) {
            _preloadNextChapter();
          }
        },
        itemBuilder: (context, index) {
          // 构建时也触发预加载
          for (var i = index + 1; i <= index + 2 && i < pages.length; i++) {
            _precacheImage(pages[i]);
          }
          final image = Center(
            child: Image.network(
              pages[index],
              fit: BoxFit.contain,
              width: double.infinity,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return Center(
                  child: CircularProgressIndicator(
                    value: loadingProgress.expectedTotalBytes != null
                        ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!
                        : null,
                    color: const Color(0xFFF5C644),
                  ),
                );
              },
            ),
          );
          if (!_allowZoom) return image;
          return InteractiveViewer(
            minScale: 1.0,
            maxScale: 3.0,
            child: image,
          );
        },
      );
    }

    return scrollContent;
  }

  // ---------------- 控制栏浮层（图2） ----------------
  Widget _buildControlsOverlay(double statusBarHeight, double bottomPadding) {
    final chapterTitle = _chaptersData?.chapters[_currentChapterIndex].title ?? '第01话';
    final total = _chaptersData?.chapters.length ?? 1;

    return Stack(
      children: [
        // 半透明遮罩
        Positioned.fill(
          child: Container(color: Colors.black.withOpacity(0.18)),
        ),
        // 顶部返回栏
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(
            padding: EdgeInsets.only(top: statusBarHeight, left: 8, right: 16),
            height: statusBarHeight + 52,
            color: Colors.white,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left, size: 28, color: Color(0xFF222222)),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: 4),
                Text(
                  chapterTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF222222),
                  ),
                ),
              ],
            ),
          ),
        ),
        // 底部控制面板
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(14, 16, 14, bottomPadding + 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 第一行：上一话 - 滑块 - 下一话
                Row(
                  children: [
                    GestureDetector(
                      onTap: _currentChapterIndex > 0
                          ? () => _loadChapter(_currentChapterIndex - 1)
                          : null,
                      child: Text(
                        '上一话',
                        style: TextStyle(
                          fontSize: 14.5,
                          color: _currentChapterIndex > 0
                              ? const Color(0xFF222222)
                              : const Color(0xFF999999),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // 自定义滑块条
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 12,
                          activeTrackColor: const Color(0xFFF5C644),
                          inactiveTrackColor: const Color(0xFFF2F2F2),
                          thumbColor: Colors.white,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 13,
                            elevation: 3,
                          ),
                          overlayShape: SliderComponentShape.noOverlay,
                        ),
                        child: Slider(
                          value: _currentChapterIndex.toDouble(),
                          min: 0,
                          max: (total - 1).clamp(1, 999).toDouble(),
                          onChanged: (val) {
                            final idx = val.round();
                            if (idx != _currentChapterIndex) _loadChapter(idx);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: _currentChapterIndex < total - 1
                          ? () => _loadChapter(_currentChapterIndex + 1)
                          : null,
                      child: Text(
                        '下一话',
                        style: TextStyle(
                          fontSize: 14.5,
                          color: _currentChapterIndex < total - 1
                              ? const Color(0xFF222222)
                              : const Color(0xFF999999),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // 第二行：目录 / 换线路 / 设置
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildBottomBarButton(
                      icon: Icons.format_list_bulleted,
                      label: '目录',
                      onTap: () {
                        setState(() {
                          _showControls = false;
                          _showCatalogDrawer = true;
                        });
                      },
                    ),
                    _buildBottomBarButton(
                      icon: Icons.sync_alt,
                      label: '换线路',
                      onTap: () => _showLinePicker(),
                    ),
                    _buildBottomBarButton(
                      icon: Icons.settings_outlined,
                      label: '设置',
                      onTap: () {
                        setState(() {
                          _showControls = false;
                          _showSettingsSheet = true;
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomBarButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: const Color(0xFF222222)),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 13, color: Color(0xFF222222)),
            ),
          ],
        ),
      ),
    );
  }

  // 切换线路弹窗
  void _showLinePicker() {
    final lines = _chaptersData?.lines ?? [];
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111111) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('选择线路', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              ...lines.map((line) => ListTile(
                    title: Text(line),
                    trailing: line == _currentLine
                        ? const Icon(Icons.check, color: Color(0xFFF5C644))
                        : null,
                    onTap: () {
                      Navigator.pop(context);
                      setState(() {
                        _currentLine = line;
                        _nextChapterCache = null;
                        _precachedUrls.clear();
                      });
                      _loadChapter(_currentChapterIndex);
                    },
                  )),
            ],
          ),
        );
      },
    );
  }

  // ---------------- 阅读设置弹窗（图3） ----------------
  Widget _buildSettingsOverlay(double bottomPadding) {
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => setState(() => _showSettingsSheet = false),
            child: Container(color: Colors.black.withOpacity(0.45)),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(18, 20, 18, bottomPadding + 24),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. 阅读模式
                Row(
                  children: [
                    const Text(
                      '阅读模式',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: Color(0xFF222222)),
                    ),
                    const Spacer(),
                    _buildModeButton(0, '上下滚动', '↑↓'),
                    const SizedBox(width: 8),
                    _buildModeButton(1, '普通模式', '→'),
                    const SizedBox(width: 8),
                    _buildModeButton(2, '日漫模式', '←'),
                  ],
                ),
                const SizedBox(height: 24),
                // 2. 背景颜色
                Row(
                  children: [
                    const Text(
                      '背景颜色',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: Color(0xFF222222)),
                    ),
                    const Spacer(),
                    _buildColorSwatch(Colors.black),
                    const SizedBox(width: 12),
                    _buildColorSwatch(Colors.white),
                  ],
                ),
                const SizedBox(height: 22),
                // 3. 允许缩放
                Row(
                  children: [
                    const Text(
                      '允许缩放',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: Color(0xFF222222)),
                    ),
                    const Spacer(),
                    Switch(
                      value: _allowZoom,
                      activeThumbColor: Colors.white,
                      activeTrackColor: const Color(0xFFF5C644),
                      inactiveThumbColor: Colors.white,
                      inactiveTrackColor: const Color(0xFFF2F2F2),
                      onChanged: (v) => setState(() => _allowZoom = v),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // 4. 禁用点击滚动
                Row(
                  children: [
                    const Text(
                      '禁用点击滚动',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: Color(0xFF222222)),
                    ),
                    const Spacer(),
                    Switch(
                      value: _disableTapScroll,
                      activeThumbColor: Colors.white,
                      activeTrackColor: const Color(0xFFF5C644),
                      inactiveThumbColor: Colors.white,
                      inactiveTrackColor: const Color(0xFFF2F2F2),
                      onChanged: (v) => setState(() => _disableTapScroll = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModeButton(int modeIndex, String label, String symbol) {
    final isSelected = _readMode == modeIndex;
    final activeColor = const Color(0xFFF5C644);
    final inactiveColor = const Color(0xFF777777);

    return GestureDetector(
      onTap: () => setState(() => _readMode = modeIndex),
      child: Container(
        width: 66,
        height: 56,
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFF8E1) : const Color(0xFFF7F7F7),
          borderRadius: BorderRadius.circular(8),
          border: isSelected ? Border.all(color: activeColor, width: 1.2) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              symbol,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: isSelected ? activeColor : inactiveColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isSelected ? activeColor : inactiveColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildColorSwatch(Color color) {
    final isWhite = color == Colors.white;
    final isSelected = _bgColor == color;

    return GestureDetector(
      onTap: () => setState(() => _bgColor = color),
      child: Container(
        width: 42,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
          border: isWhite ? Border.all(color: const Color(0xFFE5E5E5), width: 1) : null,
        ),
        child: isSelected
            ? Align(
                alignment: Alignment.bottomRight,
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF5C644),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(6),
                      bottomRight: Radius.circular(7),
                    ),
                  ),
                  child: const Icon(Icons.check, size: 11, color: Colors.white),
                ),
              )
            : null,
      ),
    );
  }

  // ---------------- 章节抽屉（图4） ----------------
  Widget _buildCatalogDrawer(double statusBarHeight, double bottomPadding) {
    final comicTitle = _chaptersData?.comicTitle ?? widget.comicTitle ?? '漫画';
    final chapters = List<ChapterItem>.from(_chaptersData?.chapters ?? []);

    return Stack(
      children: [
        // 左侧黑色半透明遮罩
        Positioned.fill(
          child: GestureDetector(
            onTap: () => setState(() => _showCatalogDrawer = false),
            child: Container(color: Colors.black.withOpacity(0.55)),
          ),
        ),
        // 右侧白色抽屉
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: MediaQuery.of(context).size.width * 0.76,
          child: Container(
            color: Colors.white,
            padding: EdgeInsets.only(top: statusBarHeight + 18, bottom: bottomPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 漫画标题
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Text(
                    comicTitle,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF222222),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(height: 1, color: Color(0xFFF2F2F2)),
                const SizedBox(height: 14),
                // 共 X 章 + 正序
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '共 ${chapters.length} 章',
                        style: const TextStyle(fontSize: 13.5, color: Color(0xFF888888)),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _isAscending = !_isAscending),
                        child: Row(
                          children: [
                            Icon(
                              _isAscending ? Icons.arrow_downward : Icons.arrow_upward,
                              size: 14,
                              color: const Color(0xFFE5B832),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              _isAscending ? '正序' : '倒序',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFE5B832),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // 章节列表
                Expanded(
                  child: ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: chapters.length,
                    itemBuilder: (context, index) {
                      final item = chapters[index];
                      final isCurrent = index == _currentChapterIndex;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() => _showCatalogDrawer = false);
                          _loadChapter(index);
                        },
                        child: Container(
                          height: 50,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              if (isCurrent) ...[
                                const Icon(
                                  Icons.location_on,
                                  size: 17,
                                  color: Color(0xFFF5C644),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                item.title,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                                  color: isCurrent ? const Color(0xFFF5C644) : const Color(0xFF222222),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
