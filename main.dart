import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import 'models.dart';
import 'notify.dart';
import 'store.dart';
import 'telegram.dart';

final store = Store();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.init();
  try {
    await Notify.init();
  } catch (_) {}
  TelegramSync.run(store).catchError((_) => '');
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
        title: 'لغت',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo /*, fontFamily: 'Vazirmatn'*/),
        builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int i = 0;
  @override
  Widget build(BuildContext c) => Scaffold(
        body: SafeArea(child: [const LessonsTab(), const ReviewTab(), const ProgressTab()][i]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: i,
          onDestinationSelected: (v) => setState(() => i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.menu_book), label: 'درس‌ها'),
            NavigationDestination(icon: Icon(Icons.replay), label: 'مرور'),
            NavigationDestination(icon: Icon(Icons.insights), label: 'پیشرفت'),
          ],
        ),
      );
}

// ---------------- درس‌ها + جستجو + فیلتر سطح + دانلود آفلاین ----------------
class LessonsTab extends StatefulWidget {
  const LessonsTab({super.key});
  @override
  State<LessonsTab> createState() => _LessonsTabState();
}

class _LessonsTabState extends State<LessonsTab> {
  String q = '', level = 'همه';
  @override
  Widget build(BuildContext c) => ListenableBuilder(
        listenable: store,
        builder: (c, _) {
          final levels = ['همه', ...{...store.lessons.map((l) => l.level)}];
          final hits = q.isEmpty
              ? <Word>[]
              : store.allWords.where((w) => w.word.toLowerCase().contains(q.toLowerCase()) || w.meaning.contains(q)).toList();
          final ls = store.lessons.where((l) => level == 'همه' || l.level == level).toList();
          return Column(children: [
            const SyncBar(),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'جستجوی لغت یا معنی', border: OutlineInputBorder()),
                onChanged: (v) => setState(() => q = v.trim()),
              ),
            ),
            Wrap(spacing: 8, children: [
              for (final l in levels) ChoiceChip(label: Text(l), selected: level == l, onSelected: (_) => setState(() => level = l)),
            ]),
            Expanded(
              child: q.isNotEmpty
                  ? ListView(children: [
                      for (final w in hits)
                        ListTile(title: Text(w.word), subtitle: Text(w.meaning), onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(), body: SingleChildScrollView(child: WordCard(w))))))
                    ])
                  : ListView(children: [for (final l in ls) LessonTile(l)]),
            ),
          ]);
        },
      );
}

class LessonTile extends StatelessWidget {
  final Lesson l;
  const LessonTile(this.l, {super.key});
  @override
  Widget build(BuildContext c) => ListTile(
        title: Text(l.title),
        subtitle: Text('${l.words.length} لغت · ${l.level}'),
        onTap: () => Navigator.push(
          c,
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: Text(l.title)),
              body: ListView(children: [
                for (final w in l.words)
                  ListTile(
                    title: Text(w.word),
                    subtitle: Text(w.meaning),
                    onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(), body: SingleChildScrollView(child: WordCard(w))))),
                  ),
              ]),
            ),
          ),
        ),
      );
}

// ---------------- کارت لغت (عکس، صوت، ویدیو) ----------------
class WordCard extends StatefulWidget {
  final Word w;
  const WordCard(this.w, {super.key});
  @override
  State<WordCard> createState() => _WordCardState();
}

class _WordCardState extends State<WordCard> {
  final audio = AudioPlayer();
  VideoPlayerController? vc;
  @override
  void initState() {
    super.initState();
    final a = store.path(widget.w.audio);
    if (a != null && File(a).existsSync()) audio.setFilePath(a);
  }

  @override
  void dispose() {
    audio.dispose();
    vc?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final w = widget.w;
    final img = store.path(w.image);
    final vid = store.path(w.video);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (img != null && File(img).existsSync()) Center(child: Image.file(File(img), height: 200)),
        Row(children: [
          Text(w.word, style: Theme.of(c).textTheme.headlineMedium),
          const SizedBox(width: 8),
          Text(w.phonetic, textDirection: TextDirection.ltr),
          IconButton(icon: const Icon(Icons.volume_up), onPressed: () { audio.seek(Duration.zero); audio.play(); }),
        ]),
        Text('${w.pos} · تلفظ: ${w.pron}'),
        const SizedBox(height: 8),
        Text(w.meaning, style: Theme.of(c).textTheme.titleLarge),
        if (w.mnemonic.isNotEmpty) Text(w.mnemonic),
        if (w.synonym.isNotEmpty) Text('مترادف: ${w.synonym}'),
        const SizedBox(height: 8),
        Text(w.exEn, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(w.exFa),
        if (vid != null && File(vid).existsSync()) ...[
          const SizedBox(height: 8),
          if (vc == null)
            OutlinedButton.icon(
              icon: const Icon(Icons.play_circle),
              label: const Text('پخش ویدیو'),
              onPressed: () async {
                vc = VideoPlayerController.file(File(vid));
                await vc!.initialize();
                setState(() {});
                vc!.play();
              },
            )
          else
            GestureDetector(
              onTap: () => setState(() => vc!.value.isPlaying ? vc!.pause() : vc!.play()),
              child: AspectRatio(aspectRatio: vc!.value.aspectRatio, child: VideoPlayer(vc!)),
            ),
        ],
      ]),
    );
  }
}

