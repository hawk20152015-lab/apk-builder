import 'dart:convert';

import 'package:flutter/services.dart';

class RoutineStep {
  final String text;
  final String icon;
  const RoutineStep(this.text, this.icon);
}

class Routine {
  final String id;
  final String title;
  final String icon;
  final List<RoutineStep> steps;
  const Routine(this.id, this.title, this.icon, this.steps);
}

class Emotion {
  final String id;
  final String name;
  final String adj;
  const Emotion(this.id, this.name, this.adj);
}

/// المحتوى كله من ملف assets/content/content.json حتى ينعدل بدون برمجة.
class AppContent {
  final Map<String, String> lines;
  final List<Routine> routines;
  final List<Emotion> emotions;

  AppContent(this.lines, this.routines, this.emotions);

  static Future<AppContent> load([AssetBundle? bundle]) async {
    final raw = await (bundle ?? rootBundle).loadString('assets/content/content.json');
    return AppContent.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  factory AppContent.fromJson(Map<String, dynamic> j) {
    final lines = (j['lines'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as String));
    final routines = (j['routines'] as List).map((r) {
      final m = r as Map<String, dynamic>;
      return Routine(
        m['id'] as String,
        m['title'] as String,
        m['icon'] as String,
        (m['steps'] as List)
            .map((s) => RoutineStep((s as Map)['text'] as String, s['icon'] as String))
            .toList(),
      );
    }).toList();
    final emotions = (j['emotions'] as List).map((e) {
      final m = e as Map<String, dynamic>;
      return Emotion(m['id'] as String, m['name'] as String, m['adj'] as String);
    }).toList();
    return AppContent(lines, routines, emotions);
  }

  String line(String key, [Map<String, String> vars = const {}]) {
    var t = lines[key] ?? key;
    vars.forEach((k, v) => t = t.replaceAll('{$k}', v));
    return t;
  }
}
