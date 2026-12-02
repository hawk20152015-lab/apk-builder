// اختبرني — يقرأ المحاضرات ويلخصها ويولد اختبارات ذكية.
// © عمر كريم
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'auth.dart';
import 'bank.dart';
import 'cards.dart';
import 'config.dart';
import 'i18n.dart';
import 'lecture.dart';
import 'notify.dart';
import 'onboarding.dart';
import 'settings.dart';
import 'state.dart';
import 'study.dart';
import 'subjects.dart';
import 'ui.dart';

const appVersion = '3.3.1';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await initCloud();
  } catch (_) {}
  final state = AppState();
  runApp(AppScope(state: state, child: const IkhtabirniApp()));
  state.load();
}

class IkhtabirniApp extends StatelessWidget {
  const IkhtabirniApp({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    return MaterialApp(
      title: 'Ikhtabirni',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: st.themeMode,
      locale: Locale(appLang),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: !st.loaded
          ? const _Splash()
          : (cloudEnabled ? const AuthGate(child: _Start()) : const _Start()),
    );
  }
}

/// Shows the stage picker on first run, then the main shell.
class _Start extends StatefulWidget {
  const _Start();
  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    if (st.s('onboarded') != '1' && st.subjects.isEmpty) {
      return StageSetupPage(firstRun: true, onDone: () => setState(() {}));
    }
    return const Shell();
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: Grad.main),
          child: Center(child: Icon(Icons.auto_awesome, color: Colors.white, size: 64)),
        ),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _notify());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) _notify();
  }

  Future<void> _notify() async {
    if (!mounted) return;
    final st = AppScope.read(context);
    if (st.s('notifyAsked') != '1') {
      st.settings['notifyAsked'] = '1';
      st.save();
      await Notify.requestPermission();
    }
    await Notify.reschedule(st);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(onTab: (i) => setState(() => tab = i)),
      const SubjectsPage(),
      const PlannerPage(),
      const SettingsPage(),
    ];
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.02), end: Offset.zero).animate(a), child: child),
        ),
        child: KeyedSubtree(key: ValueKey(tab), child: pages[tab]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded), label: tr('nav_home')),
          NavigationDestination(
              icon: const Icon(Icons.auto_stories_outlined), selectedIcon: const Icon(Icons.auto_stories), label: tr('nav_subjects')),
          NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined), selectedIcon: const Icon(Icons.calendar_month), label: tr('nav_plan')),
          NavigationDestination(icon: const Icon(Icons.tune_outlined), selectedIcon: const Icon(Icons.tune), label: tr('nav_settings')),
        ],
      ),
    );
  }
}

// ================================================================== home
class HomePage extends StatelessWidget {
  final ValueChanged<int> onTab;
  const HomePage({super.key, required this.onTab});

