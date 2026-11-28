import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

const newPerSession = 10;
const wordsPerLesson = 10;

class Store extends ChangeNotifier {
  late SharedPreferences prefs;
  late Directory dir;
  final Map<String, Map<String, dynamic>> raw = {}; // رکورد خام لغت‌ها، کلید = شماره
  List<Lesson> lessons = [];
  final Map<String, SrsCard> cards = {};

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    dir = await getApplicationDocumentsDirectory();
    final c = prefs.getString('cards');
    if (c != null) (jsonDecode(c) as Map).forEach((k, v) => cards[k] = SrsCard.fromJson(v));
    final f = File('${dir.path}/words.json');
    if (f.existsSync()) {
      (jsonDecode(f.readAsStringSync()) as Map).forEach((k, v) => raw[k] = Map<String, dynamic>.from(v));
    }
    _rebuild();
  }

  Future<void> saveWords() async {
    await File('${dir.path}/words.json').writeAsString(jsonEncode(raw));
    _rebuild();
    notifyListeners();
  }

  void _rebuild() {
    final recs = raw.values.where((r) => r['word'] != null).toList()
      ..sort((a, b) => (a['n'] as int).compareTo(b['n'] as int));
    final by = <int, List<Word>>{};
    for (final r in recs) {
      by.putIfAbsent(((r['n'] as int) - 1) ~/ wordsPerLesson, () => []).add(Word.fromJson(r));
    }
    lessons = by.entries
        .map((e) => Lesson(id: '${e.key + 1}', title: 'درس ${e.key + 1}', level: e.value.first.level, words: e.value))
        .toList();
  }

  List<Word> get allWords => lessons.expand((l) => l.words).toList();
  String? path(String? rel) => rel == null ? null : '${dir.path}/media/$rel';

  // ---- مرور و پیشرفت ----
  List<Word> dueWords() {
    final now = DateTime.now();
    final all = allWords;
    final due = all.where((w) => cards[w.id] != null && !cards[w.id]!.due.isAfter(now)).toList();
    final fresh = all.where((w) => cards[w.id] == null).take(newPerSession).toList();
    return [...due, ...fresh];
  }

  int get learned => cards.values.where((c) => c.reps >= 3).length;
  int get streak => prefs.getInt('streak') ?? 0;

  Future<void> rate(Word w, int q) async {
    cards.putIfAbsent(w.id, () => SrsCard()).review(q);
    await prefs.setString('cards', jsonEncode(cards));
    _touchStreak();
    notifyListeners();
  }

  void _touchStreak() {
    String ymd(DateTime d) => '${d.year}-${d.month}-${d.day}';
    final today = ymd(DateTime.now());
    final last = prefs.getString('lastDay');
    if (last == today) return;
    final y = ymd(DateTime.now().subtract(const Duration(days: 1)));
    prefs.setInt('streak', last == y ? streak + 1 : 1);
    prefs.setString('lastDay', today);
  }
}
