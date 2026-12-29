import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// أسماء التمارين بالعربي (للتقرير والواجهة).
const activityNames = <String, String>{
  'routine': 'الروتين المصوّر',
  'turns': 'دوري ودورك',
  'emotions': 'المشاعر',
  'focus': 'مؤقت التركيز',
  'calm': 'ركن الهدوء',
};

String _newId() =>
    '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(9999).toString().padLeft(4, '0')}';

/// الطفل يتسجل باسم مستعار فقط. لا تشخيص ولا ملف طبي.
class Child {
  final String id;
  String nickname;
  final DateTime created;
  Child(this.id, this.nickname, this.created);

  Map<String, dynamic> toJson() => {'id': id, 'nickname': nickname, 'created': created.toIso8601String()};
  factory Child.fromJson(Map<String, dynamic> j) =>
      Child(j['id'] as String, j['nickname'] as String, DateTime.parse(j['created'] as String));
}

class Session {
  final String id;
  final String childId;
  final DateTime start;
  DateTime? end;
  Session(this.id, this.childId, this.start, [this.end]);

  Map<String, dynamic> toJson() =>
      {'id': id, 'childId': childId, 'start': start.toIso8601String(), 'end': end?.toIso8601String()};
  factory Session.fromJson(Map<String, dynamic> j) => Session(
        j['id'] as String,
        j['childId'] as String,
        DateTime.parse(j['start'] as String),
        j['end'] == null ? null : DateTime.parse(j['end'] as String),
      );
}

class ActivityEvent {
  final String childId;
  final String sessionId;
  final String activity;
  final DateTime at;
  final bool completed;
  final String detail;
  ActivityEvent(this.childId, this.sessionId, this.activity, this.at, this.completed, this.detail);

  Map<String, dynamic> toJson() => {
        'childId': childId,
        'sessionId': sessionId,
        'activity': activity,
        'at': at.toIso8601String(),
        'completed': completed,
        'detail': detail,
      };
  factory ActivityEvent.fromJson(Map<String, dynamic> j) => ActivityEvent(
        j['childId'] as String,
        j['sessionId'] as String,
        j['activity'] as String,
        DateTime.parse(j['at'] as String),
        j['completed'] as bool,
        (j['detail'] ?? '') as String,
      );
}

class Note {
  final String childId;
  final DateTime at;
  final String text;
  Note(this.childId, this.at, this.text);

  Map<String, dynamic> toJson() => {'childId': childId, 'at': at.toIso8601String(), 'text': text};
  factory Note.fromJson(Map<String, dynamic> j) =>
      Note(j['childId'] as String, DateTime.parse(j['at'] as String), j['text'] as String);
}

class Settings {
  bool voiceOn;
  double speechRate;
  double volume;
  bool reduceMotion;
  Settings({this.voiceOn = true, this.speechRate = 0.42, this.volume = 0.8, this.reduceMotion = false});

  Map<String, dynamic> toJson() =>
      {'voiceOn': voiceOn, 'speechRate': speechRate, 'volume': volume, 'reduceMotion': reduceMotion};
  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        voiceOn: (j['voiceOn'] ?? true) as bool,
        speechRate: ((j['speechRate'] ?? 0.42) as num).toDouble(),
        volume: ((j['volume'] ?? 0.8) as num).toDouble(),
        reduceMotion: (j['reduceMotion'] ?? false) as bool,
      );
}

class ChildReport {
  final Child child;
  final int sessions;
  final int completed;
  final Map<String, int> perActivity;
  final List<ActivityEvent> recent;
  final List<Note> notes;
  final DateTime? lastSession;
  ChildReport(this.child, this.sessions, this.completed, this.perActivity, this.recent, this.notes, this.lastSession);
}

