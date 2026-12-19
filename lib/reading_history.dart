import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ReadingHistoryItem {
  final String comicId;
  final String title;
  final String cover;
  final String chapterTitle;

  const ReadingHistoryItem({
    required this.comicId,
    required this.title,
    required this.cover,
    required this.chapterTitle,
  });

  Map<String, dynamic> toJson() => {
        'comicId': comicId,
        'title': title,
        'cover': cover,
        'chapterTitle': chapterTitle,
      };

  factory ReadingHistoryItem.fromJson(Map<String, dynamic> json) {
    return ReadingHistoryItem(
      comicId: (json['comicId'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      cover: (json['cover'] ?? '').toString(),
      chapterTitle: (json['chapterTitle'] ?? '').toString(),
    );
  }
}

class ReadingHistoryService {
  static const String _lastReadKey = 'last_read_comic';

  static Future<void> saveLastRead(ReadingHistoryItem item) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastReadKey, jsonEncode(item.toJson()));
  }

  static Future<ReadingHistoryItem?> getLastRead() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastReadKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final item = ReadingHistoryItem.fromJson(json);
      if (item.comicId.isEmpty && item.title.isEmpty) return null;
      return item;
    } catch (_) {
      return null;
    }
  }
}
