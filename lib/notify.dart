// تذكيرات المذاكرة (إشعارات محلية على الهاتف)  © عمر كريم
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'i18n.dart';
import 'state.dart';

class Notify {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'study',
      'تذكيرات المذاكرة',
      channelDescription: 'سلسلة المذاكرة، البطاقات، والامتحانات القادمة',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static Future<void> init() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      await _p.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      _ready = true;
    } catch (_) {}
  }

  static Future<bool> requestPermission() async {
    await init();
    try {
      final a = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await a?.requestNotificationsPermission() ?? true;
    } catch (_) {
      return false;
    }
  }

  static tz.TZDateTime _at(DateTime local) => tz.TZDateTime.from(local, tz.UTC);

  /// Re-creates every scheduled reminder from the current data.
  static Future<void> reschedule(AppState st) async {
    await init();
    if (!_ready) return;
    try {
      await _p.cancelAll();
      if (st.s('notify') == '0') return;
      final hour = int.tryParse(st.s('notifyHour')) ?? 20;
      final now = DateTime.now();

      // 1) daily study reminder (repeats every day at the chosen hour)
      var first = DateTime(now.year, now.month, now.day, hour);
      if (!first.isAfter(now)) first = first.add(const Duration(days: 1));
      final due = st.dueCards().length;
      await _p.zonedSchedule(
        id: 1,
        scheduledDate: _at(first),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: tr('n_daily_title'),
        body: due > 0 ? tr('n_daily_cards', {'n': due}) : tr('n_daily_body'),
        matchDateTimeComponents: DateTimeComponents.time,
      );

      // 2) evening before each exam + morning of the exam
      var id = 100;
      for (final s in st.subjects) {
        final d = s.examDate;
        if (d == null) continue;
        final eve = DateTime(d.year, d.month, d.day - 1, 19);
        if (eve.isAfter(now)) {
          await _p.zonedSchedule(
            id: id++,
            scheduledDate: _at(eve),
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: tr('n_exam_title', {'s': s.name}),
            body: tr('n_exam_eve'),
          );
        }
        final morning = DateTime(d.year, d.month, d.day, 7);
        if (morning.isAfter(now)) {
          await _p.zonedSchedule(
            id: id++,
            scheduledDate: _at(morning),
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: tr('n_exam_title', {'s': s.name}),
            body: tr('n_exam_day'),
          );
        }
        if (id > 400) break;
      }

      // 3) streak at risk: tomorrow evening if nothing was done (only when a streak exists)
      if (st.streak >= 2 && !st.activeToday) {
        final t = DateTime(now.year, now.month, now.day, 21, 30);
        if (t.isAfter(now)) {
          await _p.zonedSchedule(
            id: 2,
            scheduledDate: _at(t),
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: tr('n_streak_title', {'n': st.streak}),
            body: tr('n_streak_body'),
          );
        }
      }
    } catch (_) {}
  }
}
