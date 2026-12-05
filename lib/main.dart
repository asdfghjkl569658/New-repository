import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const PlannerApp());

const navy = Color(0xFF111827);
const pastel = [
  Color(0xFFFFD1DC), Color(0xFFC9F2E3), Color(0xFFFFEBB9), Color(0xFFD9DBFF),
  Color(0xFFC2E8F7), Color(0xFFE8D6F8), Color(0xFFFFDCC0), Color(0xFFD8EEC8),
];
const strong = [
  Color(0xFFE5446D), Color(0xFF1FA67A), Color(0xFFE0A100), Color(0xFF5B61E6),
  Color(0xFF1B9CCB), Color(0xFF9B51E0), Color(0xFFF2711C), Color(0xFF4CAF50),
];
const jMonths = [
  'فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور',
  'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند',
];
const dayLetters = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

String fa(String s) {
  const en = '0123456789', fr = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(en[i], fr[i]);
  }
  return s;
}

String jDate(DateTime d) {
  final j = Jalali.fromDateTime(d);
  return '${j.formatter.wN} ${fa('${j.day}')} ${jMonths[j.month - 1]} ${fa('${j.year}')}';
}

String dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';
DateTime onlyDay(DateTime d) => DateTime(d.year, d.month, d.day);
bool sameDay(DateTime a, DateTime b) => dayKey(a) == dayKey(b);

String fmtMin(int m) {
  final h = m ~/ 60, r = m % 60;
  if (h == 0) return '${fa('$r')} دقیقه';
  if (r == 0) return '${fa('$h')} ساعت';
  return '${fa('$h')} ساعت و ${fa('$r')} دقیقه';
}

// ---------------------------------------------------------------- مدل داده

class Chapter {
  String title;
  bool done;
  Chapter(this.title, [this.done = false]);
  Map<String, dynamic> toJson() => {'t': title, 'd': done};
  factory Chapter.fromJson(Map<String, dynamic> m) => Chapter(m['t'], m['d']);
}

class Subject {
  int id;
  String name;
  int color;
  DateTime? exam;
  int goalMin;
  List<Chapter> chapters;
  Subject(this.id, this.name, this.color, this.exam, this.goalMin, this.chapters);

  double get progress => chapters.isEmpty
      ? 0
      : chapters.where((c) => c.done).length / chapters.length;

  Map<String, dynamic> toJson() => {
        'i': id, 'n': name, 'c': color, 'e': exam?.toIso8601String(),
        'g': goalMin, 'ch': chapters.map((e) => e.toJson()).toList(),
      };
  factory Subject.fromJson(Map<String, dynamic> m) => Subject(
        m['i'], m['n'], m['c'],
        m['e'] == null ? null : DateTime.parse(m['e']), m['g'],
        (m['ch'] as List).map((e) => Chapter.fromJson(e)).toList(),
      );
}

class Task {
  String title;
  int subject;
  DateTime date;
  bool done;
  Task(this.title, this.subject, this.date, [this.done = false]);
  Map<String, dynamic> toJson() =>
      {'t': title, 's': subject, 'd': date.toIso8601String(), 'x': done};
  factory Task.fromJson(Map<String, dynamic> m) =>
      Task(m['t'], m['s'], DateTime.parse(m['d']), m['x']);
}

class Habit {
  int id;
  String name;
  int color;
  List<String> days;
  Habit(this.id, this.name, this.color, this.days);

  int get streak {
    var d = onlyDay(DateTime.now());
    if (!days.contains(dayKey(d))) d = DateTime(d.year, d.month, d.day - 1);
    var n = 0;
    while (days.contains(dayKey(d))) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  Map<String, dynamic> toJson() => {'i': id, 'n': name, 'c': color, 'd': days};
  factory Habit.fromJson(Map<String, dynamic> m) =>
      Habit(m['i'], m['n'], m['c'], List<String>.from(m['d']));
}

class Data {
  List<Subject> subjects = [];
  List<Task> tasks = [];
  List<Habit> habits = [];
  Map<String, int> log = {};

