import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'i18n.dart';

String newId() => '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(9999)}';

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

int daysUntil(DateTime? d) => d == null ? 9999 : dateOnly(d).difference(dateOnly(DateTime.now())).inDays;

Map<String, dynamic> asMap(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> asMapList(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

List<String> asStrList(dynamic v) =>
    v is List ? v.map((e) => '$e').where((e) => e.trim().isNotEmpty).toList() : <String>[];

// ------------------------------------------------------------------ models
class Subject {
  String id;
  String name;
  int color;
  DateTime? examDate;
  Map<String, dynamic> evaluation;
  Map<String, dynamic> night;
  Map<String, dynamic> past;
  String tag; // e.g. "السادس العلمي" when created from the curriculum

  Subject({required this.id, required this.name, this.color = 0, this.examDate, this.tag = '', Map<String, dynamic>? evaluation,
      Map<String, dynamic>? night, Map<String, dynamic>? past})
      : evaluation = evaluation ?? {},
        night = night ?? {},
        past = past ?? {};

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': color,
        'exam': examDate?.toIso8601String(),
        'evaluation': evaluation,
        'night': night,
        'past': past,
        'tag': tag,
      };

  factory Subject.fromJson(Map<String, dynamic> j) => Subject(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        color: (j['color'] ?? 0) as int,
        examDate: j['exam'] == null ? null : DateTime.tryParse('${j['exam']}'),
        evaluation: asMap(j['evaluation']),
        night: asMap(j['night']),
        past: asMap(j['past']),
        tag: '${j['tag'] ?? ''}',
      );
}

class SourceFile {
  String name;
  String kind; // pdf | image | text
  String path;
  int pages;
  int start;
  int end;
  String text;

  SourceFile({required this.name, required this.kind, this.path = '', this.pages = 1, int? start, int? end, this.text = ''})
      : start = start ?? 1,
        end = end ?? pages;

  Map<String, dynamic> toJson() =>
      {'name': name, 'kind': kind, 'path': path, 'pages': pages, 'start': start, 'end': end, 'text': text};

  factory SourceFile.fromJson(Map<String, dynamic> j) => SourceFile(
        name: '${j['name'] ?? ''}',
        kind: '${j['kind'] ?? 'text'}',
        path: '${j['path'] ?? ''}',
        pages: (j['pages'] ?? 1) as int,
        start: (j['start'] ?? 1) as int,
        end: (j['end'] ?? j['pages'] ?? 1) as int,
        text: '${j['text'] ?? ''}',
      );
}

class Lecture {
  String id;
  String subjectId;
  String title;
  DateTime created;
  List<SourceFile> sources;
  Map<String, dynamic> analysis; // title, summary, chapters, glossary
  Map<String, dynamic> visuals; // mindmap, flows, tables, chemicals, figures
  String lang;

  Lecture({required this.id, required this.subjectId, required this.title, DateTime? created, List<SourceFile>? sources,
      Map<String, dynamic>? analysis, Map<String, dynamic>? visuals, this.lang = 'auto'})
      : created = created ?? DateTime.now(),
        sources = sources ?? [],
        analysis = analysis ?? {},
        visuals = visuals ?? {};

  List<Map<String, dynamic>> get chapters => asMapList(analysis['chapters']);
  List<Map<String, dynamic>> get glossary => asMapList(analysis['glossary']);
  bool get analyzed => analysis.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject': subjectId,
        'title': title,
        'created': created.toIso8601String(),
        'sources': sources.map((s) => s.toJson()).toList(),
        'analysis': analysis,
        'visuals': visuals,
        'lang': lang,
      };

  factory Lecture.fromJson(Map<String, dynamic> j) => Lecture(
        id: '${j['id']}',
        subjectId: '${j['subject']}',
        title: '${j['title'] ?? ''}',
        created: DateTime.tryParse('${j['created']}') ?? DateTime.now(),
        sources: asMapList(j['sources']).map(SourceFile.fromJson).toList(),
        analysis: asMap(j['analysis']),
        visuals: asMap(j['visuals']),
        lang: '${j['lang'] ?? 'auto'}',
      );
}

class Exam {
  String id;
  String subjectId;
  String? lectureId;
  String title;
  String kind; // lecture | chapter | past | flash
  List<Map<String, dynamic>> questions;
  DateTime created;
  String model;

