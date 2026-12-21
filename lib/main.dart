import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GermanLeitnerApp());
}

const Color kBlue = Color(0xFF2457C5);
const Color kNavy = Color(0xFF172B4D);
const Color kGreen = Color(0xFF23845B);
const Color kOrange = Color(0xFFE58A27);
const Color kRed = Color(0xFFC94B55);
const Color kBackground = Color(0xFFF5F7FB);

class GermanLeitnerApp extends StatelessWidget {
  const GermanLeitnerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: kBlue,
      brightness: Brightness.light,
    );

    return MaterialApp(
      title: 'لایتنر آلمانی A1–A2',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: kBackground,
        fontFamily: null,
        appBarTheme: const AppBarTheme(
          backgroundColor: kBackground,
          foregroundColor: kNavy,
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            color: kNavy,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: Colors.black.withOpacity(0.045)),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            minimumSize: const Size(0, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        chipTheme: ChipThemeData(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

Color artikelColor(String artikel) {
  switch (artikel.toLowerCase()) {
    case 'der':
      return const Color(0xFF2875D0);
    case 'die':
      return const Color(0xFFD64C59);
    case 'das':
      return const Color(0xFF26966A);
    default:
      return const Color(0xFF64748B);
  }
}

/// Adaptive vocabulary schedule: review on approximately day 0, 1, 2, 4,
/// 7, 10, 14, 18 and 20 when the learner recalls successfully.
/// The intervals are a practical starting schedule, not a universal optimum.
const List<int> kLearningGapsDays = [0, 1, 1, 2, 3, 3, 4, 4, 2];
const List<int> kMaintenanceGapsDays = [30, 60, 120, 180];
const int kAgainDelayMinutes = 10;
const int kDailyNewVerbLimit = 8;
const int kDailyNewNounLimit = 15;

class SrsCard {
  int stage;
  int dueAtMs;
  int firstSeenAtMs;
  int lastReviewedAtMs;
  int repetitions;
  int lapses;
  int hardCount;
  bool graduated;
  int maintenanceStep;

  SrsCard({
    this.stage = 0,
    this.dueAtMs = 0,
    this.firstSeenAtMs = 0,
    this.lastReviewedAtMs = 0,
    this.repetitions = 0,
    this.lapses = 0,
    this.hardCount = 0,
    this.graduated = false,
    this.maintenanceStep = 0,
  });

  factory SrsCard.fromJson(dynamic value) {
    final map = value is Map ? value : const <String, dynamic>{};
    int number(String key, [int fallback = 0]) {
      final raw = map[key];
      return raw is num ? raw.toInt() : fallback;
    }

    return SrsCard(
      stage: number('stage').clamp(0, 8).toInt(),
      dueAtMs: number('dueAtMs'),
      firstSeenAtMs: number('firstSeenAtMs'),
      lastReviewedAtMs: number('lastReviewedAtMs'),
      repetitions: number('repetitions'),
      lapses: number('lapses'),
      hardCount: number('hardCount'),
      graduated: map['graduated'] == true,
      maintenanceStep: number('maintenanceStep').clamp(0, 3).toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'stage': stage,
        'dueAtMs': dueAtMs,
        'firstSeenAtMs': firstSeenAtMs,
        'lastReviewedAtMs': lastReviewedAtMs,
        'repetitions': repetitions,
        'lapses': lapses,
        'hardCount': hardCount,
        'graduated': graduated,
        'maintenanceStep': maintenanceStep,
      };
}

enum ReviewRating { again, hard, good }

bool _isItemDue(String id, Map<String, SrsCard> cards) {
  final card = cards[id];
  if (card == null || card.dueAtMs <= 0) return true;
  return card.dueAtMs <= DateTime.now().millisecondsSinceEpoch;
}

String _itemId(dynamic item) => (item as Map<String, dynamic>)['id'].toString();

int _localDayStartMs([DateTime? value]) {
  final date = value ?? DateTime.now();
  return DateTime(date.year, date.month, date.day).millisecondsSinceEpoch;
}

int _dueAtAfterCalendarDays(DateTime now, int days) {
  if (days <= 0) return now.millisecondsSinceEpoch;
  return DateTime(now.year, now.month, now.day)
      .add(Duration(days: days))
      .millisecondsSinceEpoch;
}

int _newWordsStartedToday(Map<String, SrsCard> cards, {required bool verbs}) {
  final dayStart = _localDayStartMs();
  final nextDay = dayStart + const Duration(days: 1).inMilliseconds;
  return cards.entries.where((entry) {
    final isVerb = entry.key.startsWith('v');
    final isToday = entry.value.firstSeenAtMs >= dayStart &&
        entry.value.firstSeenAtMs < nextDay;
    return isToday && isVerb == verbs;
  }).length;
}

int _remainingNewSlots(Map<String, SrsCard> cards, {required bool verbs}) {
  final limit = verbs ? kDailyNewVerbLimit : kDailyNewNounLimit;
  return max(0, limit - _newWordsStartedToday(cards, verbs: verbs)).toInt();
}

String _stageLabel(SrsCard? card) {
  if (card == null || card.firstSeenAtMs == 0) return 'واژه جدید';
  if (card.graduated) return 'تثبیت‌شده';
  return 'مرحله ${card.stage + 1} از ۹';
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<dynamic> verbs = [];
  List<dynamic> nouns = [];
  Map<String, SrsCard> srsCards = {};
  int unlockedLesson = 1;
  Map<int, int> lessonPassCounts = {};
  Map<int, String> lessonLastPassDates = {};
  bool loading = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final jsonStr = await rootBundle.loadString('assets/data/vocab.json');
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('ریشه فایل واژگان باید یک آبجکت JSON باشد.');
      }

      final loadedVerbs = (decoded['verbs'] as List?) ?? [];
      final loadedNouns = (decoded['nouns'] as List?) ?? [];
      final allItems = [...loadedVerbs, ...loadedNouns];
      final prefs = await SharedPreferences.getInstance();
      final savedSrs = prefs.getString('srs_cards_v2');
      final savedUnlockedLesson = prefs.getInt('unlocked_lesson_v1') ?? 1;
      final Map<int, int> savedLessonPassCounts = {};
      final Map<int, String> savedLessonLastPassDates = {};
      try {
        final rawPasses = jsonDecode(prefs.getString('lesson_pass_counts_v1') ?? '{}');
        if (rawPasses is Map) {
          rawPasses.forEach((key, value) {
            final day = int.tryParse(key.toString());
            if (day != null && value is num) savedLessonPassCounts[day] = value.toInt();
          });
        }
      } catch (_) {}
      try {
        final rawDates = jsonDecode(prefs.getString('lesson_last_pass_dates_v1') ?? '{}');
        if (rawDates is Map) {
          rawDates.forEach((key, value) {
            final day = int.tryParse(key.toString());
            if (day != null && value is String) savedLessonLastPassDates[day] = value;
          });
        }
      } catch (_) {}
      final Map<String, SrsCard> parsedCards = {};

      if (savedSrs != null && savedSrs.isNotEmpty) {
        try {
          final raw = jsonDecode(savedSrs);
          if (raw is Map) {
            raw.forEach((key, value) {
              parsedCards[key.toString()] = SrsCard.fromJson(value);
            });
          }
        } catch (_) {
          // A damaged saved progress blob should not prevent the app opening.
        }
      } else {
        // One-time migration from the previous Leitner progress format.
        // Existing reviews and their due dates are retained as closely as possible.
        Map<String, int> parseLegacy(String? value) {
          if (value == null || value.isEmpty) return {};
          try {
            final raw = jsonDecode(value);
            if (raw is! Map) return {};
            return raw.map((key, val) => MapEntry(
                  key.toString(),
                  val is num ? val.toInt() : 0,
                ));
          } catch (_) {
            return {};
          }
        }

        final oldBoxes = parseLegacy(prefs.getString('leitner_boxes'));
        final oldTimes = parseLegacy(prefs.getString('leitner_times'));
        const oldIntervalsHours = <int, int>{
          1: 0,
          2: 24,
          3: 72,
          4: 168,
          5: 336,
        };
        const oldToNewStage = <int, int>{
          1: 0,
          2: 1,
          3: 3,
          4: 5,
          5: 7,
        };

        for (final item in allItems) {
          final id = item['id']?.toString() ?? '';
          final oldBox = oldBoxes[id];
          final last = oldTimes[id];
          if (id.isEmpty || oldBox == null || last == null) continue;
          final validBox = oldBox.clamp(1, 5).toInt();
          final oldDelay =
              (oldIntervalsHours[validBox] ?? 0) * Duration(hours: 1).inMilliseconds;
          parsedCards[id] = SrsCard(
            stage: oldToNewStage[validBox] ?? 0,
            dueAtMs: last + oldDelay,
            firstSeenAtMs: last,
            lastReviewedAtMs: last,
            repetitions: validBox - 1,
          );
        }
        if (parsedCards.isNotEmpty) {
          await prefs.setString(
            'srs_cards_v2',
            jsonEncode(parsedCards.map((key, value) =>
                MapEntry(key, value.toJson()))),
          );
        }
      }

      if (!mounted) return;
      setState(() {
        verbs = loadedVerbs;
        nouns = loadedNouns;
        srsCards = parsedCards;
        unlockedLesson = max(1, savedUnlockedLesson).toInt();
        lessonPassCounts = savedLessonPassCounts;
        lessonLastPassDates = savedLessonLastPassDates;
        loading = false;
        loadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = error.toString();
      });
    }
  }

  Future<void> _reviewCard(String id, ReviewRating rating) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final card = srsCards[id] ?? SrsCard();
    card.firstSeenAtMs = card.firstSeenAtMs == 0 ? now : card.firstSeenAtMs;
    card.lastReviewedAtMs = now;

    switch (rating) {
      case ReviewRating.again:
        card.lapses++;
        card.stage = max(0, card.stage - 1).toInt();
        card.graduated = false;
        card.maintenanceStep = 0;
        card.dueAtMs = now +
            const Duration(minutes: kAgainDelayMinutes).inMilliseconds;
        break;
      case ReviewRating.hard:
        card.hardCount++;
        if (card.graduated) {
          card.dueAtMs = _dueAtAfterCalendarDays(DateTime.now(), 7);
        } else {
          final nextStage = min(card.stage + 1, kLearningGapsDays.length - 1).toInt();
          card.stage = nextStage;
          final normalGap = kLearningGapsDays[nextStage];
          final shorterGap = max(1, (normalGap / 2).ceil()).toInt();
          card.dueAtMs = _dueAtAfterCalendarDays(DateTime.now(), shorterGap);
        }
        break;
      case ReviewRating.good:
        card.repetitions++;
        if (card.graduated) {
          card.maintenanceStep =
              min(card.maintenanceStep + 1, kMaintenanceGapsDays.length - 1).toInt();
          card.dueAtMs = _dueAtAfterCalendarDays(
            DateTime.now(), kMaintenanceGapsDays[card.maintenanceStep]);
        } else if (card.stage < kLearningGapsDays.length - 1) {
          card.stage++;
          final gap = kLearningGapsDays[card.stage];
          card.dueAtMs = _dueAtAfterCalendarDays(DateTime.now(), gap);
        } else {
          card.graduated = true;
          card.maintenanceStep = 0;
          card.dueAtMs = _dueAtAfterCalendarDays(
              DateTime.now(), kMaintenanceGapsDays[0]);
        }
        break;
    }

    if (!mounted) return;
    setState(() => srsCards[id] = card);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'srs_cards_v2',
        jsonEncode(srsCards.map((key, value) =>
            MapEntry(key, value.toJson()))),
      );
    } catch (_) {
      // Keep the active session usable if the device cannot save preferences.
    }
  }

  int _dueCount(List<dynamic> items) {
    final reviewedDue = items.where((item) {
      final id = item['id']?.toString() ?? '';
      return id.isNotEmpty &&
          srsCards.containsKey(id) &&
          _isItemDue(id, srsCards);
    }).length;
    final unseen = items.where((item) {
      final id = item['id']?.toString() ?? '';
      return id.isNotEmpty && !srsCards.containsKey(id);
    }).length;
    final isVerbList = items.isNotEmpty &&
        items.first is Map &&
        (items.first as Map).containsKey('infinitive');
    final newSlots = _remainingNewSlots(srsCards, verbs: isVerbList);
    return reviewedDue + min(unseen, newSlots).toInt();
  }

  void _openCategory(String title, List<dynamic> items, bool isVerb) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryScreen(
          title: title,
          items: items,
          isVerb: isVerb,
          srsCards: srsCards,
          onReview: _reviewCard,
        ),
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  void _openQuiz(String title, List<dynamic> items, QuizMode mode) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuizScreen(title: title, items: items, mode: mode),
      ),
    );
  }

  List<LessonPlan> get _lessonPlans => createLessonPlans(nouns, verbs);

  Future<int> _saveLessonProgress(int day, bool passed) async {
    final currentCount = lessonPassCounts[day] ?? 0;
    if (!passed) return currentCount;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final nextCounts = Map<int, int>.from(lessonPassCounts);
    final nextDates = Map<int, String>.from(lessonLastPassDates);
    nextCounts[day] = currentCount + 1;
    nextDates[day] = today;
    final nextUnlocked = nextCounts[day]! >= 2
        ? max(unlockedLesson, day + 1).toInt()
        : unlockedLesson;
    if (!mounted) return nextCounts[day]!;
    setState(() {
      lessonPassCounts = nextCounts;
      lessonLastPassDates = nextDates;
      unlockedLesson = nextUnlocked;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('lesson_pass_counts_v1', jsonEncode(
        nextCounts.map((key, value) => MapEntry(key.toString(), value)),
      ));
      await prefs.setString('lesson_last_pass_dates_v1', jsonEncode(
        nextDates.map((key, value) => MapEntry(key.toString(), value)),
      ));
      await prefs.setInt('unlocked_lesson_v1', nextUnlocked);
    } catch (_) {}
    return nextCounts[day]!;
  }

  void _openLesson(int day) {
    final plans = _lessonPlans;
    if (plans.isEmpty || day < 1 || day > unlockedLesson) return;
    final targetDay = min(day, plans.length).toInt();
    final plan = plans[targetDay - 1];
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LearningLessonScreen(
          plan: plan,
          allNouns: nouns,
          allVerbs: verbs,
          successfulSessions: lessonPassCounts[day] ?? 0,
          onSessionComplete: (passed) => _saveLessonProgress(day, passed),
        ),
      ),
    ).then((_) { if (mounted) setState(() {}); });
  }

  void _openMastery() {
    final plans = _lessonPlans.take(unlockedLesson).toList();
    final learnedNouns = plans.expand((e) => e.nouns).toList();
    final learnedVerbs = plans.expand((e) => e.verbs).toList();
    if (learnedNouns.isEmpty && learnedVerbs.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LearningLessonScreen(
          plan: LessonPlan(day: 0, title: 'چقدر بلدی؟', nouns: learnedNouns, verbs: learnedVerbs),
          allNouns: learnedNouns,
          allVerbs: learnedVerbs,
          successfulSessions: 0,
          masteryMode: true,
          onSessionComplete: (_) async => 0,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (loadError != null) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('لایتنر آلمانی')),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded,
                      color: kRed, size: 54),
                  const SizedBox(height: 12),
                  const Text(
                    'بارگذاری واژگان انجام نشد',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(loadError!, textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () {
                      setState(() {
                        loading = true;
                        loadError = null;
                      });
                      _loadData();
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('تلاش دوباره'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final dueVerbs = _dueCount(verbs);
    final dueNouns = _dueCount(nouns);
    final totalDue = dueVerbs + dueNouns;
    final total = verbs.length + nouns.length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('لایتنر آلمانی A1–A2'),
          actions: [
            IconButton(
              tooltip: 'بازخوانی اطلاعات',
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            _WelcomePanel(
              dueCount: totalDue,
              currentDay: min(unlockedLesson, max(1, _lessonPlans.length)).toInt(),
              totalCount: _lessonPlans.length,
              masteredCount: lessonPassCounts.values.where((count) => count >= 2).length,
              onTap: () => _openLesson(unlockedLesson),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: _MiniStat(icon: Icons.bolt_rounded, label: 'افعال', value: '${verbs.length}', color: kBlue)),
                const SizedBox(width: 10),
                Expanded(child: _MiniStat(icon: Icons.menu_book_rounded, label: 'اسامی', value: '${nouns.length}', color: kGreen)),
                const SizedBox(width: 10),
                Expanded(child: _MiniStat(icon: Icons.calendar_today_rounded, label: 'روز باز', value: '$unlockedLesson', color: kOrange)),
              ],
            ),
            const SizedBox(height: 24),
            const _SectionHeading(
              title: 'مسیر یادگیری روزانه',
              subtitle: 'مسیر مرحله‌ای: آموزش واژه‌ها و سپس دو آزمون ترکیبی؛ برای باز شدن روز بعد باید هر دو آزمون را با حداقل ۶۵٪ بگذرانی.',
            ),
            const SizedBox(height: 12),
            for (final plan in _lessonPlans)
              _LessonDayTile(
                plan: plan,
                unlocked: plan.day <= unlockedLesson,
                successfulSessions: lessonPassCounts[plan.day] ?? 0,
                onTap: () => _openLesson(plan.day),
              ),
            const SizedBox(height: 18),
            Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _openMastery,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Container(width: 48, height: 48, decoration: BoxDecoration(color: kOrange.withOpacity(.12), borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.emoji_events_rounded, color: kOrange, size: 28)),
                      const SizedBox(width: 13),
                      const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('چقدر بلدی؟', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)), SizedBox(height: 4), Text('آزمون تصادفی از تمام واژه‌ها و مباحث روزهای بازشده', style: TextStyle(fontSize: 12, color: Colors.black54))])),
                      const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionHeading(
              title: 'دسته‌بندی موضوعی واژگان',
              subtitle: 'برای مرور آزاد، واژه‌ها را بر اساس موضوع ببین.',
            ),
            const SizedBox(height: 12),
            _MainCategoryCard(
              title: 'افعال آلمانی',
              subtitle: 'افعال بر اساس موضوع و کاربرد',
              count: '${verbs.length} فعل',
              due: dueVerbs,
              icon: Icons.bolt_rounded,
              color: kBlue,
              onTap: () => _openCategory('دسته‌بندی افعال', verbs, true),
            ),
            const SizedBox(height: 12),
            _MainCategoryCard(
              title: 'اسامی و کلمات',
              subtitle: 'آرتیکل، جمع، معنی و مثال',
              count: '${nouns.length} کلمه',
              due: dueNouns,
              icon: Icons.auto_stories_rounded,
              color: kGreen,
              onTap: () => _openCategory('دسته‌بندی کلمات', nouns, false),
            ),
            const SizedBox(height: 18),
            const Center(
              child: Text(
                'قدم‌های کوچک، پیشرفت بزرگ 🇩🇪',
                style: TextStyle(
                  color: Color(0xFF8993A4),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class LessonPlan {
  final int day;
  final String title;
  final List<dynamic> nouns;
  final List<dynamic> verbs;
  const LessonPlan({required this.day, required this.title, required this.nouns, required this.verbs});
}

List<dynamic> _orderedByTopics(List<dynamic> source, List<String> preferred) {
  final rank = <String, int>{for (var i = 0; i < preferred.length; i++) preferred[i]: i};
  final result = List<dynamic>.from(source);
  result.sort((a, b) {
    final ca = a['category']?.toString() ?? '';
    final cb = b['category']?.toString() ?? '';
    final ra = rank[ca] ?? 999;
    final rb = rank[cb] ?? 999;
    if (ra != rb) return ra.compareTo(rb);
    if (ra == 999 && ca != cb) return ca.compareTo(cb);
    return (a['word'] ?? a['infinitive'] ?? '').toString().compareTo((b['word'] ?? b['infinitive'] ?? '').toString());
  });
  return result;
}

List<LessonPlan> createLessonPlans(List<dynamic> nouns, List<dynamic> verbs) {
  const nounTopics = [
    'اطلاعات شخصی','خانواده','شغل','تحصیل','دفتر کار و تحصیل','خانه و اتاق‌ها',
    'وسایل منزل و شخصی','غذا و نوشیدنی','پول و کسب‌وکار','زمان و تقویم','مکان‌ها و شهر',
    'حمل و نقل','لباس و پوشاک','بدن و سلامتی','آب و هوا و طبیعت','وسایل منزل و شخصی',
  ];
  const verbTopics = [
    'احوال پرسی','روابط','گفت و گو','کار و تحصیل','کار و تحصیل','سکونت',
    'کارهای خانه','غذا و خرید','غذا و خرید','قرار گذاشتن','رفت و آمد','رفت و آمد',
    'پوشاک','سلامتی','آب و هوا','سرگرمی','ارتباط و ارسال','مشکلات','افعال کمکی و وجهی',
    'کارهای روزمره و ابزار','سلامتی و عادت‌ها',
  ];
  final orderedNouns = _orderedByTopics(nouns, nounTopics);
  final orderedVerbs = _orderedByTopics(verbs, verbTopics);
  const titles = [
    'معرفی خود و احوال‌پرسی','خانواده و روابط','شغل و محیط کار','تحصیل و کلاس','محل کار و درس',
    'خانه و محل زندگی','وسایل و کارهای روزمره','غذا و نوشیدنی','خرید و پول','زمان و قرارها',
    'شهر و مکان‌ها','رفت‌وآمد و حمل‌ونقل','لباس و پوشاک','بدن و سلامتی','آب‌وهوا و طبیعت',
    'سرگرمی و اوقات فراغت','ارتباط و پیام‌ها','مشکلات روزمره','افعال پرکاربرد','کارهای روزانه',
    'عادت‌ها و سلامتی','مرور و تکمیل واژگان',
  ];
  final count = max((orderedNouns.length / 15).ceil(), (orderedVerbs.length / 8).ceil()).toInt();
  return List.generate(count, (i) {
    final ns = orderedNouns.skip(i * 15).take(15).toList();
    final vs = orderedVerbs.skip(i * 8).take(8).toList();
    return LessonPlan(day: i + 1, title: titles[min(i, titles.length - 1)], nouns: ns, verbs: vs);
  });
}

class _LessonDayTile extends StatelessWidget {
  final LessonPlan plan;
  final bool unlocked;
  final int successfulSessions;
  final VoidCallback onTap;
  const _LessonDayTile({required this.plan, required this.unlocked, required this.successfulSessions, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final done = successfulSessions >= 2;
    final color = done ? kGreen : unlocked ? kBlue : Colors.blueGrey;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Card(
        child: InkWell(
          onTap: unlocked ? onTap : null,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(children: [
              Container(width: 42, height: 42, decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(13)), child: Icon(done ? Icons.check_circle_rounded : unlocked ? Icons.play_circle_fill_rounded : Icons.lock_rounded, color: color)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('روز ${plan.day} · ${plan.title}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                const SizedBox(height: 4),
                Text('${plan.nouns.length} اسم  ·  ${plan.verbs.length} فعل', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                const SizedBox(height: 8),
                Row(children: [
                  for (var step = 0; step < 3; step++) ...[
                    Container(width: 17, height: 17, decoration: BoxDecoration(shape: BoxShape.circle, color: step < successfulSessions ? kGreen : step == successfulSessions && unlocked ? kBlue : Colors.blueGrey.withOpacity(.16)), child: step < successfulSessions ? const Icon(Icons.check, size: 11, color: Colors.white) : Center(child: Text('${step + 1}', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: step == successfulSessions && unlocked ? Colors.white : Colors.blueGrey)))),
                    if (step < 2) Container(width: 25, height: 3, color: step < successfulSessions ? kGreen : Colors.blueGrey.withOpacity(.16)),
                  ],
                ]),
              ])),
              if (unlocked) Text(done ? 'تکمیل' : '$successfulSessions/3', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)) else const Text('قفل', style: TextStyle(color: Colors.black38, fontSize: 11)),
            ]),
          ),
        ),
      ),
    );
  }
}

