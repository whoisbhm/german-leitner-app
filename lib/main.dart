import 'dart:convert';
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
      title: 'لایتنر آلمانی',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E56A0)),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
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
  Map<String, int> boxes = {}; // id -> box (1..5)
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
    Map<String, int> parsedBoxes = {};
    if (savedBoxes != null) {
      final raw = jsonDecode(savedBoxes) as Map<String, dynamic>;
      raw.forEach((k, v) => parsedBoxes[k] = v as int);
    }

    setState(() {
      verbs = data['verbs'] ?? [];
      nouns = data['nouns'] ?? [];
      boxes = parsedBoxes;
      loading = false;
    });
  }

  Future<void> _updateBox(String id, bool knewIt) async {
    final current = boxes[id] ?? 1;
    final next = knewIt ? (current < 5 ? current + 1 : 5) : 1;
    setState(() => boxes[id] = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('leitner_boxes', jsonEncode(boxes));
  }

  void _openSection(String title, List<dynamic> items, bool isVerb) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryScreen(
          title: title,
          items: items,
          isVerb: isVerb,
          boxes: boxes,
          onUpdateBox: _updateBox,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('جعبه لایتنر آلمانی (A1–A2)')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _SectionCard(
                title: 'افعال (Verben)',
                subtitle: '${verbs.length} فعل • همراه با Partizip II و ۲ مثال',
                icon: Icons.bolt,
                color: const Color(0xFF1E56A0),
                onTap: () => _openSection('دسته‌بندی افعال', verbs, true),
              ),
              const SizedBox(height: 16),
              _SectionCard(
                title: 'کلمات و اسامی (Nomen)',
                subtitle: '${nouns.length} کلمه • با آرتیکل، جمع و جایگاه عکس',
                icon: Icons.menu_book,
                color: const Color(0xFF2E7D32),
                onTap: () => _openSection('دسته‌بندی کلمات', nouns, false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      child: ListTile(
        contentPadding: const EdgeInsets.all(20),
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.15),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(subtitle),
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 18),
        onTap: onTap,
      ),
    );
  }
}

class CategoryScreen extends StatelessWidget {
  final String title;
  final List<dynamic> items;
  final bool isVerb;
  final Map<String, int> boxes;
  final Future<void> Function(String id, bool knewIt) onUpdateBox;

  const CategoryScreen({
    super.key,
    required this.title,
    required this.items,
    required this.isVerb,
    required this.boxes,
    required this.onUpdateBox,
  });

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
            childAspectRatio: 1.2,
          ),
          itemCount: categories.length,
          itemBuilder: (context, index) {
            final cat = categories[index];
            final catItems = items.where((e) => e['category'] == cat).toList();
            return Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FlashcardScreen(
                        category: cat,
                        items: catItems,
                        isVerb: isVerb,
                        boxes: boxes,
                        onUpdateBox: onUpdateBox,
                      ),
                    ),
                  );
                },
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(cat, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text('${catItems.length} کارت'),
                  ],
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
  final Future<void> Function(String id, bool knewIt) onUpdateBox;

  const FlashcardScreen({
    super.key,
    required this.category,
    required this.items,
    required this.isVerb,
    required this.boxes,
    required this.onUpdateBox,
  });

  @override
  State<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<FlashcardScreen> {
  int index = 0;
  bool showBack = false;

  void _answer(bool knewIt) async {
    final item = widget.items[index];
    await widget.onUpdateBox(item['id'], knewIt);
    setState(() {
      showBack = false;
      index = (index + 1) % widget.items.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items[index];
    final boxNum = widget.boxes[item['id']] ?? 1;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text('${widget.category}  •  جعبه $boxNum از ۵')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => showBack = !showBack),
                  child: Card(
                    elevation: 4,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      child: showBack ? _buildBack(item) : _buildFront(item),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!showBack)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => setState(() => showBack = true),
                    child: const Text('نمایش ترجمه و پاسخ'),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _answer(false),
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                        child: const Text('بلد نبودم (جعبه ۱)'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _answer(true),
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                        child: const Text('بلد بودم (جعبه بعد)'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFront(dynamic item) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (!widget.isVerb && (item['image_url'] as String? ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Image.network(item['image_url'], height: 140, fit: BoxFit.contain),
          ),
        Text(
          widget.isVerb ? item['infinitive'] : '${item['artikel']} ${item['word']}',
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
        ),
        if (!widget.isVerb) ...[
          const SizedBox(height: 10),
          Text('Pl: ${item['plural']}', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 18, color: Colors.grey)),
        ],
        const SizedBox(height: 24),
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
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF1E56A0)),
          ),
          if (widget.isVerb) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.blue.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
              child: Text(
                'Partizip II: ${item['partizip2']}',
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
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
      ),
    );
  }
}
