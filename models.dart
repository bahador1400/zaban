import 'dart:convert';
import 'dart:math';

class Word {
  final String id, word, phonetic, pos, pron, meaning, mnemonic, synonym, exEn, exFa, level;
  final String? image, audio, video;
  Word.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        word = j['word'],
        phonetic = j['phonetic'] ?? '',
        pos = j['pos'] ?? '',
        pron = j['pronunciation_fa'] ?? '',
        meaning = j['meaning_fa'] ?? '',
        mnemonic = j['mnemonic_fa'] ?? '',
        synonym = j['synonym'] ?? '',
        exEn = j['example']?['en'] ?? '',
        exFa = j['example']?['fa'] ?? '',
        level = j['level'] ?? 'A1',
        image = j['media']?['image'],
        audio = j['media']?['audio'],
        video = j['media']?['video'];
}

class Lesson {
  final String id, title, level;
  final List<Word> words;
  Lesson({required this.id, required this.title, required this.level, required this.words});
}

/// تکرار فاصله‌دار — الگوریتم SM-2
class SrsCard {
  double ease = 2.5;
  int interval = 0, reps = 0;
  DateTime due = DateTime.now();
  SrsCard();
  SrsCard.fromJson(Map j)
      : ease = (j['e'] as num).toDouble(),
        interval = j['i'],
        reps = j['r'],
        due = DateTime.parse(j['d']);
  Map toJson() => {'e': ease, 'i': interval, 'r': reps, 'd': due.toIso8601String()};

  /// q: 1=دوباره 3=سخت 4=خوب 5=آسان
  void review(int q) {
    if (q < 3) {
      reps = 0;
      interval = 1;
    } else {
      reps++;
      interval = reps == 1 ? 1 : reps == 2 ? 6 : (interval * ease).round();
    }
    ease = max(1.3, ease + 0.1 - (5 - q) * (0.08 + (5 - q) * 0.02));
    due = DateTime.now().add(Duration(days: interval));
  }
}
