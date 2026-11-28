import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'store.dart';

/// خواندن پست‌های کانال تلگرام با Bot API و ساخت لغت‌ها.
///
/// قالب کپشن (روی پست عکس):
///   #1 abandon
///   ph: /əˈbændən/
///   pos: verb
///   fa: رها کردن، ترک کردن
///   pron: اِبَندِن
///   syn: leave behind
///   ex: I abandoned my family.
///   exfa: من خانواده‌ام را ترک کردم.
///   tip: آب و دون به پرنده بدی...
///   level: A1
/// پست صوت و ویدیو فقط کپشن «#1» دارند (یا اسم فایل با شماره شروع شود: "1 Abandon.mp3").
class TelegramSync {
  static const _host = 'https://api.telegram.org';
  static bool _running = false;
  static const _keys = {
    'ph': 'phonetic', 'pos': 'pos', 'fa': 'meaning_fa', 'pron': 'pronunciation_fa',
    'syn': 'synonym', 'tip': 'mnemonic_fa', 'level': 'level',
  };

  static Future<String> run(Store s) async {
    final token = s.prefs.getString('tg_token');
    if (token == null || token.isEmpty) throw 'اول توکن ربات را در تنظیمات وارد کنید';
    if (_running) return 'همگام‌سازی در حال انجام است';
    _running = true;
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 90)));
    var offset = s.prefs.getInt('tg_offset') ?? 0;
    var ok = 0, failed = 0;
    try {
      while (true) {
        final r = await dio.get('$_host/bot$token/getUpdates', queryParameters: {
          'offset': offset, 'limit': 100, 'allowed_updates': jsonEncode(['channel_post']),
        });
        final list = r.data['result'] as List;
        if (list.isEmpty) break;
        for (final u in list) {
          offset = (u['update_id'] as int) + 1;
          final m = u['channel_post'];
          if (m == null) continue;
          try {
            await _handle(dio, token, s, Map<String, dynamic>.from(m));
            ok++;
          } catch (_) {
            failed++;
          }
        }
        await s.saveWords();
        await s.prefs.setInt('tg_offset', offset);
      }
    } on DioException {
      throw 'ارتباط با تلگرام ناموفق بود (توکن، اینترنت یا VPN را بررسی کنید)';
    } finally {
      _running = false;
    }
    if (ok == 0 && failed == 0) return 'پست جدیدی نبود';
    return '$ok پست دریافت شد${failed > 0 ? ' ($failed ناموفق)' : ''}';
  }

  static Future<void> _handle(Dio dio, String token, Store s, Map<String, dynamic> m) async {
    final cap = ((m['caption'] ?? m['text']) ?? '') as String;
    final lines = cap.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final fn = ((m['audio']?['file_name'] ?? m['document']?['file_name']) ?? '') as String;

    String? fileId;
    var kind = '', ext = '';
    if (m['photo'] != null) {
      kind = 'image'; ext = 'jpg'; fileId = (m['photo'] as List).last['file_id'];
    } else if (m['audio'] != null) {
      kind = 'audio'; ext = 'mp3'; fileId = m['audio']['file_id'];
    } else if (m['voice'] != null) {
      kind = 'audio'; ext = 'ogg'; fileId = m['voice']['file_id'];
    } else if (m['video'] != null) {
      kind = 'video'; ext = 'mp4'; fileId = m['video']['file_id'];
    } else if (m['document'] != null) {
      final mt = ((m['document']['mime_type']) ?? '') as String;
      kind = mt.startsWith('image/') ? 'image' : mt.startsWith('audio/') ? 'audio' : mt.startsWith('video/') ? 'video' : '';
      if (kind.isNotEmpty) fileId = m['document']['file_id'];
      ext = fn.contains('.') ? fn.split('.').last : 'bin';
    }
    if (fn.contains('.')) ext = fn.split('.').last;

    final first = lines.isEmpty ? '' : lines.first;
    final num = RegExp(r'(\d+)').firstMatch(first) ?? RegExp(r'(\d+)').firstMatch(fn);
    if (num == null) return;
    final n = int.parse(num.group(1)!);

    final rec = s.raw.putIfAbsent('$n', () => <String, dynamic>{
          'id': 'w$n', 'n': n, 'example': <String, dynamic>{}, 'media': <String, dynamic>{},
        });

    final w = first.replaceFirst(RegExp(r'^[^A-Za-z]*'), '').trim();
    if (w.isNotEmpty && (rec['word'] == null || kind == 'image')) rec['word'] = w;
    for (final l in lines.skip(1)) {
      final i = l.indexOf(':');
      if (i < 1) continue;
      final k = l.substring(0, i).trim().toLowerCase();
      final v = l.substring(i + 1).trim();
      if (_keys.containsKey(k)) {
        rec[_keys[k]!] = v;
      } else if (k == 'ex') {
        rec['example']['en'] = v;
      } else if (k == 'exfa') {
        rec['example']['fa'] = v;
      }
    }

    if (fileId != null) {
      final fi = await dio.get('$_host/bot$token/getFile', queryParameters: {'file_id': fileId});
      final fp = fi.data['result']['file_path'] as String;
      final rel = '$n/$kind.$ext';
      final out = File('${s.dir.path}/media/$rel');
      await out.parent.create(recursive: true);
      await dio.download('$_host/file/bot$token/$fp', out.path);
      rec['media'][kind] = rel;
    }
  }
}
