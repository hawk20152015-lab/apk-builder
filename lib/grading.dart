import 'dart:math';

import 'i18n.dart';

final _tashkeel = RegExp('[ً-ْٰـ]');

String normalize(String s) {
  var x = s.replaceAll(_tashkeel, '').toLowerCase().trim();
  x = x.replaceAll(RegExp('[إأآا]'), 'ا');
  x = x.replaceAll('ى', 'ي').replaceAll('ة', 'ه').replaceAll('ؤ', 'و').replaceAll('ئ', 'ي');
  x = x.replaceAll(RegExp(r'^ال'), '');
  x = x.replaceAll(RegExp(r'[^\w\s؀-ۿ]'), ' ');
  return x.replaceAll(RegExp(r'\s+'), ' ').trim();
}

double _similarity(String a, String b) {
  if (a == b) return 1;
  if (a.isEmpty || b.isEmpty) return 0;
  final m = List.generate(a.length + 1, (_) => List<int>.filled(b.length + 1, 0));
  for (var i = 0; i <= a.length; i++) {
    m[i][0] = i;
  }
  for (var j = 0; j <= b.length; j++) {
    m[0][j] = j;
  }
  for (var i = 1; i <= a.length; i++) {
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      m[i][j] = [m[i - 1][j] + 1, m[i][j - 1] + 1, m[i - 1][j - 1] + cost].reduce(min);
    }
  }
  return 1 - m[a.length][b.length] / max(a.length, b.length);
}

bool fillCorrect(String user, String answer) {
  final u = normalize(user), a = normalize(answer);
  if (u.isEmpty) return false;
  if (u == a) return true;
  final uw = u.split(' '), aw = a.split(' ');
  if (aw.isNotEmpty && aw.every(uw.contains) && uw.length <= aw.length + 1) return true;
  for (final alt in a.split(RegExp(r'/|\bاو\b|\bor\b|,|،'))) {
    final t = alt.trim();
    if (t.isNotEmpty && (u == t || _similarity(u, t) >= 0.85)) return true;
  }
  return _similarity(u, a) >= 0.85;
}

/// Copies questions; optionally shuffles order and MCQ options (keeps `_i` original index and `_perm`).
List<Map<String, dynamic>> prepare(List<Map<String, dynamic>> questions, bool shuffle) {
  final rnd = Random();
  final qs = <Map<String, dynamic>>[];
  for (var k = 0; k < questions.length; k++) {
    final q = Map<String, dynamic>.from(questions[k]);
    q['_i'] = k;
    if (q['type'] == 'mcq') {
      final opts = List<String>.from(q['options'] as List);
      final perm = List<int>.generate(opts.length, (i) => i);
      if (shuffle) perm.shuffle(rnd);
      q['options'] = [for (final i in perm) opts[i]];
      q['answer'] = perm.indexOf(q['answer'] as int);
      q['_perm'] = perm;
    }
    qs.add(q);
  }
  if (shuffle) qs.shuffle(rnd);
  return qs;
}

String correctText(Map<String, dynamic> q) {
  switch (q['type']) {
    case 'mcq':
      return '${(q['options'] as List)[q['answer'] as int]}';
    case 'tf':
      return q['answer'] == true ? tr('true') : tr('false');
    default:
      return '${q['answer']}';
  }
}

bool? grade(Map<String, dynamic> q, dynamic user) {
  if (user == null) return false;
  switch (q['type']) {
    case 'mcq':
      return user == q['answer'];
    case 'tf':
      return user == q['answer'];
    case 'fill':
      return fillCorrect('$user', '${q['answer']}');
    default:
      return null; // short answers are self-graded
  }
}

const arLetters = ['أ', 'ب', 'ج', 'د', 'هـ', 'و'];
const enLetters = ['A', 'B', 'C', 'D', 'E', 'F'];

bool hasArabic(String s) => RegExp('[؀-ۿ]').hasMatch(s);