  Exam({required this.id, required this.subjectId, this.lectureId, required this.title, this.kind = 'lecture',
      List<Map<String, dynamic>>? questions, DateTime? created, this.model = ''})
      : questions = questions ?? [],
        created = created ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject': subjectId,
        'lecture': lectureId,
        'title': title,
        'kind': kind,
        'questions': questions,
        'created': created.toIso8601String(),
        'model': model,
      };

  factory Exam.fromJson(Map<String, dynamic> j) => Exam(
        id: '${j['id']}',
        subjectId: '${j['subject']}',
        lectureId: j['lecture'] == null ? null : '${j['lecture']}',
        title: '${j['title'] ?? ''}',
        kind: '${j['kind'] ?? 'lecture'}',
        questions: asMapList(j['questions']),
        created: DateTime.tryParse('${j['created']}') ?? DateTime.now(),
        model: '${j['model'] ?? ''}',
      );
}

class Attempt {
  String id;
  String examId;
  String subjectId;
  DateTime date;
  int score;
  int total;
  int seconds;
  Map<String, List<int>> chapters; // "lectureId|chapterIndex" -> [correct, total]

  Attempt({required this.id, required this.examId, required this.subjectId, DateTime? date, this.score = 0,
      this.total = 0, this.seconds = 0, Map<String, List<int>>? chapters})
      : date = date ?? DateTime.now(),
        chapters = chapters ?? {};

  double get pct => total == 0 ? 0 : score * 100 / total;

  Map<String, dynamic> toJson() => {
        'id': id,
        'exam': examId,
        'subject': subjectId,
        'date': date.toIso8601String(),
        'score': score,
        'total': total,
        'seconds': seconds,
        'chapters': chapters,
      };

  factory Attempt.fromJson(Map<String, dynamic> j) {
    final ch = <String, List<int>>{};
    asMap(j['chapters']).forEach((k, v) {
      if (v is List && v.length == 2) ch[k] = [(v[0] as num).toInt(), (v[1] as num).toInt()];
    });
    return Attempt(
      id: '${j['id']}',
      examId: '${j['exam']}',
      subjectId: '${j['subject']}',
      date: DateTime.tryParse('${j['date']}') ?? DateTime.now(),
      score: (j['score'] ?? 0) as int,
      total: (j['total'] ?? 0) as int,
      seconds: (j['seconds'] ?? 0) as int,
      chapters: ch,
    );
  }
}

class StudyTask {
  String id;
  String subjectId;
  String day;
  String kind; // study | review | practice | night
  String title;
  String? lectureId;
  int? chapter;
  bool done;

  StudyTask({required this.id, required this.subjectId, required this.day, required this.kind, required this.title,
      this.lectureId, this.chapter, this.done = false});

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject': subjectId,
        'day': day,
        'kind': kind,
        'title': title,
        'lecture': lectureId,
        'chapter': chapter,
        'done': done,
      };

  factory StudyTask.fromJson(Map<String, dynamic> j) => StudyTask(
        id: '${j['id']}',
        subjectId: '${j['subject']}',
        day: '${j['day']}',
        kind: '${j['kind'] ?? 'study'}',
        title: '${j['title'] ?? ''}',
        lectureId: j['lecture'] == null ? null : '${j['lecture']}',
        chapter: j['chapter'] as int?,
        done: j['done'] == true,
      );
}

// ------------------------------------------------------------------ plans
class PlanInfo {
  final String key;
  final int price;
  final int monthly;
  final int daily;
  const PlanInfo(this.key, this.price, this.monthly, this.daily);
}

const plans = [
  PlanInfo('free', 0, 5, 2),
  PlanInfo('student', 3000, 60, 8),
  PlanInfo('plus', 5000, 120, 15),
  PlanInfo('teacher', 12000, 300, 30),
];

const prices = {
  'claude-haiku-5-5': [0.10, 0.50],
  'claude-sonnet-5-5': [2.0, 10.0],
};

// ------------------------------------------------------------------ app state
class AppState extends ChangeNotifier {
  Map<String, dynamic> settings = {
    'theme': 'system',
    'lang': 'auto',
    'trLang': 'ar',
    'provider': 'gemini',
    'claudeKey': '',
    'claudeModel': 'claude-haiku-5-5',
    'geminiKey': '',
    'geminiModel': 'gemini-3.5-flash-lite',
    'plan': 'free',
    'school': '',
    'teacher': '',
  };
  List<Subject> subjects = [];
  List<Lecture> lectures = [];
  List<Exam> exams = [];
  List<Attempt> attempts = [];
  List<StudyTask> tasks = [];
  Map<String, dynamic> trCache = {};
  Map<String, int> usage = {};
  Map<String, num> cost = {'tin': 0, 'tout': 0, 'usd': 0, 'ops': 0};

  late Directory dir;
  File? _file;
  Timer? _saveTimer;
  bool loaded = false;