  Future<void> _pickSubjectThen(BuildContext context, void Function(Subject s) go) async {
    final st = AppScope.read(context);
    if (st.subjects.isEmpty) {
      toast(context, tr('need_subject'));
      onTab(1);
      return;
    }
    if (st.subjects.length == 1) {
      go(st.subjects.first);
      return;
    }
    final s = await sheet<Subject>(
        context,
        (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('pick_subject'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              for (final s in st.subjects)
                SoftCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  onTap: () => Navigator.pop(c, s),
                  child: Row(children: [
                    CircleAvatar(radius: 8, backgroundColor: subjectColor(s.color)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))),
                    const Icon(Icons.chevron_left_rounded),
                  ]),
                ),
            ]));
    if (s != null) go(s);
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = st.plan;
    final left = (p.monthly - st.usedMonth).clamp(0, p.monthly);
    final today = dayKey(DateTime.now());
    final todayTasks = st.tasksOn(today);
    final upcoming = st.subjects.where((s) => s.examDate != null && daysUntil(s.examDate) >= 0).toList()
      ..sort((a, b) => a.examDate!.compareTo(b.examDate!));
    final recent = [...st.lectures]..sort((a, b) => b.created.compareTo(a.created));
    final top = MediaQuery.of(context).padding.top;

    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: Container(
          padding: EdgeInsets.fromLTRB(22, top + 22, 22, 28),
          decoration: const BoxDecoration(
            gradient: Grad.main,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('hello'), style: const TextStyle(color: Colors.white70, fontSize: 14)),
                const SizedBox(height: 2),
                Text(tr('app'),
                    style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800, height: 1.2)),
                const SizedBox(height: 4),
                Text(tr('tagline'), style: const TextStyle(color: Colors.white70, fontSize: 13.5)),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  Tag(tr('plan_badge', {'p': '${st.cloud['plan_name'] ?? tr('plan_${p.key}')}'}),
                      color: Colors.white, icon: Icons.workspace_premium_outlined),
                  Tag(tr('streak_n', {'n': st.streak}),
                      color: st.activeToday ? const Color(0xFFFFD166) : Colors.white, icon: Icons.local_fire_department_rounded),
                ]),
              ]),
            ),
            Ring(
              value: p.monthly == 0 ? 0.0 : left / p.monthly,
              size: 104,
              stroke: 9,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('$left',
                    style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1)),
                Text(tr('remaining'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
              ]),
            ),
          ]),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        sliver: SliverList(
          delegate: SliverChildListDelegate([
            if ('${st.cloud['announce'] ?? ''}'.trim().isNotEmpty)
              FadeIn(
                child: SoftCard(
                  gradient: Grad.gold,
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Row(children: [
                    const Icon(Icons.campaign_rounded, color: Colors.white),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${st.cloud['announce']}', style: const TextStyle(color: Colors.white, height: 1.5))),
                  ]),
                ),
              ),
            if (st.apiKey.trim().isEmpty)
              FadeIn(
                child: SoftCard(
                  color: warnColor.withValues(alpha: 0.12),
                  onTap: st.managed ? null : () => onTab(3),
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Row(children: [
                    const Icon(Icons.key_rounded, color: warnColor),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(st.managed ? tr('service_off') : tr('no_key_warn'),
                            style: const TextStyle(color: warnColor, height: 1.4))),
                  ]),
                ),
              ),
            // quick actions
            SectionTitle(tr('quick'), icon: Icons.bolt_rounded),
            LayoutBuilder(builder: (c, box) {
              final cols = box.maxWidth > 600 ? 4 : 2;
              final items = [
                _QuickItem(Icons.note_add_outlined, tr('q_new_lecture'), tr('q_new_lecture_sub'), subjectColors[0],
                    () => _pickSubjectThen(context, (s) => openNewLecture(context, s))),
                _QuickItem(Icons.history_edu_outlined, tr('q_past'), tr('q_past_sub'), subjectColors[2],
                    () => _pickSubjectThen(context, (s) => openPastPapers(context, s))),
                _QuickItem(Icons.nights_stay_outlined, tr('q_night'), tr('q_night_sub'), subjectColors[7],
                    () => _pickSubjectThen(context, (s) => openNightReview(context, s))),
                _QuickItem(Icons.insights_outlined, tr('q_eval'), tr('q_eval_sub'), subjectColors[1],
                    () => _pickSubjectThen(context, (s) => openEvaluation(context, s))),
                _QuickItem(Icons.style_rounded, tr('q_cards'), tr('q_cards_sub', {'n': st.dueCards().length}), subjectColors[5],
                    () => st.cards.isEmpty ? toast(context, tr('no_cards')) : openReview(context, all: st.dueCards().isEmpty)),
                _QuickItem(Icons.account_balance_rounded, tr('q_bank'), tr('q_bank_sub'), subjectColors[4],
                    () => _pickSubjectThen(context, (s) => openBank(context, s))),
              ];
              return GridView.count(
                crossAxisCount: cols,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.25,
                children: [for (var i = 0; i < items.length; i++) FadeIn(index: i, child: items[i])],
              );
            }),
            const SizedBox(height: 10),
            // today
            SectionTitle(tr('today_tasks'), icon: Icons.checklist_rounded, trailing: TextButton(onPressed: () => onTab(2), child: Text(tr('nav_plan')))),
            if (todayTasks.isEmpty)
              SoftCard(
                onTap: () => onTab(2),
                child: Row(children: [
                  Icon(Icons.event_note_outlined, color: context.cs.primary),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr('no_tasks'), style: TextStyle(color: context.sub, height: 1.5))),
                ]),
              )
            else
              for (final t in todayTasks) TaskTile(task: t),
            if (upcoming.isNotEmpty) ...[
              const SizedBox(height: 10),
              SectionTitle(tr('upcoming'), icon: Icons.alarm_rounded),
              SizedBox(
                height: 118,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: upcoming.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (c, i) {
                    final s = upcoming[i];
                    final d = daysUntil(s.examDate);
                    return SizedBox(
                      width: 170,
                      child: SoftCard(
                        gradient: gradOf(subjectColor(s.color)),
                        onTap: () => openSubject(context, s),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(s.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                          const Spacer(),
                          Text(d == 0 ? tr('exam_day') : '$d',
                              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1)),
                          if (d > 0) Text(tr('days_word'), style: const TextStyle(color: Colors.white70)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
            ],
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 10),
              SectionTitle(tr('recent_lectures'), icon: Icons.auto_stories_outlined),
              for (var i = 0; i < recent.length && i < 4; i++) FadeIn(index: i, child: LectureTile(lecture: recent[i])),
            ],
            const SizedBox(height: 18),
            Center(
              child: Text('${tr('version')} $appVersion — ${tr('copyright')}',
                  style: TextStyle(color: context.sub, fontSize: 11.5)),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _QuickItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final Color color;
  final VoidCallback onTap;
  const _QuickItem(this.icon, this.title, this.sub, this.color, this.onTap);

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(gradient: gradOf(color), borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
        const Spacer(),
        Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.sub, fontSize: 12)),
      ]),
    );
  }
}

class TaskTile extends StatelessWidget {
  final StudyTask task;
  const TaskTile({super.key, required this.task});

  static const kindIcons = {
    'study': Icons.menu_book_rounded,
    'review': Icons.replay_rounded,
    'practice': Icons.quiz_rounded,
    'night': Icons.nights_stay_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final s = st.subject(task.subjectId);
    final color = subjectColor(s?.color ?? 0);
    return SoftCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: () {
        if (s == null) return;
        if (task.kind == 'night') {
          openNightReview(context, s);
        } else if (task.lectureId != null && st.lecture(task.lectureId) != null) {
          openLecture(context, st.lecture(task.lectureId)!);
        } else {
          openSubject(context, s);
        }
      },
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
          child: Icon(kindIcons[task.kind] ?? Icons.circle, color: color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(task.title,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    decoration: task.done ? TextDecoration.lineThrough : null,
                    color: task.done ? context.sub : null)),
            if (s != null) Text(s.name, style: TextStyle(color: context.sub, fontSize: 12)),
          ]),
        ),
        Checkbox(
          value: task.done,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          onChanged: (v) {
            task.done = v == true;
            if (task.done) {
              st.markActive();
            } else {
              st.touch();
            }
          },
        ),
      ]),
    );
  }
}