  Subject? sub(int id) {
    for (final s in subjects) {
      if (s.id == id) return s;
    }
    return null;
  }

  int minutes(DateTime d, [int? id]) {
    final k = dayKey(d);
    var t = 0;
    log.forEach((key, v) {
      if (key.startsWith('$k|') && (id == null || key.endsWith('|$id'))) t += v;
    });
    return t;
  }

  DateTime get weekStart {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day - (Jalali.fromDateTime(n).weekDay - 1));
  }

  DateTime weekDay(int i) {
    final w = weekStart;
    return DateTime(w.year, w.month, w.day + i);
  }

  int weekMinutes([int? id]) {
    var t = 0;
    for (var i = 0; i < 7; i++) {
      t += minutes(weekDay(i), id);
    }
    return t;
  }

  void addMinute(int id) {
    final k = '${dayKey(DateTime.now())}|$id';
    log[k] = (log[k] ?? 0) + 1;
  }

  Map<String, dynamic> toJson() => {
        's': subjects.map((e) => e.toJson()).toList(),
        't': tasks.map((e) => e.toJson()).toList(),
        'h': habits.map((e) => e.toJson()).toList(),
        'l': log,
      };

  void load(Map<String, dynamic> m) {
    subjects = (m['s'] as List).map((e) => Subject.fromJson(e)).toList();
    tasks = (m['t'] as List).map((e) => Task.fromJson(e)).toList();
    habits = ((m['h'] as List?) ?? []).map((e) => Habit.fromJson(e)).toList();
    log = Map<String, int>.from(m['l']);
  }
}

// ---------------------------------------------------------------- ابزارهای ظاهری

class Panel extends StatelessWidget {
  final Widget child;
  final Color color;
  final EdgeInsets padding, margin;
  const Panel({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(color: Color(0x1F5B61E6), blurRadius: 16, offset: Offset(0, 6))
          ],
        ),
        child: child,
      );
}