class VocabularyListScreen extends StatefulWidget {
  final String category;
  final List<dynamic> items;
  final bool isVerb;
  const VocabularyListScreen({super.key, required this.category, required this.items, required this.isVerb});
  @override
  State<VocabularyListScreen> createState() => _VocabularyListScreenState();
}

class _VocabularyListScreenState extends State<VocabularyListScreen> {
  int index = 0;
  bool reveal = false;
  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return Scaffold(appBar: AppBar(title: Text(widget.category)), body: const Center(child: Text('واژه‌ای در این دسته نیست.')));
    final item = widget.items[index];
    final isVerb = widget.isVerb;
    final examples = (item['examples'] as List?) ?? const [];
    final example = examples.isNotEmpty && examples.first is Map ? examples.first : null;
    final word = isVerb ? item['infinitive']?.toString() ?? '' : item['word']?.toString() ?? '';
    final emoji = (item['emoji']?.toString().trim().isNotEmpty ?? false) ? item['emoji'].toString() : (isVerb ? '⚡' : '📘');
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(title: Text(widget.category), actions: [Padding(padding: const EdgeInsetsDirectional.only(end: 14), child: Center(child: Text('${index + 1}/${widget.items.length}', style: const TextStyle(fontWeight: FontWeight.w800))))]),
      body: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(isVerb ? 'فلش‌کارت افعال' : 'فلش‌کارت اسامی', style: const TextStyle(fontWeight: FontWeight.w800))), Text('برای دیدن پاسخ، نمایش پاسخ را بزن', style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade500))]),
        const SizedBox(height: 9), LinearProgressIndicator(value: (index + 1) / widget.items.length, minHeight: 7, borderRadius: BorderRadius.circular(8)),
        const SizedBox(height: 16),
        Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(18), child: SingleChildScrollView(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(emoji, textAlign: TextAlign.center, style: const TextStyle(fontSize: 58)),
          const SizedBox(height: 14),
          Text(isVerb ? word : '${item['artikel'] ?? ''} $word', textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: TextStyle(fontSize: 31, fontWeight: FontWeight.w900, color: isVerb ? kBlue : artikelColor(item['artikel']?.toString() ?? ''))),
          const SizedBox(height: 18),
          if (!reveal) const Text('اول معنی را در ذهن خودت حدس بزن', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)) else ...[
            Text(item['meaning_fa']?.toString() ?? 'معنی ثبت نشده', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kNavy)),
            if (!isVerb) ...[
              const SizedBox(height: 14), Text('آرتیکل: ${item['artikel'] ?? '—'}', textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: artikelColor(item['artikel']?.toString() ?? ''))),
              const SizedBox(height: 7), Text('جمع: ${item['plural'] ?? '—'}', textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ] else ...[
              const SizedBox(height: 14), Text('Partizip II: ${_partizipOnly(item['partizip2']?.toString() ?? '')}', textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              if (item['praesens'] is Map) ...[
                const SizedBox(height: 14), const Text('صرف زمان حال', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 7), _ConjugationTable(forms: Map<String,dynamic>.from(item['praesens'] as Map)),
              ],
            ],
            if (example != null) ...[const Divider(height: 24), Text(example['de']?.toString() ?? '', textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), const SizedBox(height: 6), Text(example['fa']?.toString() ?? '', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))],
          ],
        ])))),),
        const SizedBox(height: 12),
        if (!reveal) FilledButton.icon(onPressed: () => setState(() => reveal = true), icon: const Icon(Icons.visibility), label: const Text('نمایش پاسخ')) else OutlinedButton.icon(onPressed: () => setState(() => reveal = false), icon: const Icon(Icons.visibility_off), label: const Text('پنهان کردن پاسخ')),
        const SizedBox(height: 8),
        Row(children: [Expanded(child: OutlinedButton(onPressed: index == 0 ? null : () => setState(() { index--; reveal = false; }), child: const Text('کارت قبلی'))), const SizedBox(width: 9), Expanded(child: FilledButton(onPressed: index + 1 == widget.items.length ? null : () => setState(() { index++; reveal = false; }), child: const Text('کارت بعدی')))]),
        const SizedBox(height: 10),
        FilledButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryTypingQuizScreen(title: 'آزمون ${widget.category}', items: widget.items, isVerb: isVerb))), icon: const Icon(Icons.quiz_rounded), label: const Text('آزمون همین دسته')),
      ])),
    ));
  }
}

