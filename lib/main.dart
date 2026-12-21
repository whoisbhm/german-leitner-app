import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const GermanLeitnerApp());
}

class GermanLeitnerApp extends StatelessWidget {
  const GermanLeitnerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'لایتنر آلمانی A1–A2',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1565C0),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        cardTheme: CardThemeData(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

Color artikelColor(String artikel) {
  switch (artikel.toLowerCase()) {
    case 'der':
      return const Color(0xFF1565C0); // آبی
    case 'die':
      return const Color(0xFFC62828); // قرمز
    case 'das':
      return const Color(0xFF2E7D32); // سبز
    default:
      return const Color(0xFF455A64);
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<dynamic> verbs = [];
  List<dynamic> nouns = [];
  Map<String, int> boxes = {};
  Map<String, int> lastReviewedMs = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final jsonStr = await rootBundle.loadString('assets/data/vocab.json');
    final data = jsonDecode(jsonStr);
    final prefs = await SharedPreferences.getInstance();

    final savedBoxes = prefs.getString('leitner_boxes');
    final savedTimes = prefs.getString('leitner_times');

    Map<String, int> parsedBoxes = {};
    Map<String, int> parsedTimes = {};

    if (savedBoxes != null) {
      final raw = jsonDecode(savedBoxes) as Map<String, dynamic>;
      raw.forEach((k, v) => parsedBoxes[k] = (v as num).toInt());
    }
    if (savedTimes != null) {
      final raw = jsonDecode(savedTimes) as Map<String, dynamic>;
      raw.forEach((k, v) => parsedTimes[k] = (v as num).toInt());
    }

    setState(() {
      verbs = data['verbs'] ?? [];
      nouns = data['nouns'] ?? [];
      boxes = parsedBoxes;
      lastReviewedMs = parsedTimes;
      loading = false;
    });
  }

  Future<void> _updateBox(String id, bool knewIt) async {
    final current = boxes[id] ?? 1;
    final next = knewIt ? (current < 5 ? current + 1 : 5) : 1;
    final now = DateTime.now().millisecondsSinceEpoch;

    setState(() {
      boxes[id] = next;
      lastReviewedMs[id] = now;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('leitner_boxes', jsonEncode(boxes));
    await prefs.setString('leitner_times', jsonEncode(lastReviewedMs));
  }

  bool _isDue(String id) {
    final box = boxes[id] ?? 1;
    final last = lastReviewedMs[id];
    if (last == null) return true;
    const intervalsHours = {1: 0, 2: 24, 3: 72, 4: 168, 5: 336};
    final neededMs = (intervalsHours[box] ?? 0) * 3600 * 1000;
    return (DateTime.now().millisecondsSinceEpoch - last) >= neededMs;
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final dueVerbs = verbs.where((e) => _isDue(e['id'] as String)).length;
    final dueNouns = nouns.where((e) => _isDue(e['id'] as String)).length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('لایتنر آلمانی A1–A2', style: TextStyle(fontWeight: FontWeight.bold)),
          centerTitle: true,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // هدر خوش‌آمد و آمار سریع
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1565C0), Color(0xFF42A5F5)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'مرور روزانه جعبه لایتنر',
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'آماده مرور: $dueVerbs فعل  •  $dueNouns کلمه',
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            _SectionCard(
              title: 'افعال (Verben)',
              subtitle: '${verbs.length} فعل • Partizip II + ۲ مثال + کوییز',
              badge: '$dueVerbs آماده مرور',
              icon: Icons.bolt_rounded,
              color: const Color(0xFF1565C0),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CategoryScreen(
                    title: 'دسته‌بندی افعال',
                    items: verbs,
                    isVerb: true,
                    boxes: boxes,
                    lastReviewedMs: lastReviewedMs,
                    onUpdateBox: _updateBox,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),

            _SectionCard(
              title: 'کلمات و اسامی (Nomen)',
              subtitle: '${nouns.length} کلمه • آرتیکل، جمع، کوییز و تصویر',
              badge: '$dueNouns آماده مرور',
              icon: Icons.menu_book_rounded,
              color: const Color(0xFF2E7D32),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CategoryScreen(
                    title: 'دسته‌بندی کلمات',
                    items: nouns,
                    isVerb: false,
                    boxes: boxes,
                    lastReviewedMs: lastReviewedMs,
                    onUpdateBox: _updateBox,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            const Text(
              'بخش تمرین و آزمون (Quiz)',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _QuizShortcutCard(
                    title: 'آزمون آرتیکل',
                    subtitle: 'der / die / das',
                    icon: Icons.palette_outlined,
                    color: const Color(0xFFC62828),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => QuizScreen(
                          title: 'آزمون انتخاب آرتیکل',
                          items: nouns,
                          mode: QuizMode.nounArtikel,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuizShortcutCard(
                    title: 'آزمون جمع',
                    subtitle: 'Plural Form',
                    icon: Icons.format_list_numbered_rounded,
                    color: const Color(0xFF6A1B9A),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => QuizScreen(
                          title: 'آزمون شکل جمع اسامی',
                          items: nouns.where((e) => (e['plural'] as String? ?? '').isNotEmpty).toList(),
                          mode: QuizMode.nounPlural,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _QuizShortcutCard(
                    title: 'معنی فعل',
                    subtitle: 'آلمانی ← فارسی',
                    icon: Icons.translate_rounded,
                    color: const Color(0xFF00838F),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => QuizScreen(
                          title: 'آزمون ترجمه افعال',
                          items: verbs,
                          mode: QuizMode.verbDeToFa,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuizShortcutCard(
                    title: 'انتخاب فعل',
                    subtitle: 'فارسی ← آلمانی',
                    icon: Icons.quiz_outlined,
                    color: const Color(0xFFEF6C00),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => QuizScreen(
                          title: 'پیدا کردن فعل درست',
                          items: verbs,
                          mode: QuizMode.verbFaToDe,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String badge;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: color.withOpacity(0.12),
                child: Icon(icon, color: color, size: 30),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(badge, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 18, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuizShortcutCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuizShortcutCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              CircleAvatar(
                backgroundColor: color.withOpacity(0.12),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 10),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 4),
              Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ],
          ),
        ),
      ),
    );
  }
}

class CategoryScreen extends StatelessWidget {
  final String title;
  final List<dynamic> items;
  final bool isVerb;
  final Map<String, int> boxes;
  final Map<String, int> lastReviewedMs;
  final Future<void> Function(String id, bool knewIt) onUpdateBox;

  const CategoryScreen({
    super.key,
    required this.title,
    required this.items,
    required this.isVerb,
    required this.boxes,
    required this.lastReviewedMs,
    required this.onUpdateBox,
  });

  bool _isDue(String id) {
    final box = boxes[id] ?? 1;
    final last = lastReviewedMs[id];
    if (last == null) return true;
    const intervalsHours = {1: 0, 2: 24, 3: 72, 4: 168, 5: 336};
    final neededMs = (intervalsHours[box] ?? 0) * 3600 * 1000;
    return (DateTime.now().millisecondsSinceEpoch - last) >= neededMs;
  }

  @override
  Widget build(BuildContext context) {
    final categories = items.map((e) => e['category'] as String).toSet().toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.08,
          ),
          itemCount: categories.length,
          itemBuilder: (context, index) {
            final cat = categories[index];
            final catItems = items.where((e) => e['category'] == cat).toList();
            final dueCount = catItems.where((e) => _isDue(e['id'] as String)).length;

            return Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FlashcardScreen(
                      category: cat,
                      items: catItems,
                      isVerb: isVerb,
                      boxes: boxes,
                      lastReviewedMs: lastReviewedMs,
                      onUpdateBox: onUpdateBox,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(cat, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text('${catItems.length} کارت', style: const TextStyle(color: Colors.grey)),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (dueCount == 0 ? Colors.green : Colors.orange).withOpacity(0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          dueCount == 0 ? 'همه مرور شده‌اند' : '$dueCount آماده مرور',
                          style: TextStyle(
                            fontSize: 12,
                            color: dueCount == 0 ? Colors.green.shade800 : Colors.orange.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class FlashcardScreen extends StatefulWidget {
  final String category;
  final List<dynamic> items;
  final bool isVerb;
  final Map<String, int> boxes;
  final Map<String, int> lastReviewedMs;
  final Future<void> Function(String id, bool knewIt) onUpdateBox;

  const FlashcardScreen({
    super.key,
    required this.category,
    required this.items,
    required this.isVerb,
    required this.boxes,
    required this.lastReviewedMs,
    required this.onUpdateBox,
  });

  @override
  State<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<FlashcardScreen> {
  int? selectedBoxFilter;
  int index = 0;
  bool showBack = false;
  bool reviewAllMode = false;

  bool _isDue(String id) {
    final box = widget.boxes[id] ?? 1;
    final last = widget.lastReviewedMs[id];
    if (last == null) return true;
    const intervalsHours = {1: 0, 2: 24, 3: 72, 4: 168, 5: 336};
    final neededMs = (intervalsHours[box] ?? 0) * 3600 * 1000;
    return (DateTime.now().millisecondsSinceEpoch - last) >= neededMs;
  }

  List<dynamic> get _activeQueue {
    if (selectedBoxFilter != null) {
      return widget.items.where((e) => (widget.boxes[e['id']] ?? 1) == selectedBoxFilter).toList();
    }
    if (reviewAllMode) return widget.items;
    return widget.items.where((e) => _isDue(e['id'] as String)).toList();
  }

  void _answer(bool knewIt, List<dynamic> queue) async {
    final item = queue[index % queue.length];
    await widget.onUpdateBox(item['id'] as String, knewIt);
    setState(() {
      showBack = false;
      index = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final queue = _activeQueue;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.category)),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('آماده مرور'),
                      selected: selectedBoxFilter == null && !reviewAllMode,
                      onSelected: (_) => setState(() {
                        selectedBoxFilter = null;
                        reviewAllMode = false;
                        index = 0;
                        showBack = false;
                      }),
                    ),
                    const SizedBox(width: 8),
                    for (int b = 1; b <= 5; b++)
                      if (widget.items.any((e) => (widget.boxes[e['id']] ?? 1) == b))
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text('جعبه $b (${widget.items.where((e) => (widget.boxes[e['id']] ?? 1) == b).length})'),
                            selected: selectedBoxFilter == b,
                            onSelected: (_) => setState(() {
                              selectedBoxFilter = b;
                              reviewAllMode = false;
                              index = 0;
                              showBack = false;
                            }),
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (queue.isEmpty)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle_outline, size: 64, color: Colors.green),
                        const SizedBox(height: 12),
                        const Text('همه کارت‌های این بخش مرور شده‌اند!', style: TextStyle(fontSize: 16)),
                        const SizedBox(height: 14),
                        ElevatedButton(
                          onPressed: () => setState(() {
                            selectedBoxFilter = null;
                            reviewAllMode = true;
                            index = 0;
                            showBack = false;
                          }),
                          child: const Text('مرور اجباری همه کارت‌ها'),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                Text(
                  'کارت ${(index % queue.length) + 1} از ${queue.length}  •  جعبه ${widget.boxes[queue[index % queue.length]['id']] ?? 1}',
                  style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => showBack = !showBack),
                    child: Card(
                      elevation: 4,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        child: showBack
                            ? _buildBack(queue[index % queue.length])
                            : _buildFront(queue[index % queue.length]),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (!showBack)
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () => setState(() => showBack = true),
                      child: const Text('نمایش ترجمه و پاسخ', style: TextStyle(fontSize: 16)),
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _answer(false, queue),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            minimumSize: const Size.fromHeight(50),
                          ),
                          child: const Text('بلد نبودم (جعبه ۱)'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _answer(true, queue),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(50),
                          ),
                          child: const Text('بلد بودم (جعبه بعد)'),
                        ),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVisual(dynamic item) {
    final imgUrl = (item['image_url'] as String? ?? '').trim();
    final emoji = (item['emoji'] as String? ?? '').trim();
    if (imgUrl.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.network(
            imgUrl,
            height: 125,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _emojiBox(emoji),
          ),
        ),
      );
    }
    return _emojiBox(emoji);
  }

  Widget _emojiBox(String emoji) {
    return Container(
      height: 105,
      width: 130,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(
        child: Text(
          emoji.isNotEmpty ? emoji : (widget.isVerb ? '⚡' : '📘'),
          style: const TextStyle(fontSize: 52),
        ),
      ),
    );
  }

  Widget _buildFront(dynamic item) {
    final artikel = widget.isVerb ? '' : (item['artikel'] as String? ?? '');
    final color = widget.isVerb ? const Color(0xFF1565C0) : artikelColor(artikel);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildVisual(item),
        if (!widget.isVerb && artikel.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              artikel,
              style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        Text(
          widget.isVerb ? item['infinitive'] : item['word'],
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: color),
        ),
        if (!widget.isVerb && (item['plural'] as String? ?? '').isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Pl: ${item['plural']}', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 18, color: Colors.grey)),
        ],
        const SizedBox(height: 22),
        const Text('برای دیدن پاسخ روی کارت بزنید', style: TextStyle(color: Colors.grey)),
      ],
    );
  }

  Widget _buildBack(dynamic item) {
    final examples = (item['examples'] as List<dynamic>? ?? []);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item['meaning_fa'],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF1565C0)),
          ),
          if (widget.isVerb) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.blue.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
              child: Text(
                'Partizip II: ${item['partizip2']}',
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            if (examples.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('مثال‌ها:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              for (final ex in examples)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(ex['de'], textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 4),
                      Text(ex['fa'], style: const TextStyle(fontSize: 14, color: Colors.black87)),
                    ],
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

enum QuizMode { nounArtikel, nounPlural, verbDeToFa, verbFaToDe }

class QuizScreen extends StatefulWidget {
  final String title;
  final List<dynamic> items;
  final QuizMode mode;

  const QuizScreen({
    super.key,
    required this.title,
    required this.items,
    required this.mode,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final _random = Random();
  late List<dynamic> questions;
  int current = 0;
  int score = 0;
  String? selectedOption;
  late List<String> options;
  late String correctAnswer;

  @override
  void initState() {
    super.initState();
    questions = List<dynamic>.from(widget.items)..shuffle(_random);
    if (questions.length > 15) {
      questions = questions.take(15).toList();
    }
    _prepareQuestion();
  }

  void _prepareQuestion() {
    if (questions.isEmpty || current >= questions.length) return;
    final item = questions[current];

    if (widget.mode == QuizMode.nounArtikel) {
      correctAnswer = item['artikel'] as String;
      options = ['der', 'die', 'das'];
    } else if (widget.mode == QuizMode.nounPlural) {
      correctAnswer = item['plural'] as String;
      final pool = widget.items
          .map((e) => e['plural'] as String)
          .where((p) => p.isNotEmpty && p != correctAnswer)
          .toSet()
          .toList()
        ..shuffle(_random);
      options = [correctAnswer, ...pool.take(3)]..shuffle(_random);
    } else if (widget.mode == QuizMode.verbDeToFa) {
      correctAnswer = item['meaning_fa'] as String;
      final pool = widget.items
          .map((e) => e['meaning_fa'] as String)
          .where((m) => m != correctAnswer)
          .toSet()
          .toList()
        ..shuffle(_random);
      options = [correctAnswer, ...pool.take(3)]..shuffle(_random);
    } else {
      correctAnswer = item['infinitive'] as String;
      final pool = widget.items
          .map((e) => e['infinitive'] as String)
          .where((v) => v != correctAnswer)
          .toSet()
          .toList()
        ..shuffle(_random);
      options = [correctAnswer, ...pool.take(3)]..shuffle(_random);
    }
  }

  void _pick(String opt) {
    if (selectedOption != null) return;
    setState(() {
      selectedOption = opt;
      if (opt == correctAnswer) score++;
    });
  }

  void _next() {
    setState(() {
      current++;
      selectedOption = null;
      _prepareQuestion();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (questions.isEmpty) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: Text(widget.title)),
          body: const Center(child: Text('داده کافی برای این آزمون وجود ندارد.')),
        ),
      );
    }

    if (current >= questions.length) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: Text(widget.title)),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.emoji_events_rounded, size: 72, color: Colors.amber),
                const SizedBox(height: 16),
                Text('امتیاز شما: $score از ${questions.length}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('بازگشت به صفحه اصلی'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final item = questions[current];
    final questionText = (widget.mode == QuizMode.nounArtikel || widget.mode == QuizMode.nounPlural)
        ? (item['word'] as String)
        : (widget.mode == QuizMode.verbDeToFa ? item['infinitive'] as String : item['meaning_fa'] as String);
    final isGermanPrompt = widget.mode != QuizMode.verbFaToDe;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text('${widget.title} (${current + 1}/${questions.length})')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LinearProgressIndicator(value: (current + 1) / questions.length),
              const SizedBox(height: 24),
              Card(
                elevation: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
                  child: Column(
                    children: [
                      Text(
                        item['emoji'] as String? ?? (widget.mode == QuizMode.verbDeToFa || widget.mode == QuizMode.verbFaToDe ? '⚡' : '📘'),
                        style: const TextStyle(fontSize: 44),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        questionText,
                        textDirection: isGermanPrompt ? TextDirection.ltr : TextDirection.rtl,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              for (final opt in options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ElevatedButton(
                    onPressed: () => _pick(opt),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: selectedOption == null
                          ? null
                          : (opt == correctAnswer
                              ? Colors.green
                              : (opt == selectedOption ? Colors.red : null)),
                      foregroundColor: selectedOption != null && (opt == correctAnswer || opt == selectedOption)
                          ? Colors.white
                          : null,
                    ),
                    child: Text(
                      opt,
                      textDirection: widget.mode == QuizMode.verbDeToFa ? TextDirection.rtl : TextDirection.ltr,
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
              const Spacer(),
              if (selectedOption != null)
                ElevatedButton(
                  onPressed: _next,
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  child: const Text('سوال بعدی'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