class Bar extends StatelessWidget {
  final double value;
  final Color color;
  final Color? track;
  const Bar({super.key, required this.value, required this.color, this.track});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (c, v, _) => Container(
          height: 10,
          alignment: Alignment.centerRight,
          decoration: BoxDecoration(
              color: track ?? Colors.black.withAlpha(20),
              borderRadius: BorderRadius.circular(10)),
          child: FractionallySizedBox(
            widthFactor: v,
            child: Container(
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
      );
}

class ColorChips extends StatelessWidget {
  final int selected;
  final void Function(int) onSelect;
  const ColorChips({super.key, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < pastel.length; i++)
          GestureDetector(
            onTap: () => onSelect(i),
            child: CircleAvatar(
              radius: 15,
              backgroundColor: strong[i],
              child: selected == i
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : null,
            ),
          ),
      ]);
}

Future<DateTime?> pickJalali(BuildContext context, DateTime initial) {
  final j0 = Jalali.fromDateTime(initial);
  int y = j0.year, m = j0.month, d = j0.day;
  final now = Jalali.now().year;
  return showDialog<DateTime>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      final len = Jalali(y, m, 1).monthLength;
      if (d > len) d = len;
      return AlertDialog(
        title: const Text('انتخاب تاریخ'),
        content: Row(children: [
          Expanded(
            child: DropdownButton<int>(
              isExpanded: true,
              value: d,
              items: [
                for (var i = 1; i <= len; i++)
                  DropdownMenuItem(value: i, child: Text(fa('$i')))
              ],
              onChanged: (v) => setS(() => d = v!),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: DropdownButton<int>(
              isExpanded: true,
              value: m,
              items: [
                for (var i = 1; i <= 12; i++)
                  DropdownMenuItem(value: i, child: Text(jMonths[i - 1]))
              ],
              onChanged: (v) => setS(() => m = v!),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: DropdownButton<int>(
              isExpanded: true,
              value: y,
              items: [
                for (var i = min(y, now - 1); i <= max(y, now + 6); i++)
                  DropdownMenuItem(value: i, child: Text(fa('$i')))
              ],
              onChanged: (v) => setS(() => y = v!),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لغو')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, Jalali(y, m, d).toDateTime()),
            child: const Text('تأیید'),
          ),
        ],
      );
    }),
  );
}

// ---------------------------------------------------------------- برنامه

class PlannerApp extends StatelessWidget {
  const PlannerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'سیوندی پلنر',
        debugShowCheckedModeBanner: false,
        locale: const Locale('fa'),
        supportedLocales: const [Locale('fa')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (c, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFFEEF0FF), Color(0xFFFDF2F8), Color(0xFFEAF7FF)],
              ),
            ),
            child: child,
          ),
        ),
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF5B61E6),
          fontFamily: 'Tahoma',
          scaffoldBackgroundColor: Colors.transparent,
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: navy,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            ),
          ),
        ),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final d = Data();
  int tab = 0;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final raw = p.getString('data');
      if (raw != null) d.load(jsonDecode(raw));
      setState(() {});
    });
  }

  void change([VoidCallback? f]) {
    setState(() => f?.call());
    SharedPreferences.getInstance()
        .then((p) => p.setString('data', jsonEncode(d.toJson())));
  }

  void addSubject() {
    final name = TextEditingController();
    final goal = TextEditingController(text: '10');
    int color = d.subjects.length % pastel.length;
    DateTime? exam;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('درس جدید'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'نام درس')),
              TextField(
                  controller: goal,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'هدف مطالعه در هفته (ساعت)')),
              const SizedBox(height: 14),
              ColorChips(selected: color, onSelect: (i) => setS(() => color = i)),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(exam == null ? 'تاریخ امتحان (اختیاری)' : jDate(exam!)),
                onPressed: () async {
                  final p = await pickJalali(ctx, exam ?? DateTime.now());
                  if (p != null) setS(() => exam = p);
                },
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لغو')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                final g = (int.tryParse(goal.text) ?? 10) * 60;
                change(() => d.subjects.add(Subject(
                    DateTime.now().millisecondsSinceEpoch,
                    name.text.trim(), color, exam, g, [])));
                Navigator.pop(ctx);
              },
              child: const Text('افزودن'),
            ),
          ],
        ),
      ),
    );
  }

  void addTask([DateTime? preset]) {
    if (d.subjects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اول از تب «درس‌ها» یک درس اضافه کنید.')));
      return;
    }
    final title = TextEditingController();
    int subj = d.subjects.first.id;
    DateTime date = preset ?? DateTime.now();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('برنامه‌ی مطالعه'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: title,
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'چه کاری؟ (مثلاً حل تمرین فصل ۳)')),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: subj,
              decoration: const InputDecoration(labelText: 'درس'),
              items: [
                for (final s in d.subjects)
                  DropdownMenuItem(value: s.id, child: Text(s.name))
              ],
              onChanged: (v) => setS(() => subj = v!),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_month),
              label: Text(jDate(date)),
              onPressed: () async {
                final p = await pickJalali(ctx, date);
                if (p != null) setS(() => date = p);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لغو')),
            FilledButton(
              onPressed: () {
                if (title.text.trim().isEmpty) return;
                change(() => d.tasks.add(Task(title.text.trim(), subj, date)));
                Navigator.pop(ctx);
              },
              child: const Text('افزودن'),
            ),
          ],
        ),
      ),
    );
  }

  void addHabit() {
    final name = TextEditingController();
    int color = d.habits.length % pastel.length;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('عادت جدید'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'مثلاً: مرور روزانه‌ی ۳۰ دقیقه')),
            const SizedBox(height: 14),
            ColorChips(selected: color, onSelect: (i) => setS(() => color = i)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لغو')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                change(() => d.habits.add(Habit(
                    DateTime.now().millisecondsSinceEpoch, name.text.trim(), color, [])));
                Navigator.pop(ctx);
              },
              child: const Text('افزودن'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['سیوندی پلنر', 'پلنر هفتگی', 'هبیت ترکر', 'درس‌ها', 'تایمر مطالعه'];
    final fabs = <int, List<dynamic>>{
      0: ['کار جدید', () => addTask()],
      1: ['کار جدید', () => addTask()],
      2: ['عادت جدید', addHabit],
      3: ['درس جدید', addSubject],
    };
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 72,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titles[tab],
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: navy)),
          Text(jDate(DateTime.now()),
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
      ),
      body: IndexedStack(index: tab, children: [
        TodayPage(d: d, change: change),
        WeeklyPage(d: d, change: change, onAdd: addTask),
        HabitsPage(d: d, change: change),
        SubjectsPage(d: d, change: change),
        TimerPage(d: d, change: change),
      ]),
      floatingActionButton: fabs[tab] == null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: navy,
              foregroundColor: Colors.white,
              onPressed: fabs[tab]![1] as VoidCallback,
              icon: const Icon(Icons.add),
              label: Text(fabs[tab]![0] as String),
            ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: pastel[3],
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.school_outlined), label: 'تحصیلی'),
          NavigationDestination(icon: Icon(Icons.view_week_outlined), label: 'هفتگی'),
          NavigationDestination(icon: Icon(Icons.local_fire_department_outlined), label: 'عادت‌ها'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), label: 'درس‌ها'),
          NavigationDestination(icon: Icon(Icons.timer_outlined), label: 'تایمر'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- پلنر تحصیلی (امروز)

class TodayPage extends StatelessWidget {
  final Data d;
  final void Function([VoidCallback?]) change;
  const TodayPage({super.key, required this.d, required this.change});

  @override
  Widget build(BuildContext context) {
    final today = onlyDay(DateTime.now());
    final list = d.tasks
        .where((t) => sameDay(t.date, today) || (t.date.isBefore(today) && !t.done))
        .toList();
    final done = list.where((t) => t.done).length;
    Subject? next;
    for (final s in d.subjects) {
      if (s.exam != null &&
          !s.exam!.isBefore(today) &&
          (next == null || s.exam!.isBefore(next.exam!))) {
        next = s;
      }
    }
    return ListView(padding: const EdgeInsets.only(bottom: 100), children: [
      Container(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFF5B61E6), Color(0xFF9B51E0), Color(0xFFE5446D)]),
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(color: Color(0x665B61E6), blurRadius: 22, offset: Offset(0, 10))
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('سلام! امروز هم یک قدم جلوتر ✨',
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text('مطالعه‌ی امروز: ${fmtMin(d.minutes(DateTime.now()))}',
              style: const TextStyle(color: Colors.white)),
          if (next != null) ...[
            const SizedBox(height: 4),
            Text(
                '⏳ امتحان ${next.name}: ${fa('${next.exam!.difference(today).inDays}')} روز دیگر',
                style: const TextStyle(color: Colors.white)),
          ],
          if (list.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('${fa('$done')} از ${fa('${list.length}')} کار انجام شد',
                style: const TextStyle(color: Colors.white, fontSize: 12)),
            const SizedBox(height: 6),
            Bar(
                value: done / list.length,
                color: Colors.white,
                track: Colors.white.withAlpha(60)),
          ],
        ]),
      ),
      if (list.isEmpty)
        const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('برای امروز کاری ثبت نشده. 🌱'))),
      for (final t in list)
        Dismissible(
          key: ObjectKey(t),
          background: Container(
              margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                  color: Colors.red.shade300, borderRadius: BorderRadius.circular(24))),
          onDismissed: (_) => change(() => d.tasks.remove(t)),
          child: Panel(
            color: pastel[d.sub(t.subject)?.color ?? 0],
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(children: [
              Checkbox(
                value: t.done,
                activeColor: navy,
                shape: const CircleBorder(),
                onChanged: (v) {
                  change(() => t.done = v ?? false);
                  if (v == true) {
                    ScaffoldMessenger.of(context)
                      ..clearSnackBars()
                      ..showSnackBar(const SnackBar(
                          content: Text('🎉 آفرین! یک کار تمام شد.'),
                          duration: Duration(seconds: 1)));
                  }
                },
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.title,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          decoration: t.done ? TextDecoration.lineThrough : null)),
                  Text(
                      '${d.sub(t.subject)?.name ?? ''}${t.date.isBefore(today) ? ' • عقب‌افتاده' : ''}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------- پلنر هفتگی

class WeeklyPage extends StatelessWidget {
  final Data d;
  final void Function([VoidCallback?]) change;
  final void Function([DateTime?]) onAdd;
  const WeeklyPage({super.key, required this.d, required this.change, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    return ListView(padding: const EdgeInsets.only(bottom: 100), children: [
      for (var i = 0; i < 7; i++) _day(context, i, today),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('هدف‌های این هفته  •  مجموع ${fmtMin(d.weekMinutes())}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          if (d.subjects.isEmpty) const Text('هنوز درسی اضافه نشده.'),
          for (final s in d.subjects)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s.name}: ${fmtMin(d.weekMinutes(s.id))} از ${fmtMin(s.goalMin)}',
                    style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 4),
                Bar(
                    value: d.weekMinutes(s.id) / max(1, s.goalMin),
                    color: strong[s.color]),
              ]),
            ),
        ]),
      ),
      const Padding(
        padding: EdgeInsets.all(12),
        child: Text('برای حذف یک کار، روی آن نگه دارید.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.black45)),
      ),
    ]);
  }

  Widget _day(BuildContext context, int i, DateTime today) {
    final day = d.weekDay(i);
    final isToday = sameDay(day, today);
    final j = Jalali.fromDateTime(day);
    final tasks = d.tasks.where((t) => sameDay(t.date, day)).toList();
    return Panel(
      color: pastel[i % pastel.length],
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(j.formatter.wN,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(width: 8),
          Text('${fa('${j.day}')} ${jMonths[j.month - 1]}',
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
          if (isToday) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration:
                  BoxDecoration(color: navy, borderRadius: BorderRadius.circular(12)),
              child: const Text('امروز',
                  style: TextStyle(color: Colors.white, fontSize: 11)),
            ),
          ],
          const Spacer(),
          Text('⏱ ${fmtMin(d.minutes(day))}', style: const TextStyle(fontSize: 12)),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_circle),
            onPressed: () => onAdd(day),
          ),
        ]),
        if (tasks.isEmpty)
          const Text('بدون برنامه',
              style: TextStyle(fontSize: 12, color: Colors.black45)),
        for (final t in tasks)
          InkWell(
            onLongPress: () => change(() => d.tasks.remove(t)),
            child: Row(children: [
              Checkbox(
                value: t.done,
                activeColor: navy,
                visualDensity: VisualDensity.compact,
                onChanged: (v) => change(() => t.done = v ?? false),
              ),
              Expanded(
                child: Text('${t.title}  (${d.sub(t.subject)?.name ?? ''})',
                    style: TextStyle(
                        fontSize: 13,
                        decoration: t.done ? TextDecoration.lineThrough : null)),
              ),
            ]),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- هبیت ترکر

class HabitsPage extends StatelessWidget {
  final Data d;
  final void Function([VoidCallback?]) change;
  const HabitsPage({super.key, required this.d, required this.change});

  @override
  Widget build(BuildContext context) {
    if (d.habits.isEmpty) {
      return const Center(
          child: Padding(
        padding: EdgeInsets.all(32),
        child: Text('عادت‌های مفیدتان را اضافه کنید، مثل مرور روزانه یا خواب منظم. 🔥',
            textAlign: TextAlign.center),
      ));
    }
    final today = DateTime.now();
    return ListView(padding: const EdgeInsets.only(bottom: 100), children: [
      for (final h in d.habits)
        Dismissible(
          key: ObjectKey(h),
          background: Container(
              margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                  color: Colors.red.shade300, borderRadius: BorderRadius.circular(24))),
          onDismissed: (_) => change(() => d.habits.remove(h)),
          child: Panel(
            color: pastel[h.color],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(h.name,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
                Text('🔥 ${fa('${h.streak}')} روز',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                for (var i = 0; i < 7; i++)
                  Expanded(child: _dot(h, i, today)),
              ]),
            ]),
          ),
        ),
      const Padding(
        padding: EdgeInsets.all(12),
        child: Text('برای حذف عادت، آن را بکشید.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.black45)),
      ),
    ]);
  }

  Widget _dot(Habit h, int i, DateTime today) {
    final day = d.weekDay(i);
    final k = dayKey(day);
    final on = h.days.contains(k);
    final isToday = sameDay(day, today);
    return GestureDetector(
      onTap: () => change(() => on ? h.days.remove(k) : h.days.add(k)),
      child: Column(children: [
        Text(dayLetters[i],
            style: TextStyle(
                fontSize: 12,
                fontWeight: isToday ? FontWeight.w900 : FontWeight.normal)),
        const SizedBox(height: 4),
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? strong[h.color] : Colors.white.withAlpha(180),
            border: Border.all(color: isToday ? navy : Colors.transparent, width: 2),
          ),
          child: on ? const Icon(Icons.check, size: 18, color: Colors.white) : null,
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- درس‌ها

class SubjectsPage extends StatelessWidget {
  final Data d;
  final void Function([VoidCallback?]) change;
  const SubjectsPage({super.key, required this.d, required this.change});

  @override
  Widget build(BuildContext context) {
    if (d.subjects.isEmpty) {
      return const Center(child: Text('درس‌هایتان را اضافه کنید تا شروع کنیم. 📚'));
    }
    final today = onlyDay(DateTime.now());
    return ListView(padding: const EdgeInsets.only(bottom: 100), children: [
      for (final s in d.subjects)
        GestureDetector(
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => SubjectPage(s: s, d: d, change: change))),
          child: Panel(
            color: pastel[s.color],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(s.name,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                if (s.exam != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                        color: Colors.white.withAlpha(190),
                        borderRadius: BorderRadius.circular(14)),
                    child: Text(
                        '⏳ ${fa('${max(0, s.exam!.difference(today).inDays)}')} روز تا امتحان',
                        style: const TextStyle(fontSize: 11)),
                  ),
              ]),
              if (s.exam != null)
                Text(jDate(s.exam!),
                    style: const TextStyle(fontSize: 12, color: Colors.black54)),
              const SizedBox(height: 8),
              Text('این هفته: ${fmtMin(d.weekMinutes(s.id))}',
                  style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 8),
              Bar(value: s.progress, color: strong[s.color]),
              const SizedBox(height: 4),
              Text('پیشرفت مباحث: ${fa('${(s.progress * 100).round()}')}٪',
                  style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
    ]);
  }
}

class SubjectPage extends StatefulWidget {
  final Subject s;
  final Data d;
  final void Function([VoidCallback?]) change;
  const SubjectPage({super.key, required this.s, required this.d, required this.change});
  @override
  State<SubjectPage> createState() => _SubjectPageState();
}

class _SubjectPageState extends State<SubjectPage> {
  final ctrl = TextEditingController();

  void apply(VoidCallback f) {
    widget.change(f);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              widget.change(() {
                widget.d.subjects.remove(s);
                widget.d.tasks.removeWhere((t) => t.subject == s.id);
              });
              Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(children: [
        Panel(
          color: pastel[s.color],
          child: TextField(
            controller: ctrl,
            decoration: InputDecoration(
              labelText: 'فصل یا مبحث جدید',
              border: InputBorder.none,
              suffixIcon: IconButton(
                icon: const Icon(Icons.add_circle),
                onPressed: () {
                  if (ctrl.text.trim().isEmpty) return;
                  apply(() => s.chapters.add(Chapter(ctrl.text.trim())));
                  ctrl.clear();
                },
              ),
            ),
          ),
        ),
        for (final c in s.chapters)
          Dismissible(
            key: ObjectKey(c),
            background: Container(
                margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                    color: Colors.red.shade300, borderRadius: BorderRadius.circular(24))),
            onDismissed: (_) => apply(() => s.chapters.remove(c)),
            child: Panel(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: strong[s.color],
                value: c.done,
                title: Text(c.title,
                    style: TextStyle(
                        decoration: c.done ? TextDecoration.lineThrough : null)),
                onChanged: (v) => apply(() => c.done = v ?? false),
              ),
            ),
          ),
        const SizedBox(height: 40),
      ]),
    );
  }
}