String _partizipOnly(String raw) {
  var value = raw.trim();
  value = value.replaceFirst(RegExp(r'^(hat|ist|haben|sein)\s+', caseSensitive: false), '');
  value = value.replaceFirst(RegExp(r'^(mich|dich|sich|uns|euch)\s+', caseSensitive: false), '');
  return value.trim();
}

class _ConjugationTable extends StatelessWidget {
  final Map<String,dynamic> forms;
  const _ConjugationTable({required this.forms});
  static const pronouns = ['ich','du','er/sie/es'];
  @override
  Widget build(BuildContext context) => Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [for (final p in pronouns) if ((forms[p]?.toString() ?? '').isNotEmpty) Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), decoration: BoxDecoration(color: kBlue.withOpacity(.07), borderRadius: BorderRadius.circular(10)), child: Text('$p  ${forms[p]}', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)))]);
}

class _TypingQuestion {
  final dynamic item;
  final String kind;
  final String prompt;
  final List<String> accepted;
  final List<String> options;
  const _TypingQuestion(this.item, this.kind, this.prompt, this.accepted, {this.options = const []});
  bool get isTyping => kind == 'plural' || kind == 'partizip';
}

String _normalizeTyped(String value) => value.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ').replaceAll('‌', '').replaceAll('ي','ی').replaceAll('ك','ک').replaceAll(RegExp(r'[.!؟،,]'), '');

class CategoryTypingQuizScreen extends StatefulWidget {
  final String title;
  final List<dynamic> items;
  final bool isVerb;
  const CategoryTypingQuizScreen({super.key, required this.title, required this.items, required this.isVerb});
  @override
  State<CategoryTypingQuizScreen> createState() => _CategoryTypingQuizScreenState();
}

class _CategoryTypingQuizScreenState extends State<CategoryTypingQuizScreen> {
  final TextEditingController controller = TextEditingController();
  final Random random = Random();
  late List<_TypingQuestion> questions;
  int current = 0, score = 0;
  bool? lastCorrect;
  String correctShown = '';
  String? selectedOption;

  List<String> _choices(String answer, Iterable<String> source) {
    final wrong = source.map((e) => e.trim()).where((e) => e.isNotEmpty && _normalizeTyped(e) != _normalizeTyped(answer)).toSet().toList()..shuffle(random);
    final result = <String>[answer, ...wrong.take(3)]..shuffle(random);
    return result;
  }

