import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'center_toast.dart';

class AnnouncementData {
  final String id;
  final String title;
  final String content;
  final String link;
  final int isForce;

  AnnouncementData({
    required this.id,
    required this.title,
    required this.content,
    required this.link,
    required this.isForce,
  });

  factory AnnouncementData.fromJson(Map<String, dynamic> json) {
    return AnnouncementData(
      id: (json['id'] ?? json['notice_id'] ?? '').toString(),
      title: (json['title'] ?? json['notify_title'] ?? '重要公告').toString(),
      content: (json['content'] ?? json['notify_content'] ?? json['intro'] ?? '').toString(),
      link: (json['link'] ?? json['notify_link'] ?? '').toString(),
      isForce: int.tryParse('${json['is_force'] ?? 0}') ?? 0,
    );
  }
}

class AnnouncementApiService {
  static const String baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: ApiConfig.timeoutSeconds);

  static Future<AnnouncementData?> fetchLatestAnnouncement() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/v1/notice/list').replace(queryParameters: {'page': '1', 'limit': '10'}))
          .timeout(_timeout);
      if (res.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if ((json['code'] ?? 0) != 1) return null;
      final list = (json['list'] as List? ?? []).whereType<Map>().map((e) => AnnouncementData.fromJson(Map<String, dynamic>.from(e))).toList();
      if (list.isEmpty) return null;
      // 优先弹窗公告（is_force），否则取第一条
      final force = list.where((e) => e.isForce == 1).toList();
      return force.isNotEmpty ? force.first : list.first;
    } catch (_) {
      return null;
    }
  }
}

class AnnouncementDialog extends StatelessWidget {
  final AnnouncementData data;
  const AnnouncementDialog({super.key, required this.data});

  static Future<void> show(BuildContext context, AnnouncementData data) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withOpacity(0.78),
      builder: (_) => AnnouncementDialog(data: data),
    );
  }

  Future<void> _copyUrl(BuildContext context) async {
    final url = data.link.trim();
    if (url.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) CenterToast.show(context, '已复制官网地址');
  }

  @override
  Widget build(BuildContext context) {
    final hasLink = data.link.trim().isNotEmpty;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    data.title.isNotEmpty ? data.title : '重要公告',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF1A1A1A)),
                  ),
                ),
                const SizedBox(width: 8),
                const Text('栗子漫画', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF999999))),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 260),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(color: const Color(0xFFFFF8E0), borderRadius: BorderRadius.circular(10)),
              child: SingleChildScrollView(
                child: Text(
                  data.content.isNotEmpty ? data.content : '暂无公告内容',
                  style: const TextStyle(fontSize: 15, color: Color(0xFF333333), height: 1.55),
                ),
              ),
            ),
            if (hasLink) ...[
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () => _copyUrl(context),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  height: 46,
                  padding: const EdgeInsets.only(left: 14, right: 6),
                  decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          data.link.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: Color(0xFF222222)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => _copyUrl(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                          child: const Text('复制', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF222222))),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text('点击可复制官网地址，请在浏览器中打开下载', style: TextStyle(fontSize: 12.5, color: Color(0xFF999999))),
            ],
            const SizedBox(height: 18),
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: double.infinity,
                height: 48,
                decoration: BoxDecoration(color: const Color(0xFFF5CE55), borderRadius: BorderRadius.circular(10)),
                alignment: Alignment.center,
                child: const Text('我知道了', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF1A1A1A))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