// ---------------------------------------------------------------- تایمر

class TimerPage extends StatefulWidget {
  final Data d;
  final void Function([VoidCallback?]) change;
  const TimerPage({super.key, required this.d, required this.change});
  @override
  State<TimerPage> createState() => _TimerPageState();
}

class _TimerPageState extends State<TimerPage> {
  bool focus = true, running = false;
  int left = 25 * 60, secs = 0, sessions = 0;
  int? subj;
  Timer? timer;

  void toggle() {
    if (running) {
      timer?.cancel();
    } else {
      timer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() {
          if (left > 0) {
            left--;
            if (focus && subj != null && ++secs % 60 == 0) {
              widget.change(() => widget.d.addMinute(subj!));
            }
          } else {
            if (focus) sessions++;
            focus = !focus;
            left = (focus ? 25 : 5) * 60;
          }
        });
      });
    }
    setState(() => running = !running);
  }

  void reset() {
    timer?.cancel();
    setState(() {
      running = false;
      focus = true;
      left = 25 * 60;
      secs = 0;
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subs = widget.d.subjects;
    if (subs.isEmpty) {
      return const Center(child: Text('اول یک درس اضافه کنید. 📚'));
    }
    final cur = widget.d.sub(subj ?? -1) ?? subs.first;
    subj = cur.id;
    final total = (focus ? 25 : 5) * 60;
    final m = (left ~/ 60).toString().padLeft(2, '0');
    final s = (left % 60).toString().padLeft(2, '0');
    return Center(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 260,
            child: DropdownButtonFormField<int>(
              value: cur.id,
              decoration: const InputDecoration(
                  labelText: 'درسی که می‌خوانم',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(20)),
                      borderSide: BorderSide.none)),
              items: [
                for (final x in subs) DropdownMenuItem(value: x.id, child: Text(x.name))
              ],
              onChanged: running ? null : (v) => setState(() => subj = v),
            ),
          ),
          const SizedBox(height: 28),
          Container(
            width: 270,
            height: 270,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                    color: strong[cur.color].withAlpha(70),
                    blurRadius: 30,
                    offset: const Offset(0, 10))
              ],
            ),
            child: Stack(alignment: Alignment.center, children: [
              SizedBox(
                width: 230,
                height: 230,
                child: CircularProgressIndicator(
                  value: left / total,
                  strokeWidth: 14,
                  strokeCap: StrokeCap.round,
                  color: focus ? strong[cur.color] : strong[1],
                  backgroundColor: pastel[cur.color],
                ),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Text(focus ? 'زمان تمرکز 📖' : 'زمان استراحت ☕',
                    style: const TextStyle(fontSize: 13)),
                Text(fa('$m:$s'),
                    style: const TextStyle(
                        fontSize: 54, fontWeight: FontWeight.w800, color: navy)),
              ]),
            ]),
          ),
          const SizedBox(height: 28),
          Row(mainAxisSize: MainAxisSize.min, children: [
            FilledButton.icon(
              onPressed: toggle,
              icon: Icon(running ? Icons.pause : Icons.play_arrow),
              label: Text(running ? 'توقف' : 'شروع'),
            ),
            const SizedBox(width: 12),
            OutlinedButton(
              onPressed: reset,
              style: OutlinedButton.styleFrom(
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
              child: const Text('بازنشانی'),
            ),
          ]),
          const SizedBox(height: 18),
          Text('جلسه‌های کامل: ${fa('$sessions')}  •  مطالعه‌ی امروز: ${fmtMin(widget.d.minutes(DateTime.now()))}',
              style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 40),
        ]),
      ),
    );
  }
}