// ---------------- مرور (تکرار فاصله‌دار) + آزمون ----------------
class ReviewTab extends StatelessWidget {
  const ReviewTab({super.key});
  @override
  Widget build(BuildContext c) => ListenableBuilder(
        listenable: store,
        builder: (c, _) {
          final n = store.dueWords().length;
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$n لغت برای مرور امروز', style: Theme.of(c).textTheme.titleLarge),
              const SizedBox(height: 16),
              FilledButton(onPressed: n == 0 ? null : () => Navigator.push(c, MaterialPageRoute(builder: (_) => ReviewPage(store.dueWords()))), child: const Text('شروع مرور')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: store.allWords.length < 4 ? null : () => Navigator.push(c, MaterialPageRoute(builder: (_) => const QuizPage())), child: const Text('آزمون چهارگزینه‌ای')),
              if (store.allWords.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('اول از تب «درس‌ها» لغت‌ها را از تلگرام همگام‌سازی کنید')),
            ]),
          );
        },
      );
}

class ReviewPage extends StatefulWidget {
  final List<Word> queue;
  const ReviewPage(this.queue, {super.key});
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  int i = 0;
  bool shown = false;
  @override
  Widget build(BuildContext c) {
    if (i >= widget.queue.length) return Scaffold(appBar: AppBar(), body: const Center(child: Text('آفرین! مرور امروز تمام شد 🎉')));
    final w = widget.queue[i];
    return Scaffold(
      appBar: AppBar(title: Text('${i + 1} / ${widget.queue.length}')),
      body: Column(children: [
        Expanded(
          child: shown
              ? SingleChildScrollView(child: WordCard(w, key: ValueKey(w.id)))
              : Center(child: Text(w.word, style: Theme.of(c).textTheme.displayMedium)),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: shown
              ? Row(children: [
                  for (final (label, q) in [('دوباره', 1), ('سخت', 3), ('خوب', 4), ('آسان', 5)])
                    Expanded(child: Padding(padding: const EdgeInsets.all(4), child: FilledButton.tonal(onPressed: () async { await store.rate(w, q); setState(() { i++; shown = false; }); }, child: Text(label))))
                ])
              : SizedBox(width: double.infinity, child: FilledButton(onPressed: () => setState(() => shown = true), child: const Text('نمایش پاسخ'))),
        ),
      ]),
    );
  }
}

class QuizPage extends StatefulWidget {
  const QuizPage({super.key});
  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  final rnd = Random();
  late List<Word> qs;
  int i = 0, score = 0;
  String? picked;
  late List<String> opts;
  @override
  void initState() {
    super.initState();
    qs = (store.allWords..shuffle()).take(10).toList();
    _opts();
  }

  void _opts() {
    if (i >= qs.length) return;
    final others = (store.allWords.where((x) => x.id != qs[i].id).toList()..shuffle()).take(3).map((x) => x.meaning);
    opts = [qs[i].meaning, ...others]..shuffle();
  }

  @override
  Widget build(BuildContext c) {
    if (i >= qs.length) return Scaffold(appBar: AppBar(), body: Center(child: Text('نتیجه: $score از ${qs.length}', style: Theme.of(c).textTheme.headlineMedium)));
    final w = qs[i];
    return Scaffold(
      appBar: AppBar(title: Text('${i + 1} / ${qs.length}')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Text(w.word, style: Theme.of(c).textTheme.displaySmall),
          const SizedBox(height: 24),
          for (final o in opts)
            Card(
              color: picked == null ? null : o == w.meaning ? Colors.green.shade100 : o == picked ? Colors.red.shade100 : null,
              child: ListTile(
                title: Text(o),
                onTap: picked != null ? null : () async {
                  setState(() => picked = o);
                  final ok = o == w.meaning;
                  if (ok) score++;
                  await store.rate(w, ok ? 4 : 1);
                  await Future.delayed(const Duration(milliseconds: 900));
                  if (mounted) setState(() { i++; picked = null; _opts(); });
                },
              ),
            ),
        ]),
      ),
    );
  }
}

// ---------------- پیشرفت و استریک ----------------
class ProgressTab extends StatelessWidget {
  const ProgressTab({super.key});
  @override
  Widget build(BuildContext c) => ListenableBuilder(
        listenable: store,
        builder: (c, _) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('🔥 ${store.streak} روز پیاپی', style: Theme.of(c).textTheme.headlineMedium),
            const SizedBox(height: 16),
            Text('لغت‌های یادگرفته‌شده: ${store.learned}'),
            Text('در حال یادگیری: ${store.cards.length - store.learned}'),
            Text('کل لغت‌های دانلودشده: ${store.allWords.length}'),
          ]),
        ),
      );
}

// ---------------- همگام‌سازی با تلگرام و تنظیمات توکن ----------------
class SyncBar extends StatefulWidget {
  const SyncBar({super.key});
  @override
  State<SyncBar> createState() => _SyncBarState();
}

class _SyncBarState extends State<SyncBar> {
  bool busy = false;

  Future<void> sync() async {
    setState(() => busy = true);
    String msg;
    try {
      msg = await TelegramSync.run(store);
    } catch (e) {
      msg = '$e';
    }
    if (!mounted) return;
    setState(() => busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> settings() async {
    final ctl = TextEditingController(text: store.prefs.getString('tg_token') ?? '');
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('توکن ربات تلگرام'),
        content: TextField(controller: ctl, textDirection: TextDirection.ltr, decoration: const InputDecoration(hintText: '123456:ABC-DEF...')),
        actions: [
          TextButton(
            onPressed: () async {
              await store.prefs.setString('tg_token', ctl.text.trim());
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    if (mounted) sync();
  }

  @override
  Widget build(BuildContext c) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(children: [
          const Expanded(child: Text('لغت‌ها', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          busy
              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
              : IconButton(icon: const Icon(Icons.sync), onPressed: sync),
          IconButton(icon: const Icon(Icons.settings), onPressed: settings),
        ]),
      );
}