  @override
  void initState() {
    super.initState();
    questions = [];
    for (final item in widget.items) {
      if (widget.isVerb) {
        final meaning = (item['meaning_fa']?.toString() ?? '').trim();
        if (meaning.isNotEmpty) {
          final accepted = meaning.split(RegExp(r'\s*/\s*|،')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          final answer = accepted.first;
          final otherMeanings = widget.items.where((e) => e != item).map((e) => e['meaning_fa']?.toString() ?? '').expand((e) => e.split(RegExp(r'\s*/\s*|،')));
          questions.add(_TypingQuestion(item, 'meaning', 'معنی فارسی فعل «${item['infinitive']}» کدام است؟', accepted, options: _choices(answer, otherMeanings)));
        }
        final p2 = _partizipOnly(item['partizip2']?.toString() ?? '');
        if (p2.isNotEmpty) questions.add(_TypingQuestion(item, 'partizip', 'Partizip II فعل «${item['infinitive']}» را بنویس.', [p2]));
      } else {
        final article = item['artikel']?.toString() ?? '';
        if (article.isNotEmpty) questions.add(_TypingQuestion(item, 'article', 'آرتیکل اسم «${item['word']}» کدام است؟', [article], options: _choices(article, const ['der','die','das'])));
        final meaning = (item['meaning_fa']?.toString() ?? '').trim();
        if (meaning.isNotEmpty) {
          final accepted = meaning.split(RegExp(r'\s*/\s*|،')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          final otherMeanings = widget.items.where((e) => e != item).map((e) => e['meaning_fa']?.toString() ?? '').expand((e) => e.split(RegExp(r'\s*/\s*|،')));
          questions.add(_TypingQuestion(item, 'meaning', 'معنی فارسی اسم «${item['word']}» کدام است؟', accepted, options: _choices(accepted.first, otherMeanings)));
        }
        final plural = item['plural']?.toString() ?? '';
        if (plural.isNotEmpty) questions.add(_TypingQuestion(item, 'plural', 'شکل جمع «${item['word']}» را همراه آرتیکل جمع بنویس.', [plural]));
      }
    }
    questions.shuffle(random);
  }

  @override
  void dispose() { controller.dispose(); super.dispose(); }

  void _checkTyped() {
    if (lastCorrect != null || controller.text.trim().isEmpty) return;
    final q = questions[current];
    final input = _normalizeTyped(controller.text);
    final correct = q.accepted.any((a) => _normalizeTyped(a) == input);
    setState(() { lastCorrect = correct; correctShown = q.accepted.join(' / '); if (correct) score++; });
  }

  void _choose(String option) {
    if (lastCorrect != null) return;
    final q = questions[current];
    final correct = q.accepted.any((a) => _normalizeTyped(a) == _normalizeTyped(option));
    setState(() { selectedOption = option; lastCorrect = correct; correctShown = q.accepted.join(' / '); if (correct) score++; });
  }

  void _next() {
    if (current + 1 >= questions.length) { setState(() => current++); return; }
    setState(() { current++; lastCorrect = null; correctShown = ''; selectedOption = null; controller.clear(); });
  }

  @override
  Widget build(BuildContext context) {
    if (questions.isEmpty) return Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: Text(widget.title)), body: const Center(child: Text('برای این دسته اطلاعات کافی جهت آزمون وجود ندارد.'))));
    if (current >= questions.length) return Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: Text(widget.title)), body: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.emoji_events, size: 72, color: Color(0xFFE5A52E)), const SizedBox(height: 12), const Text('آزمون تمام شد', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)), Text('امتیاز: $score از ${questions.length}', style: const TextStyle(fontSize: 19, color: kBlue)), const SizedBox(height: 18), FilledButton(onPressed: () => Navigator.pop(context), child: const Text('بازگشت به فلش‌کارت‌ها'))]))));
    final q = questions[current];
    final blanks = q.accepted.isEmpty ? 4 : q.accepted.first.replaceAll(' ', '').length.clamp(3, 24);
    final typed = q.isTyping;
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: Text(widget.title)), body: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('سؤال ${current + 1} از ${questions.length}  ·  امتیاز $score', style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 8), LinearProgressIndicator(value: (current + 1) / questions.length, minHeight: 7), const SizedBox(height: 28),
      Card(child: Padding(padding: const EdgeInsets.all(22), child: Column(children: [Text(q.kind == 'article' ? 'آرتیکل' : q.kind == 'plural' ? 'شکل جمع' : q.kind == 'partizip' ? 'Partizip II' : 'معنی', style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w700)), const SizedBox(height: 18), Text(q.prompt, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)), if (typed) ...[const SizedBox(height: 18), Text('تعداد حروف تقریبی: $blanks', style: const TextStyle(fontSize: 12, color: Colors.black45))]]))), const SizedBox(height: 18),
      if (typed) ...[
        Wrap(alignment: WrapAlignment.center, spacing: 4, runSpacing: 5, children: [for (var i = 0; i < blanks; i++) Container(width: 13, height: 25, alignment: Alignment.center, decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kBlue, width: 1.5))), child: const Text(' '))]),
        const SizedBox(height: 14),
        TextField(controller: controller, enabled: lastCorrect == null, textDirection: TextDirection.ltr, textAlign: TextAlign.center, textCapitalization: TextCapitalization.none, decoration: InputDecoration(hintText: 'پاسخ را تایپ کن…', border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)), filled: true, fillColor: Colors.white)),
      ] else ...[
        for (final option in q.options) Padding(padding: const EdgeInsets.only(bottom: 9), child: OutlinedButton(onPressed: lastCorrect == null ? () => _choose(option) : null, style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: lastCorrect != null && q.accepted.any((a) => _normalizeTyped(a) == _normalizeTyped(option)) ? kGreen.withOpacity(.12) : selectedOption == option && lastCorrect == false ? kRed.withOpacity(.10) : null), child: Text(option, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))))
      ],
      if (lastCorrect != null) ...[const SizedBox(height: 14), Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: lastCorrect! ? kGreen.withOpacity(.10) : kRed.withOpacity(.08), borderRadius: BorderRadius.circular(12)), child: Text(lastCorrect! ? 'درست است! 👏' : 'پاسخ درست: $correctShown', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: lastCorrect! ? kGreen : kRed)))], const Spacer(),
      if (lastCorrect == null && typed) FilledButton(onPressed: _checkTyped, child: const Text('بررسی پاسخ')) else if (lastCorrect != null) FilledButton(onPressed: _next, child: Text(current + 1 == questions.length ? 'نتیجه آزمون' : 'سؤال بعدی')),
    ]))));
  }
}

enum LessonQuestionType { article, plural, nounPluralTyped, nounMeaning, verbMeaning, verbToGerman, verbPartizip, sentenceMeaning }

class LessonQuestion {
  final String prompt;
  final String instruction;
  final String answer;
  final List<String> options;
  final LessonQuestionType type;
  const LessonQuestion({required this.prompt, required this.instruction, required this.answer, required this.options, required this.type});
}

List<String> _distinctOptions(String answer, Iterable<String> candidates, Random random) {
  final unique = candidates.where((e) => e.trim().isNotEmpty && e != answer).toSet().toList();
  // Candidate lists are topic-first; sample from that nearby pool before falling back globally.
  final near = unique.take(min(12, unique.length).toInt()).toList()..shuffle(random);
  final far = unique.skip(min(12, unique.length).toInt()).toList()..shuffle(random);
  final wrong = [...near, ...far];
  final result = <String>[answer, ...wrong.take(3)];
  result.shuffle(random);
  return result;
}

String _addUmlaut(String value) {
  for (final pair in const {'a': 'ä', 'o': 'ö', 'u': 'ü'}.entries) {
    final index = value.indexOf(pair.key);
    if (index >= 0) return value.replaceRange(index, index + 1, pair.value);
  }
  return value;
}

List<String> _pluralOptions(dynamic item, List<dynamic> allNouns, Random random) {
  final answer = (item['plural']?.toString() ?? '').trim();
  final word = (item['word']?.toString() ?? '').trim();
  final candidates = <String>{};
  // Real patterns from B-amooz: -e, -en, -er, -s, umlaut + ending,
  // umlaut alone, and no change. For nouns ending in -e, remove that -e
  // before adding endings such as -n (Kette -> Ketten, Tomate -> Tomaten).
  final base = word.endsWith('e') && word.length > 2 ? word.substring(0, word.length - 1) : word;
  final umlautBase = _addUmlaut(base);
  candidates.add('die $word'); // unchanged plural
  for (final stem in <String>{base, umlautBase}) {
    candidates.addAll([
      'die ${stem}e', 'die ${stem}en', 'die ${stem}er',
      'die ${stem}s', 'die ${stem}n',
    ]);
  }
  if (umlautBase != base) candidates.add('die $umlautBase'); // umlaut only
  // Add attested plural forms from the same semantic topic as realistic distractors.
  for (final other in allNouns) {
    if (other['id'] != item['id'] && other['category'] == item['category']) {
      final value = other['plural']?.toString().trim() ?? '';
      if (value.isNotEmpty) candidates.add(value);
    }
  }
  candidates.remove(answer);
  final wrong = candidates.where((v) => v.isNotEmpty).toList()..shuffle(random);
  final result = <String>[answer, ...wrong.take(3)];
  // Fallback to real plural forms from the full vocabulary if a topic is small.
  if (result.length < 4) {
    final global = allNouns.map((e) => e['plural']?.toString().trim() ?? '')
        .where((v) => v.isNotEmpty && v != answer && !result.contains(v)).toList()..shuffle(random);
    result.addAll(global.take(4 - result.length));
  }
  result.shuffle(random);
  return result;
}
LessonQuestion _makeLessonQuestion(dynamic item, LessonQuestionType type, List<dynamic> allNouns, List<dynamic> allVerbs, Random random) {
  final isVerb = item is Map && item.containsKey('infinitive');
  String answer = '';
  String prompt = '';
  String instruction = '';
  Iterable<String> candidates = const [];
  if (type == LessonQuestionType.article) {
    answer = item['artikel']?.toString() ?? '';
    prompt = item['word']?.toString() ?? '';
    instruction = 'آرتیکل درست این اسم کدام است؟';
    candidates = const ['der', 'die', 'das'];
  } else if (type == LessonQuestionType.plural || type == LessonQuestionType.nounPluralTyped) {
    answer = item['plural']?.toString() ?? '';
    prompt = item['word']?.toString() ?? '';
    instruction = 'شکل جمع این اسم را تایپ کن.';
  } else if (type == LessonQuestionType.verbPartizip) {
    answer = _partizipOnly(item['partizip2']?.toString() ?? '');
    prompt = item['infinitive']?.toString() ?? '';
    instruction = 'Partizip II درست این فعل را از دو گزینه انتخاب کن.';
    final stem = answer.replaceFirst(RegExp(r'^(ge)'), '');
    final suffix = answer.endsWith('en') ? 't' : 'en';
    final wrong = stem.endsWith('t') ? stem.substring(0, stem.length - 1) + 'en' : stem.replaceFirst(RegExp(r'en$'), 't');
    candidates = ['ge$wrong', 'ge${stem}'];
  } else if (type == LessonQuestionType.nounMeaning || type == LessonQuestionType.verbMeaning) {
    answer = item['meaning_fa']?.toString() ?? '';
    prompt = isVerb ? item['infinitive']?.toString() ?? '' : item['word']?.toString() ?? '';
    instruction = 'معنی فارسی این واژه چیست؟';
    final source = isVerb ? allVerbs : allNouns;
    final sameTopic = source.where((e) => e['category'] == item['category']).map((e) => e['meaning_fa']?.toString() ?? '');
    candidates = [...sameTopic, ...source.map((e) => e['meaning_fa']?.toString() ?? '')];
  } else if (type == LessonQuestionType.sentenceMeaning) {
    final examples = (item['examples'] as List?) ?? const [];
    final example = examples.isNotEmpty && examples.first is Map ? examples.first : null;
    prompt = example?['de']?.toString() ?? '';
    answer = example?['fa']?.toString() ?? '';
    instruction = 'معنی درست این جمله چیست؟';
    final source = isVerb ? allVerbs : allNouns;
    final sameTopic = source.expand((e) => ((e['examples'] as List?) ?? const []).whereType<Map>().map((x) => x['fa']?.toString() ?? '')).where((v) => v.isNotEmpty);
    final allSentences = [...allNouns, ...allVerbs].expand((e) => ((e['examples'] as List?) ?? const []).whereType<Map>().map((x) => x['fa']?.toString() ?? '')).where((v) => v.isNotEmpty);
    candidates = [...sameTopic, ...allSentences];
  } else {
    answer = item['infinitive']?.toString() ?? '';
    prompt = item['meaning_fa']?.toString() ?? '';
    instruction = 'کدام فعل آلمانی با این معنی مطابقت دارد؟';
    final sameTopic = allVerbs.where((e) => e['category'] == item['category']).map((e) => e['infinitive']?.toString() ?? '');
    candidates = [...sameTopic, ...allVerbs.map((e) => e['infinitive']?.toString() ?? '')];
  }
  final options = type == LessonQuestionType.plural
      ? _pluralOptions(item, allNouns, random)
      : type == LessonQuestionType.nounPluralTyped
          ? <String>[]
          : type == LessonQuestionType.verbPartizip
              ? (<String>{answer, ...candidates}.where((v) => v.isNotEmpty).take(2).toList()..shuffle(random))
              : _distinctOptions(answer, candidates, random);
  return LessonQuestion(prompt: prompt, instruction: instruction, answer: answer, options: options, type: type);
}

class LearningLessonScreen extends StatefulWidget {
  final LessonPlan plan;
  final List<dynamic> allNouns;
  final List<dynamic> allVerbs;
  final int successfulSessions;
  final bool masteryMode;
  final bool startInReview;
  final Future<int> Function(bool passed) onSessionComplete;
  const LearningLessonScreen({super.key, required this.plan, required this.allNouns, required this.allVerbs, required this.successfulSessions, required this.onSessionComplete, this.masteryMode = false, this.startInReview = false});
  @override
  State<LearningLessonScreen> createState() => _LearningLessonScreenState();
}

class _LearningLessonScreenState extends State<LearningLessonScreen> {
  final Random random = Random();
  String phase = 'learn';
  int learnIndex = 0;
  int questionIndex = 0;
  int score = 0;
  String? selected;
  List<LessonQuestion> questions = [];
  bool savingResult = false;
  bool successfulToday = false;
  bool restoringProgress = true;
  bool reviewOnly = false;
  late int completedPasses;
  int currentStage = 1;
  bool lessonCardRevealed = false;
  final TextEditingController typedAnswerController = TextEditingController();
  final Map<String, int> wrongByType = {};

