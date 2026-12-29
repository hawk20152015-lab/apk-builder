import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'content.dart';
import 'voice.dart';

/// يوصّل الحالة والمحتوى والصوت لكل الشاشات بدون مكتبات إضافية.
class AppScope extends InheritedNotifier<AppState> {
  final AppContent content;
  final VoiceService voice;

  const AppScope({
    super.key,
    required AppState state,
    required this.content,
    required this.voice,
    required super.child,
  }) : super(notifier: state);

  AppState get state => notifier!;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  /// للاستخدام داخل الأزرار والمؤقتات (بدون إعادة بناء).
  static AppScope read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!;
}
