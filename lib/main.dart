import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const PlannerApp());

const palette = [
  Colors.indigo, Colors.teal, Colors.orange, Colors.pink,
  Colors.green, Colors.purple, Colors.red, Colors.blueGrey,
];

String fa(String s) {
  const en = '0123456789', fr = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(en[i], fr[i]);
  }
  return s;
}

String jDate(DateTime d) {
  final j = Jalali.fromDateTime(d);
  return '${j.formatter.wN} ${fa('${j.day}')} ${j.formatter.mN} ${fa('${j.year}')}';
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
  int goalMin; // هدف مطالعه در هفته (دقیقه)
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

class Data {
  List<Subject> subjects = [];
  List<Task> tasks = [];
  Map<String, int> log = {}; // "تاریخ|شناسه درس" -> دقیقه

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

  int weekMinutes([int? id]) {
    var t = 0;
    for (var i = 0; i < 7; i++) {
      final d = weekStart;
      t += minutes(DateTime(d.year, d.month, d.day + i), id);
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
        'l': log,
      };
  void load(Map<String, dynamic> m) {
    subjects = (m['s'] as List).map((e) => Subject.fromJson(e)).toList();
    tasks = (m['t'] as List).map((e) => Task.fromJson(e)).toList();
    log = Map<String, int>.from(m['l']);
  }
}

class PlannerApp extends StatelessWidget {
  const PlannerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'پلنر درسی',
        debugShowCheckedModeBanner: false,
        locale: const Locale('fa'),
        supportedLocales: const [Locale('fa')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (c, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        theme: ThemeData(
            useMaterial3: true, colorSchemeSeed: Colors.indigo, fontFamily: 'Tahoma'),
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

  Future<DateTime?> pickDate(DateTime initial) => showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100));

  void addSubject() {
    final name = TextEditingController();
    final goal = TextEditingController(text: '10');
    int color = d.subjects.length % palette.length;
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
                  decoration:
                      const InputDecoration(labelText: 'هدف مطالعه در هفته (ساعت)')),
              const SizedBox(height: 12),
              Wrap(spacing: 6, children: [
                for (var i = 0; i < palette.length; i++)
                  GestureDetector(
                    onTap: () => setS(() => color = i),
                    child: CircleAvatar(
                        radius: 14,
                        backgroundColor: palette[i],
                        child: color == i
                            ? const Icon(Icons.check, size: 16, color: Colors.white)
                            : null),
                  ),
              ]),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(exam == null ? 'تاریخ امتحان (اختیاری)' : jDate(exam!)),
                onPressed: () async {
                  final p = await pickDate(exam ?? DateTime.now());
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

  void addTask() {
    if (d.subjects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اول از تب «درس‌ها» یک درس اضافه کنید.')));
      return;
    }
    final title = TextEditingController();
    int subj = d.subjects.first.id;
    DateTime date = DateTime.now();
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
                final p = await pickDate(date);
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

  @override
  Widget build(BuildContext context) {
    final titles = ['امروز', 'درس‌ها', 'تایمر', 'آمار'];
    final pages = [
      TodayPage(d: d, change: change),
      SubjectsPage(d: d, change: change),
      TimerPage(d: d, change: change),
      StatsPage(d: d),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text('${titles[tab]} • ${jDate(DateTime.now())}',
            style: const TextStyle(fontSize: 16)),
      ),
      body: pages[tab],
      floatingActionButton: tab > 1
          ? null
          : FloatingActionButton.extended(
              onPressed: tab == 0 ? addTask : addSubject,
              icon: const Icon(Icons.add),
              label: Text(tab == 0 ? 'برنامه‌ی جدید' : 'درس جدید'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today), label: 'امروز'),
          NavigationDestination(icon: Icon(Icons.menu_book), label: 'درس‌ها'),
          NavigationDestination(icon: Icon(Icons.timer), label: 'تایمر'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'آمار'),
        ],
      ),
    );
  }
}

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
    return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
      Card(
        margin: const EdgeInsets.all(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مطالعه‌ی امروز: ${fmtMin(d.minutes(DateTime.now()))}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            if (next != null) ...[
              const SizedBox(height: 6),
              Text(
                  'امتحان ${next.name}: ${fa('${next.exam!.difference(today).inDays}')} روز دیگر'),
            ],
            if (list.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('${fa('$done')} از ${fa('${list.length}')} برنامه انجام شد'),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: done / list.length, minHeight: 8),
            ],
          ]),
        ),
      ),
      if (list.isEmpty)
        const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('برای امروز برنامه‌ای ثبت نشده.'))),
      for (final t in list)
        Dismissible(
          key: ObjectKey(t),
          background: Container(color: Colors.red),
          onDismissed: (_) => change(() => d.tasks.remove(t)),
          child: ListTile(
            leading: Checkbox(
                value: t.done, onChanged: (v) => change(() => t.done = v ?? false)),
            title: Text(t.title,
                style: TextStyle(
                    decoration: t.done ? TextDecoration.lineThrough : null)),
            subtitle: Text(
                '${d.sub(t.subject)?.name ?? ''}${t.date.isBefore(today) ? ' • عقب‌افتاده' : ''}'),
            trailing: CircleAvatar(
                radius: 6,
                backgroundColor: palette[d.sub(t.subject)?.color ?? 0]),
          ),
        ),
    ]);
  }
}