  Future<void> load() async {
    dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/ikhtabirni.json');
    try {
      if (await _file!.exists()) {
        final j = asMap(jsonDecode(await _file!.readAsString()));
        settings.addAll(asMap(j['settings']));
        subjects = asMapList(j['subjects']).map(Subject.fromJson).toList();
        lectures = asMapList(j['lectures']).map(Lecture.fromJson).toList();
        exams = asMapList(j['exams']).map(Exam.fromJson).toList();
        attempts = asMapList(j['attempts']).map(Attempt.fromJson).toList();
        tasks = asMapList(j['tasks']).map(StudyTask.fromJson).toList();
        trCache = asMap(j['tr']);
        asMap(j['usage']).forEach((k, v) => usage[k] = (v as num).toInt());
        asMap(j['cost']).forEach((k, v) => cost[k] = v as num);
      }
    } catch (_) {}
    applyLang();
    loaded = true;
    notifyListeners();
  }

  void save() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), () async {
      final data = jsonEncode({
        'settings': settings,
        'subjects': subjects.map((e) => e.toJson()).toList(),
        'lectures': lectures.map((e) => e.toJson()).toList(),
        'exams': exams.map((e) => e.toJson()).toList(),
        'attempts': attempts.map((e) => e.toJson()).toList(),
        'tasks': tasks.map((e) => e.toJson()).toList(),
        'tr': trCache,
        'usage': usage,
        'cost': cost,
      });
      try {
        await _file?.writeAsString(data);
      } catch (_) {}
    });
  }

  void touch() {
    notifyListeners();
    save();
  }

  // ---------- settings
  String s(String key) => '${settings[key] ?? ''}';

  void set(String key, dynamic value) {
    settings[key] = value;
    if (key == 'lang') applyLang();
    touch();
  }

  void applyLang() {
    final l = s('lang');
    if (l == 'auto') {
      final dev = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      appLang = dev == 'en' ? 'en' : 'ar';
    } else {
      appLang = l == 'en' ? 'en' : 'ar';
    }
  }

  ThemeMode get themeMode =>
      s('theme') == 'dark' ? ThemeMode.dark : (s('theme') == 'light' ? ThemeMode.light : ThemeMode.system);

  String get provider => s('provider');
  String get apiKey => provider == 'gemini' ? s('geminiKey') : s('claudeKey');
  String get model => provider == 'gemini' ? s('geminiModel') : s('claudeModel');
  String get cheapModel => provider == 'gemini' ? s('geminiModel') : 'claude-haiku-5-5';

  // ---------- quota
  PlanInfo get plan => plans.firstWhere((p) => p.key == s('plan'), orElse: () => plans.first);
  int get usedToday => usage[dayKey(DateTime.now())] ?? 0;
  int get usedMonth {
    final prefix = dayKey(DateTime.now()).substring(0, 7);
    var n = 0;
    usage.forEach((k, v) {
      if (k.startsWith(prefix)) n += v;
    });
    return n;
  }

  /// Returns an error message if the user cannot run an AI action now.
  String? quotaError() {
    if (apiKey.trim().isEmpty) return tr('need_key');
    if (usedMonth >= plan.monthly) return tr('quota_month', {'n': plan.monthly});
    if (usedToday >= plan.daily) return tr('quota_day', {'n': plan.daily});
    return null;
  }

  void addUsage() {
    final k = dayKey(DateTime.now());
    usage[k] = (usage[k] ?? 0) + 1;
    cost['ops'] = (cost['ops'] ?? 0) + 1;
    touch();
  }

  void addCost(String model, int tin, int tout) {
    final p = prices[model];
    cost['tin'] = (cost['tin'] ?? 0) + tin;
    cost['tout'] = (cost['tout'] ?? 0) + tout;
    if (p != null) cost['usd'] = (cost['usd'] ?? 0) + tin / 1e6 * p[0] + tout / 1e6 * p[1];
    save();
  }

  // ---------- lookups
  Subject? subject(String id) {
    for (final s in subjects) {
      if (s.id == id) return s;
    }
    return null;
  }

  Lecture? lecture(String? id) {
    if (id == null) return null;
    for (final l in lectures) {
      if (l.id == id) return l;
    }
    return null;
  }

  Exam? exam(String id) {
    for (final e in exams) {
      if (e.id == id) return e;
    }
    return null;
  }

  List<Lecture> lecturesOf(String subjectId) =>
      lectures.where((l) => l.subjectId == subjectId).toList()..sort((a, b) => b.created.compareTo(a.created));
  List<Exam> examsOf(String subjectId) =>
      exams.where((e) => e.subjectId == subjectId).toList()..sort((a, b) => b.created.compareTo(a.created));
  List<Attempt> attemptsOf(String subjectId) =>
      attempts.where((a) => a.subjectId == subjectId).toList()..sort((a, b) => a.date.compareTo(b.date));

  double? bestScore(String examId) {
    double? best;
    for (final a in attempts) {
      if (a.examId == examId && a.total > 0) best = max(best ?? 0, a.pct);
    }
    return best;
  }

  /// Rough readiness from recent attempts (0..100), null if no attempts.
  double? readiness(String subjectId) {
    final list = attemptsOf(subjectId);
    if (list.isEmpty) return null;
    final recent = list.length > 5 ? list.sublist(list.length - 5) : list;
    var c = 0, t = 0;
    for (final a in recent) {
      c += a.score;
      t += a.total;
    }
    return t == 0 ? null : c * 100 / t;
  }

  void deleteSubject(Subject s) {
    subjects.remove(s);
    final lecIds = lectures.where((l) => l.subjectId == s.id).map((l) => l.id).toSet();
    lectures.removeWhere((l) => lecIds.contains(l.id));
    exams.removeWhere((e) => e.subjectId == s.id);
    attempts.removeWhere((a) => a.subjectId == s.id);
    tasks.removeWhere((t) => t.subjectId == s.id);
    touch();
  }

  void deleteLecture(Lecture l) {
    lectures.remove(l);
    exams.removeWhere((e) => e.lectureId == l.id);
    touch();
  }

  void deleteExam(Exam e) {
    exams.remove(e);
    attempts.removeWhere((a) => a.examId == e.id);
    touch();
  }

  // ---------- study planner
  int generatePlan() {
    tasks.removeWhere((t) => !t.done);
    var count = 0;
    final today = dateOnly(DateTime.now());
    for (final s in subjects) {
      if (s.examDate == null) continue;
      final exam = dateOnly(s.examDate!);
      final days = exam.difference(today).inDays;
      if (days <= 0) continue;
      // units = chapters of every analysed lecture (or the lecture itself)
      final units = <List<dynamic>>[]; // [title, lectureId, chapter]
      for (final l in lecturesOf(s.id).reversed) {
        final ch = l.chapters;
        if (ch.isEmpty) {
          units.add([l.title, l.id, null]);
        } else {
          for (var i = 0; i < ch.length; i++) {
            units.add(['${ch[i]['title'] ?? l.title}', l.id, i]);
          }
        }
      }
      void add(DateTime d, String kind, String title, [String? lec, int? ch]) {
        tasks.add(StudyTask(id: newId(), subjectId: s.id, day: dayKey(d), kind: kind, title: title, lectureId: lec, chapter: ch));
        count++;
      }

      final night = exam.subtract(const Duration(days: 1));
      add(night, 'night', tr('task_night', {'s': s.name}));
      final studyDays = <DateTime>[];
      final hasPractice = days >= 3;
      final lastStudy = hasPractice ? exam.subtract(const Duration(days: 2)) : night;
      if (hasPractice) add(lastStudy, 'practice', tr('task_practice', {'s': s.name}));
      for (var d = today; d.isBefore(lastStudy); d = d.add(const Duration(days: 1))) {
        studyDays.add(d);
      }
      if (studyDays.isEmpty) studyDays.add(today);
      if (units.isEmpty) continue;
      // keep every 4th day for review when there is room
      final reviewDays = <DateTime>[];
      final learnDays = <DateTime>[];
      for (var i = 0; i < studyDays.length; i++) {
        if (studyDays.length > units.length + 1 && i % 4 == 3) {
          reviewDays.add(studyDays[i]);
        } else {
          learnDays.add(studyDays[i]);
        }
      }
      final perDay = (units.length / learnDays.length).ceil();
      var u = 0;
      final learned = <String>[];
      for (final d in learnDays) {
        for (var k = 0; k < perDay && u < units.length; k++, u++) {
          add(d, 'study', tr('task_study', {'t': units[u][0]}), units[u][1] as String?, units[u][2] as int?);
          learned.add('${units[u][0]}');
        }
      }
      for (final d in reviewDays) {
        final upto = learnDays.where((x) => x.isBefore(d)).length * perDay;
        final titles = learned.take(min(upto, learned.length)).toList();
        if (titles.isEmpty) continue;
        final last = titles.length > 3 ? titles.sublist(titles.length - 3) : titles;
        add(d, 'review', tr('task_review', {'t': last.join('، ')}));
      }
    }
    tasks.sort((a, b) => a.day.compareTo(b.day));
    touch();
    return count;
  }

  List<StudyTask> tasksOn(String day) => tasks.where((t) => t.day == day).toList();
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