  String get _progressKey => 'lesson_progress_v2_${widget.plan.day}';

  Future<void> _persistProgress() async {
    // Reviewing flashcards is a temporary view. Never overwrite the saved exam
    // stage/result with review navigation or reset the learner's exam progress.
    if (widget.masteryMode || reviewOnly) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_progressKey, jsonEncode({
        'phase': phase, 'learnIndex': learnIndex, 'questionIndex': questionIndex,
        'score': score, 'currentStage': currentStage, 'selected': selected, 'reviewOnly': reviewOnly, 'wrongByType': wrongByType,
        'questions': questions.map((q) => {
          'prompt': q.prompt, 'instruction': q.instruction, 'answer': q.answer,
          'options': q.options, 'type': q.type.name,
        }).toList(),
      }));
    } catch (_) {}
  }

  Future<void> _restoreProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_progressKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw);
        if (data is Map) {
          final restoredQuestions = <LessonQuestion>[];
          for (final item in (data['questions'] as List? ?? const [])) {
            if (item is! Map) continue;
            final typeName = item['type']?.toString() ?? 'nounMeaning';
            final type = LessonQuestionType.values.firstWhere((e) => e.name == typeName, orElse: () => LessonQuestionType.nounMeaning);
            restoredQuestions.add(LessonQuestion(
              prompt: item['prompt']?.toString() ?? '',
              instruction: item['instruction']?.toString() ?? '',
              answer: item['answer']?.toString() ?? '',
              options: (item['options'] as List? ?? const []).map((e) => e.toString()).toList(),
              type: type,
            ));
          }
          if (mounted) setState(() {
            phase = data['phase']?.toString() ?? 'learn';
            learnIndex = (data['learnIndex'] as num?)?.toInt() ?? 0;
            questionIndex = (data['questionIndex'] as num?)?.toInt() ?? 0;
            score = (data['score'] as num?)?.toInt() ?? 0;
            currentStage = (data['currentStage'] as num?)?.toInt() ?? (completedPasses + 1);
            selected = data['selected']?.toString();
            // Older builds saved reviewOnly=true and overwrote the exam state.
            // Ignore that stale flag for unfinished days so the learner can proceed
            // to the next exam rather than being trapped in review mode.
            final wasLegacyReview = data['reviewOnly'] == true;
            reviewOnly = completedPasses >= 2;
            if (wasLegacyReview && !reviewOnly) {
              phase = 'learn';
              learnIndex = 0;
              questions = [];
            } else {
              questions = restoredQuestions;
            }
            if (phase == 'quiz' && questions.isEmpty) phase = 'learn';
            lessonCardRevealed = false;
            if (learnIndex >= _lessonItems.length) learnIndex = max(0, _lessonItems.length - 1);
            if (questionIndex >= questions.length) questionIndex = max(0, questions.length - 1);
          });
        }
      }
    } catch (_) {}
    if (mounted) setState(() => restoringProgress = false);
  }

  // Keep the lesson visually grouped: all nouns first, then all verbs.
  List<dynamic> get _lessonItems => [...widget.plan.nouns, ...widget.plan.verbs];

  @override
  void initState() {
    super.initState();
    completedPasses = widget.successfulSessions;
    reviewOnly = !widget.masteryMode && completedPasses >= 2;
    currentStage = reviewOnly ? 1 : min(2, completedPasses + 1).toInt();
    if (widget.startInReview) {
      // Open a separate, temporary lesson route above the quiz route.
      // Popping it restores the exact in-progress exam state underneath.
      phase = 'learn';
      reviewOnly = true;
      restoringProgress = false;
    } else if (widget.masteryMode) {
      phase = 'quiz';
      restoringProgress = false;
      _prepareQuestions();
    } else {
      _restoreProgress();
    }
  }

  void _prepareQuestions() {
    final built = <LessonQuestion>[];
    final nounMeaning = <LessonQuestion>[];
    final articles = <LessonQuestion>[];
    final plurals = <LessonQuestion>[];
    final verbPartizips = <LessonQuestion>[];
    final verbMeaning = <LessonQuestion>[];
    final verbGerman = <LessonQuestion>[];
    final sentences = <LessonQuestion>[];
    for (final noun in widget.plan.nouns) {
      nounMeaning.add(_makeLessonQuestion(noun, LessonQuestionType.nounMeaning, widget.allNouns, widget.allVerbs, random));
      if ((noun['artikel']?.toString() ?? '').isNotEmpty) articles.add(_makeLessonQuestion(noun, LessonQuestionType.article, widget.allNouns, widget.allVerbs, random));
      if ((noun['plural']?.toString() ?? '').isNotEmpty) plurals.add(_makeLessonQuestion(noun, LessonQuestionType.nounPluralTyped, widget.allNouns, widget.allVerbs, random));
      final examples = (noun['examples'] as List?) ?? const [];
      if (examples.isNotEmpty && examples.first is Map && (examples.first['de']?.toString() ?? '').isNotEmpty && (examples.first['fa']?.toString() ?? '').isNotEmpty) {
        sentences.add(_makeLessonQuestion(noun, LessonQuestionType.sentenceMeaning, widget.allNouns, widget.allVerbs, random));
      }
    }
    for (final verb in widget.plan.verbs) {
      verbMeaning.add(_makeLessonQuestion(verb, LessonQuestionType.verbMeaning, widget.allNouns, widget.allVerbs, random));
      if ((verb['partizip2']?.toString() ?? '').trim().isNotEmpty) verbPartizips.add(_makeLessonQuestion(verb, LessonQuestionType.verbPartizip, widget.allNouns, widget.allVerbs, random));
      verbGerman.add(_makeLessonQuestion(verb, LessonQuestionType.verbToGerman, widget.allNouns, widget.allVerbs, random));
      final examples = (verb['examples'] as List?) ?? const [];
      if (examples.isNotEmpty && examples.first is Map && (examples.first['de']?.toString() ?? '').isNotEmpty && (examples.first['fa']?.toString() ?? '').isNotEmpty) {
        sentences.add(_makeLessonQuestion(verb, LessonQuestionType.sentenceMeaning, widget.allNouns, widget.allVerbs, random));
      }
    }
    // Every stage mixes every skill. Rotate/randomize items while preserving at least
    // one question of each type whenever that type exists in the day's vocabulary.
    final groups = [nounMeaning, articles, plurals, verbMeaning, verbGerman, verbPartizips, sentences];
    for (final group in groups) { group.shuffle(random); if (group.isNotEmpty) built.add(group.first); }
    final remaining = groups.expand((g) => g.skip(g.isEmpty ? 0 : 1)).toList()..shuffle(random);
    built.addAll(remaining.take(18));
    // In the next exam, prioritize question formats missed in the previous exam.
    if (wrongByType.isNotEmpty) {
      final pools = <LessonQuestionType, List<LessonQuestion>>{
        for (final q in built) q.type: built.where((x) => x.type == q.type).toList(),
      };
      final missed = wrongByType.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      for (final entry in missed) {
        LessonQuestionType? type;
        for (final candidate in LessonQuestionType.values) {
          if (candidate.name == entry.key) { type = candidate; break; }
        }
        if (type == null) continue;
        final pool = pools[type] ?? const <LessonQuestion>[];
        for (var i = 0; i < min(entry.value, 3); i++) {
          if (pool.isNotEmpty) built.add(pool[random.nextInt(pool.length)]);
        }
      }
    }
    built.shuffle(random);
    questions = built;
  }

  Future<void> _startPractice() async {
    if (reviewOnly) {
      Navigator.pop(context);
      return;
    }
    setState(() { phase = 'quiz'; currentStage = min(2, completedPasses + 1).toInt(); _prepareQuestions(); questionIndex = 0; score = 0; selected = null; });
    await _persistProgress();
  }

  Future<void> _continueAfterResult() async {
    if (reviewOnly || completedPasses >= 2) {
      Navigator.pop(context);
      return;
    }
    setState(() { phase = 'quiz'; currentStage = completedPasses + 1; questionIndex = 0; score = 0; selected = null; _prepareQuestions(); });
    await _persistProgress();
  }

  Future<void> _reviewDayAgain() async {
    setState(() {
      reviewOnly = true;
      phase = 'learn';
      learnIndex = 0;
      lessonCardRevealed = false;
    });
  }

  Future<void> _openLessonDuringQuiz() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LearningLessonScreen(
          plan: widget.plan,
          allNouns: widget.allNouns,
          allVerbs: widget.allVerbs,
          successfulSessions: completedPasses,
          onSessionComplete: widget.onSessionComplete,
          startInReview: true,
        ),
      ),
    );
    // This screen's quiz state was never changed; redraw it when the lesson closes.
    if (mounted) setState(() {});
  }

  Future<void> _finishLessonAndContinue() async {
    if (reviewOnly) {
      Navigator.pop(context);
      return;
    }
    await _startPractice();
  }

  String _normalizeLessonAnswer(String value) => value.trim().toLowerCase()
      .replaceAll(RegExp(r'^(der|die|das)\s+'), '')
      .replaceAll('ä', 'a').replaceAll('ö', 'o').replaceAll('ü', 'u').replaceAll('ß', 'ss')
      .replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _submitTypedAnswer() async {
    if (selected != null || questions.isEmpty) return;
    final q = questions[questionIndex];
    final entered = typedAnswerController.text.trim();
    if (entered.isEmpty) return;
    final correct = _normalizeLessonAnswer(entered) == _normalizeLessonAnswer(q.answer);
    setState(() {
      selected = entered;
      if (correct) { score++; } else { wrongByType[q.type.name] = (wrongByType[q.type.name] ?? 0) + 1; }
    });
    await _persistProgress();
  }

  Future<void> _nextQuestion() async {
    typedAnswerController.clear();
    if (questionIndex + 1 >= questions.length) {
      await _finishSession();
      return;
    }
    setState(() { questionIndex++; selected = null; });
    await _persistProgress();
  }

  Future<void> _finishSession() async {
    final passed = questions.isNotEmpty && score / questions.length >= .65;
    if (!widget.masteryMode) {
      setState(() { phase = 'result'; savingResult = true; });
      final updatedCount = reviewOnly ? completedPasses : await widget.onSessionComplete(passed);
      if (!mounted) return;
      setState(() { completedPasses = updatedCount; successfulToday = successfulToday || passed; savingResult = false; });
      await _persistProgress();
    } else {
      setState(() { phase = 'result'; savingResult = false; });
    }
    await _persistProgress();
  }

  Color _optionColor(String option, int index, LessonQuestion q) {
    if (q.type == LessonQuestionType.plural) return const Color(0xFFB88716);
    if (q.type == LessonQuestionType.article) {
      if (option == 'der') return const Color(0xFF2875D0);
      if (option == 'die') return const Color(0xFFD64C59);
      if (option == 'das') return const Color(0xFF26966A);
    }
    const palette = [Color(0xFF2875D0), Color(0xFFD64C59), Color(0xFF26966A), Color(0xFFB88716)];
    return palette[index % palette.length];
  }

  @override
  void dispose() {
    typedAnswerController.dispose();
    super.dispose();
  }

  Widget build(BuildContext context) {
    if (restoringProgress) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (phase == 'learn') {
      final items = _lessonItems;
      final item = items[learnIndex];
      final isVerb = item is Map && item.containsKey('infinitive');
      final examples = (item['examples'] as List?) ?? const [];
      final example = examples.isNotEmpty && examples.first is Map ? examples.first : null;
      final word = isVerb ? item['infinitive']?.toString() ?? '' : item['word']?.toString() ?? '';
      return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
        appBar: AppBar(title: Text('روز ${widget.plan.day} · ${widget.plan.title}')),
        body: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('آموزش واژه ${learnIndex + 1} از ${items.length}', style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w700)),
          const SizedBox(height: 9), LinearProgressIndicator(value: (learnIndex + 1) / items.length, minHeight: 7, borderRadius: BorderRadius.circular(9)),
          const Spacer(),
          GestureDetector(
            onTap: () => setState(() => lessonCardRevealed = !lessonCardRevealed),
            child: Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26), child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(isVerb ? 'فلش‌کارت فعل' : 'فلش‌کارت اسم', style: const TextStyle(color: Colors.black45, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text((item['emoji']?.toString().trim().isNotEmpty ?? false) ? item['emoji'].toString() : (isVerb ? '⚡' : '📘'), style: const TextStyle(fontSize: 48)),
                const SizedBox(height: 10),
                Text(isVerb ? word : '${item['artikel'] ?? ''} $word', textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: isVerb ? kBlue : artikelColor(item['artikel']?.toString() ?? ''))),
                const SizedBox(height: 14),
                if (!lessonCardRevealed)
                  const Text('معنی و اطلاعات را حدس بزن؛ برای برگرداندن کارت لمس کن', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54))
                else ...[
                  Text(item['meaning_fa']?.toString() ?? '', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kNavy), textAlign: TextAlign.center),
                  if (!isVerb && (item['plural']?.toString() ?? '').isNotEmpty) ...[const SizedBox(height: 10), Text('جمع: ${item['plural']}', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 16, color: Colors.black54))],
                  if (isVerb && (item['partizip2']?.toString() ?? '').isNotEmpty) ...[const SizedBox(height: 10), Text('Partizip II: ${_partizipOnly(item['partizip2']?.toString() ?? '')}', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 16, color: Colors.black54))],
                  if (example != null) ...[const Divider(height: 28), Text(example['de']?.toString() ?? '', textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)), const SizedBox(height: 7), Text(example['fa']?.toString() ?? '', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))],
                  const SizedBox(height: 10), Text('موضوع: ${item['category'] ?? ''}', style: const TextStyle(fontSize: 11, color: Colors.black38)),
                ],
              ],
            ))),
          ),
          const Spacer(),
          FilledButton(onPressed: () async {
            if (!lessonCardRevealed) { setState(() => lessonCardRevealed = true); return; }
            if (learnIndex + 1 < items.length) {
              setState(() { learnIndex++; lessonCardRevealed = false; });
              await _persistProgress();
            } else {
              await _startPractice();
            }
          }, child: Text(!lessonCardRevealed ? 'نمایش پاسخ' : (learnIndex + 1 < items.length ? 'فلش‌کارت بعدی' : (reviewOnly ? 'پایان مرور' : 'پایان درس؛ شروع آزمون')))),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _finishLessonAndContinue,
            icon: Icon(reviewOnly ? Icons.check_circle_outline : Icons.skip_next_rounded),
            label: Text(reviewOnly ? 'اتمام مرور و بازگشت' : 'اتمام آموزش و رفتن به آزمون'),
          ),
        ])),
      ));
    }

    if (phase == 'result') {
      final passed = questions.isNotEmpty && score / questions.length >= .65;
      final nextCount = completedPasses;
      return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
        appBar: AppBar(title: Text(widget.masteryMode ? 'نتیجه آزمون' : 'نتیجه روز ${widget.plan.day}')),
        body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(passed ? Icons.emoji_events_rounded : Icons.replay_circle_filled_rounded, size: 78, color: passed ? const Color(0xFFE5A52E) : kOrange),
          const SizedBox(height: 14), Text(passed ? 'آفرین! خیلی خوب بود 👏' : 'نیاز به تمرین بیشتر داری', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 9), Text('امتیاز: $score از ${questions.length}', style: const TextStyle(fontSize: 18, color: kBlue, fontWeight: FontWeight.w800)),
          if (!widget.masteryMode) ...[const SizedBox(height: 10), Text('آزمون‌های موفق: ${min(nextCount, 2)} از ۲', style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 5), Text(nextCount >= 2 ? 'هر دو آزمون را با موفقیت گذراندی؛ روز بعد باز شد.' : passed ? 'آزمون ${nextCount} از ۲ با موفقیت تمام شد. آزمون بعدی را شروع کن.' : 'برای قبولی باید حداقل ۶۵٪ بگیری؛ می‌توانی همین آزمون را دوباره انجام بدهی.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))],
          const SizedBox(height: 24),
          if (!widget.masteryMode) FilledButton(onPressed: () async { if (passed) { await _continueAfterResult(); } else { await _startPractice(); } }, child: Text(passed ? (reviewOnly || nextCount >= 2 ? 'پایان روز' : 'شروع آزمون ${nextCount + 1} از ۲') : 'تکرار همین مرحله')),
          if (!widget.masteryMode) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _reviewDayAgain,
              icon: const Icon(Icons.menu_book_rounded),
              label: const Text('بازگشت به درس و مشاهده دوباره فلش‌کارت‌ها'),
            ),
          ],
          const SizedBox(height: 8), OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('بازگشت')),
        ]))),
      ));
    }

    if (questions.isEmpty) return const Scaffold(body: Center(child: Text('تمرینی برای این بخش پیدا نشد.')));
    final q = questions[questionIndex];
    final answered = selected != null;
    final articleQuestion = q.type == LessonQuestionType.article;
    final typedQuestion = q.type == LessonQuestionType.nounPluralTyped;
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(
        title: Text(widget.masteryMode ? 'چقدر بلدی؟' : 'روز ${widget.plan.day} · آزمون $currentStage از ۲'),
        actions: [
          if (!widget.masteryMode)
            IconButton(
              tooltip: 'مرور فلش‌کارت‌های درس',
              onPressed: _openLessonDuringQuiz,
              icon: const Icon(Icons.menu_book_rounded),
            ),
        ],
      ),
      body: Padding(padding: const EdgeInsets.fromLTRB(18, 12, 18, 18), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!widget.masteryMode) Row(children: [for (var i = 0; i < 2; i++) Expanded(child: Container(height: 6, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: i < completedPasses ? kGreen : i == currentStage - 1 ? kBlue : Colors.black12, borderRadius: BorderRadius.circular(8))))]),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('سؤال ${questionIndex + 1} از ${questions.length}', style: const TextStyle(fontWeight: FontWeight.w700)), Text('$score درست', style: const TextStyle(color: kGreen, fontWeight: FontWeight.w800))]),
        const SizedBox(height: 8), LinearProgressIndicator(value: (questionIndex + (answered ? 1 : 0)) / questions.length, minHeight: 7, borderRadius: BorderRadius.circular(9)),
        const Spacer(),
        Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 26), child: Column(children: [
          Text(q.instruction, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w700)),
          const SizedBox(height: 17), Text(q.prompt, textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: kNavy)),
        ]))),
        const SizedBox(height: 16),
        if (typedQuestion) ...[
          TextField(
            controller: typedAnswerController,
            enabled: !answered,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(hintText: 'مثلاً: die ...', border: OutlineInputBorder()),
            onSubmitted: (_) => _submitTypedAnswer(),
          ),
          const SizedBox(height: 10),
          if (!answered) FilledButton(onPressed: _submitTypedAnswer, child: const Text('بررسی پاسخ')),
        ],
        for (var i = 0; i < q.options.length; i++)
          Padding(padding: const EdgeInsets.only(bottom: 9), child: InkWell(
            onTap: answered ? null : () async { setState(() {
              selected = q.options[i];
              if (selected == q.answer) { score++; }
              else { wrongByType[q.type.name] = (wrongByType[q.type.name] ?? 0) + 1; }
            }); await _persistProgress(); },
            borderRadius: BorderRadius.circular(15),
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14), constraints: const BoxConstraints(minHeight: 54), decoration: BoxDecoration(
              color: answered && q.options[i] == q.answer ? kGreen.withOpacity(.12) : answered && q.options[i] == selected ? kRed.withOpacity(.10) : _optionColor(q.options[i], i, q).withOpacity(articleQuestion ? .13 : .07),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: answered && q.options[i] == q.answer ? kGreen : answered && q.options[i] == selected ? kRed : _optionColor(q.options[i], i, q).withOpacity(.48), width: 1.2),
            ), child: Text(q.options[i], textDirection: (articleQuestion || q.type == LessonQuestionType.plural || q.type == LessonQuestionType.nounPluralTyped || q.type == LessonQuestionType.verbPartizip || q.type == LessonQuestionType.verbToGerman) ? TextDirection.ltr : TextDirection.rtl, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: answered && q.options[i] == q.answer ? kGreen : _optionColor(q.options[i], i, q)))),
          )),
        if (answered) ...[
          const SizedBox(height: 5), Text((typedQuestion ? _normalizeLessonAnswer(selected ?? '') == _normalizeLessonAnswer(q.answer) : selected == q.answer) ? 'درست بود! 👏' : 'پاسخ درست: ${q.answer}', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, color: (typedQuestion ? _normalizeLessonAnswer(selected ?? '') == _normalizeLessonAnswer(q.answer) : selected == q.answer) ? kGreen : kRed)),
          const SizedBox(height: 10), FilledButton(onPressed: () async { await _nextQuestion(); }, child: Text(questionIndex + 1 == questions.length ? 'دیدن نتیجه' : 'سؤال بعدی')),
        ],
        const Spacer(),
      ])),
    ));
  }
}