String fmtDate(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// كل البيانات تنحفظ على الجهاز فقط (بدون إنترنت).
class AppState extends ChangeNotifier {
  SharedPreferences? _prefs;
  List<Child> children = [];
  List<Session> sessions = [];
  List<ActivityEvent> events = [];
  List<Note> notes = [];
  Settings settings = Settings();

  Child? currentChild;
  Session? currentSession;

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      _prefs = null; // التخزين مو متاح (مثلاً بمتصفح مقفول): نشتغل بدون حفظ
      return;
    }
    List<dynamic> list(String k) {
      final s = _prefs!.getString(k);
      if (s == null || s.isEmpty) return [];
      try {
        return jsonDecode(s) as List<dynamic>;
      } catch (_) {
        return [];
      }
    }

    children = list('children').map((e) => Child.fromJson(e as Map<String, dynamic>)).toList();
    sessions = list('sessions').map((e) => Session.fromJson(e as Map<String, dynamic>)).toList();
    events = list('events').map((e) => ActivityEvent.fromJson(e as Map<String, dynamic>)).toList();
    notes = list('notes').map((e) => Note.fromJson(e as Map<String, dynamic>)).toList();
    final s = _prefs!.getString('settings');
    if (s != null) {
      try {
        settings = Settings.fromJson(jsonDecode(s) as Map<String, dynamic>);
      } catch (_) {}
    }
  }

  Future<void> _save() async {
    final p = _prefs;
    if (p == null) return;
    try {
      await p.setString('children', jsonEncode(children.map((e) => e.toJson()).toList()));
      await p.setString('sessions', jsonEncode(sessions.map((e) => e.toJson()).toList()));
      await p.setString('events', jsonEncode(events.map((e) => e.toJson()).toList()));
      await p.setString('notes', jsonEncode(notes.map((e) => e.toJson()).toList()));
      await p.setString('settings', jsonEncode(settings.toJson()));
    } catch (_) {}
  }

  Child addChild(String nickname) {
    final c = Child(_newId(), nickname.trim(), DateTime.now());
    children.add(c);
    _save();
    notifyListeners();
    return c;
  }

  void renameChild(Child c, String nickname) {
    c.nickname = nickname.trim();
    _save();
    notifyListeners();
  }

  /// حذف الطفل وكل بياناته (حق ولي الأمر).
  void deleteChild(Child c) {
    if (currentChild?.id == c.id) {
      currentChild = null;
      currentSession = null;
    }
    children.removeWhere((x) => x.id == c.id);
    sessions.removeWhere((x) => x.childId == c.id);
    events.removeWhere((x) => x.childId == c.id);
    notes.removeWhere((x) => x.childId == c.id);
    _save();
    notifyListeners();
  }

  void startSession(Child c) {
    endSession(notify: false);
    currentChild = c;
    currentSession = Session(_newId(), c.id, DateTime.now());
    sessions.add(currentSession!);
    _save();
    notifyListeners();
  }

  void endSession({bool notify = true}) {
    final s = currentSession;
    if (s != null) {
      s.end = DateTime.now();
      // جلسة بدون أي تمرين ما تنحسب
      if (!events.any((e) => e.sessionId == s.id)) {
        sessions.removeWhere((x) => x.id == s.id);
      }
    }
    currentSession = null;
    currentChild = null;
    _save();
    if (notify) notifyListeners();
  }

  void logActivity(String activity, {bool completed = true, String detail = ''}) {
    final c = currentChild;
    final s = currentSession;
    if (c == null || s == null) return;
    events.add(ActivityEvent(c.id, s.id, activity, DateTime.now(), completed, detail));
    _save();
    notifyListeners();
  }

  void addNote(String childId, String text) {
    if (text.trim().isEmpty) return;
    notes.add(Note(childId, DateTime.now(), text.trim()));
    _save();
    notifyListeners();
  }

  void updateSettings(void Function(Settings s) change) {
    change(settings);
    _save();
    notifyListeners();
  }

  ChildReport report(Child c) {
    final ev = events.where((e) => e.childId == c.id).toList()..sort((a, b) => b.at.compareTo(a.at));
    final ss = sessions.where((s) => s.childId == c.id && events.any((e) => e.sessionId == s.id)).toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    final per = <String, int>{for (final k in activityNames.keys) k: 0};
    for (final e in ev) {
      if (e.completed) per[e.activity] = (per[e.activity] ?? 0) + 1;
    }
    final ns = notes.where((n) => n.childId == c.id).toList()..sort((a, b) => b.at.compareTo(a.at));
    return ChildReport(
      c,
      ss.length,
      ev.where((e) => e.completed).length,
      per,
      ev.take(20).toList(),
      ns,
      ss.isEmpty ? null : ss.first.start,
    );
  }

  String reportText(Child c) {
    final r = report(c);
    final b = StringBuffer()
      ..writeln('تقرير: ${c.nickname}')
      ..writeln('عدد الجلسات: ${r.sessions}')
      ..writeln('التمارين المكتملة: ${r.completed}');
    if (r.lastSession != null) b.writeln('آخر جلسة: ${fmtDate(r.lastSession!)}');
    b.writeln('');
    r.perActivity.forEach((k, v) => b.writeln('${activityNames[k]}: $v'));
    b.writeln('');
    b.writeln('آخر التمارين:');
    for (final e in r.recent) {
      b.writeln('- ${fmtDate(e.at)} | ${activityNames[e.activity] ?? e.activity} | '
          '${e.completed ? 'اكتمل' : 'ما اكتمل'}${e.detail.isEmpty ? '' : ' | ${e.detail}'}');
    }
    if (r.notes.isNotEmpty) {
      b.writeln('');
      b.writeln('ملاحظات الأخصائي:');
      for (final n in r.notes) {
        b.writeln('- ${fmtDate(n.at)}: ${n.text}');
      }
    }
    b.writeln('');
    b.writeln('ملاحظة: هذا تقرير استخدام فقط، مو تقييم طبي.');
    return b.toString();
  }
}