class SubjectsPage extends StatelessWidget {
  final Data d;
  final void Function([VoidCallback?]) change;
  const SubjectsPage({super.key, required this.d, required this.change});

  @override
  Widget build(BuildContext context) {
    if (d.subjects.isEmpty) {
      return const Center(child: Text('درس‌هایتان را اضافه کنید تا شروع کنیم.'));
    }
    final today = onlyDay(DateTime.now());
    return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
      for (final s in d.subjects)
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: ListTile(
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => SubjectPage(s: s, d: d, change: change))),
            leading: CircleAvatar(backgroundColor: palette[s.color]),
            title: Text(s.name),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (s.exam != null)
                Text('امتحان: ${jDate(s.exam!)} (${fa('${max(0, s.exam!.difference(today).inDays)}')} روز مانده)'),
              Text('این هفته: ${fmtMin(d.weekMinutes(s.id))}'),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                  value: s.progress, color: palette[s.color], minHeight: 6),
              Text('پیشرفت مباحث: ${fa('${(s.progress * 100).round()}')}٪'),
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
      appBar: AppBar(title: Text(s.name), actions: [
        IconButton(
          icon: const Icon(Icons.delete),
          onPressed: () {
            widget.change(() {
              widget.d.subjects.remove(s);
              widget.d.tasks.removeWhere((t) => t.subject == s.id);
            });
            Navigator.pop(context);
          },
        ),
      ]),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: ctrl,
            decoration: InputDecoration(
              labelText: 'فصل یا مبحث جدید',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: const Icon(Icons.add),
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
            background: Container(color: Colors.red),
            onDismissed: (_) => apply(() => s.chapters.remove(c)),
            child: CheckboxListTile(
              value: c.done,
              title: Text(c.title),
              onChanged: (v) => apply(() => c.done = v ?? false),
            ),
          ),
      ]),
    );
  }
}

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
      return const Center(child: Text('اول یک درس اضافه کنید.'));
    }
    subj ??= subs.first.id;
    final m = (left ~/ 60).toString().padLeft(2, '0');
    final s = (left % 60).toString().padLeft(2, '0');
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 240,
          child: DropdownButtonFormField<int>(
            value: widget.d.sub(subj!) == null ? subs.first.id : subj,
            decoration: const InputDecoration(labelText: 'درسی که می‌خوانم'),
            items: [
              for (final x in subs) DropdownMenuItem(value: x.id, child: Text(x.name))
            ],
            onChanged: running ? null : (v) => setState(() => subj = v),
          ),
        ),
        const SizedBox(height: 20),
        Text(focus ? 'زمان تمرکز' : 'زمان استراحت',
            style: Theme.of(context).textTheme.titleLarge),
        Text(fa('$m:$s'),
            style: const TextStyle(fontSize: 72, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Row(mainAxisSize: MainAxisSize.min, children: [
          FilledButton.icon(
            onPressed: toggle,
            icon: Icon(running ? Icons.pause : Icons.play_arrow),
            label: Text(running ? 'توقف' : 'شروع'),
          ),
          const SizedBox(width: 12),
          OutlinedButton(onPressed: reset, child: const Text('بازنشانی')),
        ]),
        const SizedBox(height: 20),
        Text('جلسه‌های کامل: ${fa('$sessions')}'),
      ]),
    );
  }
}

class StatsPage extends StatelessWidget {
  final Data d;
  const StatsPage({super.key, required this.d});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
    final mins = days.map((x) => d.minutes(x)).toList();
    final mx = max(1, mins.reduce(max));
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('۷ روز اخیر', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 12),
      SizedBox(
        height: 170,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(fa('${mins[i]}'), style: const TextStyle(fontSize: 10)),
                Container(
                  height: 100 * mins[i] / mx + 2,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(height: 4),
                Text(Jalali.fromDateTime(days[i]).formatter.wN,
                    style: const TextStyle(fontSize: 9)),
              ]),
            ),
        ]),
      ),
      const Text('(اعداد بالای ستون‌ها بر حسب دقیقه است)',
          style: TextStyle(fontSize: 11)),
      const Divider(height: 32),
      Text('این هفته به تفکیک درس',
          style: Theme.of(context).textTheme.titleMedium),
      Text('مجموع: ${fmtMin(d.weekMinutes())}'),
      const SizedBox(height: 8),
      for (final s in d.subjects)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${s.name}: ${fmtMin(d.weekMinutes(s.id))} از ${fmtMin(s.goalMin)}'),
            const SizedBox(height: 4),
            LinearProgressIndicator(
                value: min(1, d.weekMinutes(s.id) / max(1, s.goalMin)),
                color: palette[s.color],
                minHeight: 8),
          ]),
        ),
    ]);
  }
}