class _WelcomePanel extends StatelessWidget {
  final int dueCount;
  final int currentDay;
  final int totalCount;
  final int masteredCount;
  final VoidCallback onTap;

  const _WelcomePanel({
    required this.dueCount,
    required this.currentDay,
    required this.totalCount,
    required this.masteredCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF173B83), Color(0xFF3479D7), Color(0xFF5B9BE8)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: kBlue.withOpacity(0.18),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(
                child: Text(
                  'وقتشه آلمانیت رو قوی‌تر کنی!',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    height: 1.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Icon(Icons.auto_awesome_rounded,
                  color: Color(0xFFFFD66B), size: 30),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'آماده‌ای؟ روز $currentDay از مسیر یادگیری را ادامه بده؛ آموزش و تمرین کنار هم.',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LinearProgressIndicator(
                    value: totalCount == 0
                        ? 0
                        : masteredCount.clamp(0, totalCount) / totalCount,
                    minHeight: 7,
                    backgroundColor: Colors.white24,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(Color(0xFFFFD66B)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$masteredCount از $totalCount روز تکمیل‌شده',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onTap,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withOpacity(0.16),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('شروع یادگیری'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.black.withOpacity(0.045)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
                fontSize: 19, fontWeight: FontWeight.w800, color: kNavy),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionHeading({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.w800, color: kNavy)),
        const SizedBox(height: 3),
        Text(subtitle,
            style: const TextStyle(fontSize: 12, color: Colors.black54)),
      ],
    );
  }
}

class _MainCategoryCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String count;
  final int due;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _MainCategoryCard({
    required this.title,
    required this.subtitle,
    required this.count,
    required this.due,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.11),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(icon, color: color, size: 27),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style:
                          const TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 7,
                      children: [
                        _SmallTag(text: count, color: color),
                        _SmallTag(
                          text: '$due آماده مرور',
                          color: due == 0 ? kGreen : kOrange,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded,
                  color: Colors.black38, size: 26),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallTag extends StatelessWidget {
  final String text;
  final Color color;

  const _SmallTag({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
            color: color, fontSize: 10, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _QuizTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuizTile({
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
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.11),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: color, size: 23),
              ),
              const SizedBox(height: 9),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(subtitle,
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(fontSize: 11, color: Colors.black54)),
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
  final Map<String, SrsCard> srsCards;
  final Future<void> Function(String id, ReviewRating rating) onReview;

  const CategoryScreen({
    super.key,
    required this.title,
    required this.items,
    required this.isVerb,
    required this.srsCards,
    required this.onReview,
  });

  @override
  Widget build(BuildContext context) {
    final categories = items
        .where((e) => e is Map && e['category'] != null)
        .map((e) => e['category'].toString())
        .toSet()
        .toList()
      ..sort();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: categories.isEmpty
            ? const _EmptyState(
                icon: Icons.folder_open_rounded,
                title: 'دسته‌ای برای نمایش وجود ندارد',
                subtitle: 'اطلاعات فایل واژگان را بررسی کن.',
              )
            : GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.08,
                ),
                itemCount: categories.length,
                itemBuilder: (context, index) {
                  final category = categories[index];
                  final categoryItems = items
                      .where((e) => e['category'].toString() == category)
                      .toList();
                  final reviewedDue = categoryItems.where((e) {
                    final id = e['id']?.toString() ?? '';
                    return id.isNotEmpty && srsCards.containsKey(id) &&
                        _isItemDue(id, srsCards);
                  }).length;
                  final unseen = categoryItems.where((e) {
                    final id = e['id']?.toString() ?? '';
                    return id.isNotEmpty && !srsCards.containsKey(id);
                  }).length;
                  final categoryIsVerb = categoryItems.isNotEmpty &&
                      categoryItems.first is Map &&
                      (categoryItems.first as Map).containsKey('infinitive');
                  final due = reviewedDue + min(
                    unseen,
                    _remainingNewSlots(srsCards, verbs: categoryIsVerb),
                  );
                  final mastered = categoryItems.where((e) {
                    final id = e['id']?.toString() ?? '';
                    return srsCards[id]?.graduated == true;
                  }).length;

                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => VocabularyListScreen(
                            category: category,
                            items: categoryItems,
                            isVerb: isVerb,
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              isVerb ? Icons.bolt_rounded : Icons.menu_book_rounded,
                              color: isVerb ? kBlue : kGreen,
                              size: 27,
                            ),
                            const SizedBox(height: 9),
                            Text(
                              category,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 7),
                            Text('${categoryItems.length} کارت',
                                style: const TextStyle(
                                    color: Colors.black54, fontSize: 11)),
                            const SizedBox(height: 8),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 5,
                              runSpacing: 5,
                              children: [
                                _SmallTag(
                                  text: due == 0 ? 'فعلاً موعدی نیست' : '$due نوبت مرور',
                                  color: due == 0 ? kGreen : kOrange,
                                ),
                                if (mastered > 0)
                                  _SmallTag(
                                    text: '$mastered تثبیت‌شده',
                                    color: kBlue,
                                  ),
                              ],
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
  final Map<String, SrsCard> srsCards;
  final Future<void> Function(String id, ReviewRating rating) onReview;

  const FlashcardScreen({
    super.key,
    required this.category,
    required this.items,
    required this.isVerb,
    required this.srsCards,
    required this.onReview,
  });

  @override
  State<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<FlashcardScreen> {
  bool showBack = false;
  bool saving = false;
  bool reviewAllMode = false;
  bool graduatedOnly = false;
  late List<dynamic> queue;
  int knownCount = 0;
  int hardCount = 0;
  int againCount = 0;
  int sessionTotal = 0;

  @override
  void initState() {
    super.initState();
    _resetQueue();
  }

  List<dynamic> _makeQueue() {
    if (graduatedOnly) {
      return widget.items.where((item) {
        final id = item['id']?.toString() ?? '';
        return widget.srsCards[id]?.graduated == true;
      }).toList();
    }
    if (reviewAllMode) return List<dynamic>.from(widget.items);
    final due = widget.items.where((item) {
      final id = item['id']?.toString() ?? '';
      return id.isNotEmpty &&
          widget.srsCards.containsKey(id) &&
          _isItemDue(id, widget.srsCards);
    }).toList();
    final unseen = widget.items.where((item) {
      final id = item['id']?.toString() ?? '';
      return id.isNotEmpty && !widget.srsCards.containsKey(id);
    }).toList();
    final newVerbs = unseen.where((item) =>
        item is Map && item.containsKey('infinitive')).toList();
    final newNouns = unseen.where((item) =>
        item is Map && !item.containsKey('infinitive')).toList();
    final newToday = <dynamic>[
      ...newVerbs.take(_remainingNewSlots(widget.srsCards, verbs: true)),
      ...newNouns.take(_remainingNewSlots(widget.srsCards, verbs: false)),
    ];
    // Previously learned, due cards are reviewed before today's new cards.
    due.sort((a, b) {
      final aDue = widget.srsCards[a['id']?.toString()]?.dueAtMs ?? 0;
      final bDue = widget.srsCards[b['id']?.toString()]?.dueAtMs ?? 0;
      return aDue.compareTo(bDue);
    });
    return [...due, ...newToday];
  }

  void _resetQueue() {
    queue = _makeQueue();
    sessionTotal = queue.length;
    showBack = false;
    knownCount = 0;
    hardCount = 0;
    againCount = 0;
  }

  void _changeFilter({bool all = false, bool mastered = false}) {
    setState(() {
      reviewAllMode = all;
      graduatedOnly = mastered;
      _resetQueue();
    });
  }

  Future<void> _answer(ReviewRating rating) async {
    if (saving || queue.isEmpty) return;
    setState(() => saving = true);
    final item = queue.first;
    final id = item['id'].toString();

    try {
      final shouldUpdateSchedule = !reviewAllMode &&
          _isItemDue(id, widget.srsCards);
      if (shouldUpdateSchedule) {
        await widget.onReview(id, rating);
      }
    } finally {
      if (!mounted) return;
      setState(() {
        switch (rating) {
          case ReviewRating.again:
            againCount++;
            break;
          case ReviewRating.hard:
            hardCount++;
            break;
          case ReviewRating.good:
            knownCount++;
            break;
        }
        // A card is shown once per session. "Again" schedules a short retry
        // for later instead of looping immediately in the same queue.
        queue.removeAt(0);
        showBack = false;
        saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final finished = queue.isEmpty;
    final currentItem = finished ? null : queue.first;
    final completed = knownCount + hardCount + againCount;
    final progress = sessionTotal == 0 ? 0.0 : completed / sessionTotal;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.category),
          actions: [
            if (!finished)
              Padding(
                padding: const EdgeInsets.only(left: 14),
                child: Center(
                  child: Text('$completed/$sessionTotal',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('موعد مرور'),
                      selected: !reviewAllMode && !graduatedOnly,
                      onSelected: (_) => _changeFilter(),
                    ),
                    const SizedBox(width: 7),
                    ChoiceChip(
                      label: const Text('همه کارت‌ها'),
                      selected: reviewAllMode,
                      onSelected: (_) => _changeFilter(all: true),
                    ),
                    const SizedBox(width: 7),
                    ChoiceChip(
                      label: const Text('تثبیت‌شده‌ها'),
                      selected: graduatedOnly,
                      onSelected: (_) => _changeFilter(mastered: true),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (finished)
                Expanded(
                  child: _SrsSessionComplete(
                    known: knownCount,
                    hard: hardCount,
                    again: againCount,
                    onRestart: () => setState(_resetQueue),
                  ),
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 6,
                          backgroundColor: const Color(0xFFE6EAF1),
                          color: kBlue,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _SmallTag(
                      text: _stageLabel(widget.srsCards[currentItem['id']?.toString()]),
                      color: kBlue,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      if (!saving) setState(() => showBack = !showBack);
                    },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Card(
                        key: ValueKey('${_itemId(currentItem)}-$showBack'),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(22),
                          child: showBack
                              ? _buildBack(currentItem)
                              : _buildFront(currentItem),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (!showBack)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => setState(() => showBack = true),
                      icon: const Icon(Icons.visibility_rounded),
                      label: const Text('اول جواب را از حافظه به یاد بیاور، بعد نمایش بده'),
                    ),
                  )
                else ...[
                  const Text(
                    'چقدر راحت جواب را به یاد آوردی؟',
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: saving ? null : () => _answer(ReviewRating.again),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: kRed,
                            minimumSize: const Size(0, 52),
                            side: BorderSide(color: kRed.withOpacity(0.45)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          child: const Text('یادم نیامد'),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: saving ? null : () => _answer(ReviewRating.hard),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: kOrange,
                            minimumSize: const Size(0, 52),
                            side: BorderSide(color: kOrange.withOpacity(0.55)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          child: const Text('با سختی یادم آمد'),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: FilledButton(
                          onPressed: saving ? null : () => _answer(ReviewRating.good),
                          style: FilledButton.styleFrom(
                            backgroundColor: kGreen,
                            minimumSize: const Size(0, 52),
                          ),
                          child: const Text('راحت یادم آمد'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVisual(dynamic item) {
    final imageUrl = (item['image_url'] as String? ?? '').trim();
    final emoji = (item['emoji'] as String? ?? '').trim();
    if (imageUrl.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 15),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(
            imageUrl,
            height: 118,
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
      height: 100,
      width: 125,
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        color: kBlue.withOpacity(0.07),
        borderRadius: BorderRadius.circular(22),
      ),
      alignment: Alignment.center,
      child: Text(
        emoji.isNotEmpty ? emoji : '📘',
        style: const TextStyle(fontSize: 49),
      ),
    );
  }

  Widget _buildFront(dynamic item) {
    final isVerb = item is Map && item.containsKey('infinitive');
    final color = isVerb ? kBlue : kNavy;
    final word = isVerb ? item['infinitive'] : item['word'];

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildVisual(item),
        Text(
          word?.toString() ?? '—',
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.w800, color: color),
        ),
        const SizedBox(height: 20),
        Text(
          isVerb
              ? 'معنی فارسی و Partizip II را در ذهنت بازیابی کن'
              : 'معنی فارسی، آرتیکل و شکل جمع را در ذهنت بازیابی کن',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.black45, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildBack(dynamic item) {
    final isVerb = item is Map && item.containsKey('infinitive');
    final examples = (item['examples'] as List<dynamic>?) ?? [];
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            item['meaning_fa']?.toString() ?? 'ترجمه ثبت نشده',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 25, fontWeight: FontWeight.w800, color: kBlue),
          ),
          if (!isVerb && (item['artikel'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('آرتیکل: ${item['artikel']}',
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: artikelColor(item['artikel'].toString()),
                )),
          ],
          if (!isVerb && (item['plural'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('جمع: ${item['plural']}',
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.black54)),
          ],
          if (isVerb) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: kBlue.withOpacity(0.07),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Text(
                'Partizip II: ${item['partizip2'] ?? '—'}',
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            if (examples.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('مثال‌ها',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 9),
              for (final example in examples)
                if (example is Map)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F7FA),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(example['de']?.toString() ?? '',
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 5),
                        Text(example['fa']?.toString() ?? '',
                            style: const TextStyle(
                                fontSize: 13, color: Colors.black87)),
                      ],
                    ),
                  ),
            ],
          ],
          if (!isVerb && examples.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text('جمله نمونه', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 9),
            for (final example in examples)
              if (example is Map)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF5F7FA), borderRadius: BorderRadius.circular(13)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(example['de']?.toString() ?? '', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Text(example['fa']?.toString() ?? '', style: const TextStyle(fontSize: 13, color: Colors.black87)),
                  ]),
                ),
          ],
          if (isVerb && (item['praesens'] is Map)) ...[
            const SizedBox(height: 14),
            const Text('صرف زمان حال (Präsens)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            for (final pronoun in ['ich','du','er/sie/es','wir','ihr','sie/Sie'])
              Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('$pronoun  —  ${item['praesens'][pronoun]}', textDirection: TextDirection.ltr, textAlign: TextAlign.center)),
          ],
          if (isVerb && (item['object_case_fa'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: kOrange.withOpacity(0.08), borderRadius: BorderRadius.circular(12)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('حالت دستوری: ${item['object_case']}', textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(item['object_case_fa'].toString()),
              if (item['case_example'] is Map) ...[
                const SizedBox(height: 5),
                Text(item['case_example']['de'].toString(), textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(item['case_example']['fa'].toString()),
              ],
            ])),
          ],
        ],
      ),
    );
  }
}

class _SrsSessionComplete extends StatelessWidget {
  final int known;
  final int hard;
  final int again;
  final VoidCallback onRestart;

  const _SrsSessionComplete({
    required this.known,
    required this.hard,
    required this.again,
    required this.onRestart,
  });

  @override
  Widget build(BuildContext context) {
    final total = known + hard + again;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                  color: kGreen.withOpacity(0.1), shape: BoxShape.circle),
              child: const Icon(Icons.emoji_events_rounded,
                  color: kGreen, size: 48),
            ),
            const SizedBox(height: 16),
            const Text('مرور امروز تمام شد',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
              '$total کارت بررسی شد؛ $known پاسخ آسان، $hard پاسخ سخت و $again واژه نیازمند تکرار داشت.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, height: 1.7),
            ),
            const SizedBox(height: 10),
            const Text(
              'واژه‌هایی که «یادم نیامد» زدی، حدود ۱۰ دقیقه دیگر دوباره موعد مرور می‌گیرند.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black45, fontSize: 12, height: 1.6),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRestart,
              icon: const Icon(Icons.replay_rounded),
              label: const Text('تازه‌سازی فهرست مرور'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: Colors.black26),
            const SizedBox(height: 12),
            Text(title,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54)),
          ],
        ),
      ),
    );
  }
}

enum QuizMode { nounArtikel, nounPlural, nounDeToFa, verbDeToFa, verbFaToDe, verbPartizip, verbConjugation, verbObjectCase }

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
  final Random random = Random();
  late List<dynamic> questions;
  int current = 0;
  int score = 0;
  String? selectedOption;
  List<String> options = [];
  String correctAnswer = '';
  String currentPronoun = 'ich';
  static const List<String> pronounsForQuiz = ['ich','du','er/sie/es','wir','ihr','sie/Sie'];

  @override
  void initState() {
    super.initState();
    questions = List<dynamic>.from(widget.items)..shuffle(random);
    if (questions.length > 15) {
      questions = questions.take(15).toList();
    }
    _prepareQuestion();
  }

  void _prepareQuestion() {
    if (questions.isEmpty || current >= questions.length) return;
    final item = questions[current];

    String answer;
    Iterable<String> candidates;

    switch (widget.mode) {
      case QuizMode.nounArtikel:
        answer = item['artikel']?.toString() ?? '';
        candidates = const ['der', 'die', 'das'];
        break;
      case QuizMode.nounPlural:
        answer = item['plural']?.toString() ?? '';
        candidates = widget.items
            .map((e) => e['plural']?.toString() ?? '')
            .where((value) => value.isNotEmpty && value != answer);
        break;
      case QuizMode.nounDeToFa:
        answer = item['meaning_fa']?.toString() ?? '';
        candidates = widget.items
            .map((e) => e['meaning_fa']?.toString() ?? '')
            .where((value) => value.isNotEmpty && value != answer);
        break;
      case QuizMode.verbDeToFa:
        answer = item['meaning_fa']?.toString() ?? '';
        candidates = widget.items
            .map((e) => e['meaning_fa']?.toString() ?? '')
            .where((value) => value.isNotEmpty && value != answer);
        break;
      case QuizMode.verbFaToDe:
        answer = item['infinitive']?.toString() ?? '';
        candidates = widget.items
            .map((e) => e['infinitive']?.toString() ?? '')
            .where((value) => value.isNotEmpty && value != answer);
        break;
      case QuizMode.verbPartizip:
        answer = item['partizip2']?.toString() ?? '';
        candidates = widget.items.map((e) => e['partizip2']?.toString() ?? '').where((value) => value.isNotEmpty && value != answer);
        break;
      case QuizMode.verbConjugation:
        final conjugation = Map<String, dynamic>.from(item['praesens'] as Map);
        final pronoun = pronounsForQuiz[random.nextInt(pronounsForQuiz.length)];
        currentPronoun = pronoun;
        answer = conjugation[pronoun]?.toString() ?? '';
        candidates = widget.items.expand((e) => (e['praesens'] as Map).values.map((v) => v.toString())).where((value) => value.isNotEmpty && value != answer);
        break;
      case QuizMode.verbObjectCase:
        answer = item['object_case']?.toString() ?? '';
        candidates = const ['Dativ','Akkusativ','Dativ + Akkusativ'].where((value) => value != answer);
        break;
    }

    correctAnswer = answer;
    final wrongOptions = candidates.toSet().toList()..shuffle(random);
    options = <String>[answer, ...wrongOptions.take(3)]..shuffle(random);
  }

  void _pick(String option) {
    if (selectedOption != null) return;
    setState(() {
      selectedOption = option;
      if (option == correctAnswer) score++;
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
          body: const _EmptyState(
            icon: Icons.quiz_outlined,
            title: 'سوالی برای این آزمون وجود ندارد',
            subtitle: 'اطلاعات این بخش را در فایل واژگان بررسی کن.',
          ),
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
                const Icon(Icons.emoji_events_rounded,
                    size: 76, color: Color(0xFFE5A52E)),
                const SizedBox(height: 15),
                const Text('آزمون به پایان رسید',
                    style:
                        TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(
                  'امتیاز شما: $score از ${questions.length}',
                  style: const TextStyle(
                      fontSize: 19, color: kBlue, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 20),
                FilledButton(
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
    final questionText = switch (widget.mode) {
      QuizMode.nounArtikel || QuizMode.nounPlural || QuizMode.nounDeToFa =>
        item['word']?.toString() ?? '',
      QuizMode.verbDeToFa || QuizMode.verbPartizip => item['infinitive']?.toString() ?? '',
      QuizMode.verbFaToDe => item['meaning_fa']?.toString() ?? '',
      QuizMode.verbConjugation => '${item['infinitive']}  +  $currentPronoun',
      QuizMode.verbObjectCase => item['infinitive']?.toString() ?? '',
    };
    final germanPrompt = widget.mode != QuizMode.verbFaToDe;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('سؤال ${current + 1} از ${questions.length}',
                      style: const TextStyle(
                          color: Colors.black54,
                          fontWeight: FontWeight.w700)),
                  Text('$score پاسخ صحیح',
                      style: const TextStyle(
                          color: kGreen, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 9),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: (current + 1) / questions.length,
                  minHeight: 7,
                  backgroundColor: const Color(0xFFE5EAF2),
                  color: kBlue,
                ),
              ),
              const SizedBox(height: 22),
              Card(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 30, horizontal: 16),
                  child: Column(
                    children: [
                      Text(
                        item['emoji']?.toString() ??
                            (widget.mode == QuizMode.verbDeToFa ||
                                    widget.mode == QuizMode.verbFaToDe ||
                                    widget.mode == QuizMode.verbPartizip
                                ? '⚡'
                                : '📘'),
                        style: const TextStyle(fontSize: 43),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        questionText,
                        textDirection: germanPrompt ? TextDirection.ltr : TextDirection.rtl,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800),
                      ),
                      if (widget.mode == QuizMode.verbConjugation) ...[
                        const SizedBox(height: 8),
                        const Text('شکل درست فعل را برای این ضمیر انتخاب کن.', style: TextStyle(fontSize: 13, color: Colors.black54)),
                      ],
                      if (widget.mode == QuizMode.verbObjectCase) ...[
                        const SizedBox(height: 8),
                        const Text('این فعل معمولاً چه حالتی برای مفعول می‌گیرد؟', style: TextStyle(fontSize: 13, color: Colors.black54)),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              for (int i = 0; i < options.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _QuizOption(
                    text: options[i],
                    number: i + 1,
                    selected: selectedOption == options[i],
                    correct: options[i] == correctAnswer,
                    answered: selectedOption != null,
                    textDirection: widget.mode == QuizMode.verbDeToFa || widget.mode == QuizMode.nounDeToFa ? TextDirection.rtl : TextDirection.ltr,
                    onTap: () => _pick(options[i]),
                  ),
                ),
              if (selectedOption != null) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: selectedOption == correctAnswer ? kGreen.withOpacity(0.10) : kRed.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    selectedOption == correctAnswer ? 'آفرین! پاسخ درست بود 👏' : 'پاسخ درست: $correctAnswer',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w800, color: selectedOption == correctAnswer ? kGreen : kRed),
                  ),
                ),
              ],
              const Spacer(),
              if (selectedOption != null)
                FilledButton(
                  onPressed: _next,
                  child: Text(current == questions.length - 1
                      ? 'مشاهده نتیجه'
                      : 'سؤال بعدی'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuizOption extends StatelessWidget {
  final String text;
  final int number;
  final bool selected;
  final bool correct;
  final bool answered;
  final TextDirection textDirection;
  final VoidCallback onTap;

  const _QuizOption({
    required this.text,
    required this.number,
    required this.selected,
    required this.correct,
    required this.answered,
    required this.textDirection,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Color? background;
    Color foreground = kNavy;
    Color border = const Color(0xFFE2E7EF);

    if (answered && correct) {
      background = kGreen.withOpacity(0.10);
      foreground = kGreen;
      border = kGreen.withOpacity(0.55);
    } else if (answered && selected) {
      background = kRed.withOpacity(0.09);
      foreground = kRed;
      border = kRed.withOpacity(0.55);
    }

    return InkWell(
      onTap: answered ? null : onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: background ?? Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: foreground.withOpacity(0.09),
              child: Text('$number',
                  style: TextStyle(
                      color: foreground,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                text,
                textDirection: textDirection,
                style: TextStyle(
                    color: foreground,
                    fontSize: 16,
                    fontWeight: FontWeight.w700),
              ),
            ),
            if (answered && correct)
              const Icon(Icons.check_circle_rounded, color: kGreen)
            else if (answered && selected)
              const Icon(Icons.cancel_rounded, color: kRed),
          ],
        ),
      ),
    );
  }
}
