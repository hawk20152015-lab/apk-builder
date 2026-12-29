import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sadeeqi/app_state.dart';
import 'package:sadeeqi/content.dart';
import 'package:sadeeqi/main.dart';
import 'package:sadeeqi/voice.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _boot(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  final voice = VoiceService(state);
  late AppContent content;
  await tester.runAsync(() async {
    content = await AppContent.load();
    await state.load();
    await voice.init();
  });
  await tester.binding.setSurfaceSize(const Size(1280, 800));
  await tester.pumpWidget(SadeeqiApp(state: state, content: content, voice: voice));
  await _step(tester, 0.5);
  return state;
}

Future<void> _step(WidgetTester tester, double seconds) async {
  final n = (seconds * 10).round();
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byTooltip('رجوع'));
  await _step(tester, 1);
}

void main() {
  test('content loads with routines and emotions', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final c = await AppContent.load();
    expect(c.routines, isNotEmpty);
    expect(c.emotions.length, 4);
    expect(c.line('hello', {'name': 'علي'}), contains('علي'));
  });

  testWidgets(timeout: const Timeout(Duration(minutes: 3)), 'child picker, session, all activities open, report counts', (tester) async {
    final state = await _boot(tester);
    expect(find.text('طفل جديد'), findsOneWidget);

    final kid = state.addChild('بطل');
    await tester.pump();
    await tester.tap(find.text('بطل'));
    await _step(tester, 0.5);
    expect(find.text('إنهاء الجلسة'), findsOneWidget);

    // الروتين: نختار روتين الصبح ونخلص كل الخطوات
    await tester.tap(find.text('الروتين'));
    await _step(tester, 1);
    await tester.tap(find.text('روتين الصبح'));
    await _step(tester, 3);
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.textContaining('${i + 1}. '));
      await _step(tester, 2);
    }
    expect(find.text('روتين ثاني'), findsOneWidget);
    await tester.tap(find.text('روتين ثاني'));
    await _step(tester, 1);
    await _back(tester);

    // دوري ودورك: 5 جولات
    await tester.tap(find.text('دوري ودورك'));
    await _step(tester, 0.1);
    await _step(tester, 4);
    for (var r = 0; r < 5; r++) {
      await _step(tester, 4);
      await tester.tap(find.text('⭐'));
      await _step(tester, 3);
    }
    expect(find.text('نلعب مرة ثانية'), findsOneWidget);
    await _back(tester);

    // المشاعر: نفتح ونرجع
    await tester.tap(find.text('المشاعر'));
    await _step(tester, 5);
    expect(find.text('سهل'), findsOneWidget);
    await _back(tester);
    await _step(tester, 5);

    // التركيز: نختار دقيقتين ونخلص
    await tester.tap(find.text('التركيز'));
    await _step(tester, 1);
    await tester.tap(find.text('2 دقايق'));
    for (var i = 0; i < 190; i++) {
      await _step(tester, 1);
    }
    expect(find.text('مرة ثانية'), findsOneWidget);
    await _back(tester);

    // ركن الهدوء
    await tester.tap(find.text('ركن الهدوء'));
    for (var i = 0; i < 50; i++) {
      await _step(tester, 1);
    }
    expect(find.textContaining('عدد الأنفاس'), findsOneWidget);
    await _back(tester);
    await _step(tester, 1);

    final r = state.report(kid);
    expect(r.perActivity['routine'], 1);
    expect(r.perActivity['turns'], 1);
    expect(r.perActivity['focus'], 1);
    expect(r.perActivity['calm'], 1);
    expect(r.sessions, 1);
    expect(state.reportText(kid), contains('بطل'));

    await tester.tap(find.text('إنهاء الجلسة'));
    await _step(tester, 1);
    expect(find.text('طفل جديد'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _step(tester, 5);
  });
}
