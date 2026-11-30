import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ai.dart';
import 'i18n.dart';
import 'main.dart' show TaskTile;
import 'quiz.dart';
import 'sources.dart';
import 'state.dart';
import 'subjects.dart' show editSubject;
import 'ui.dart';

String _date(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? '' : '${d.year}/${d.month}/${d.day}';
}

// ================================================================== stats
class ChapterStat {
  final String key;
  final String title;
  int correct = 0;
  int total = 0;
  ChapterStat(this.key, this.title);
  double get pct => total == 0 ? 0 : correct * 100 / total;
}

class SubjectStats {
  final List<Attempt> attempts;
  final List<ChapterStat> chapters;
  SubjectStats(this.attempts, this.chapters);

  int get totalCorrect => attempts.fold(0, (a, b) => a + b.score);
  int get totalQuestions => attempts.fold(0, (a, b) => a + b.total);
  double get accuracy => totalQuestions == 0 ? 0 : totalCorrect * 100 / totalQuestions;
  List<ChapterStat> get tested => chapters.where((c) => c.total > 0).toList();
  double get coverage => chapters.isEmpty ? 0 : tested.length * 100 / chapters.length;
  List<String> get weak => (tested.where((c) => c.pct < 60).toList()..sort((a, b) => a.pct.compareTo(b.pct)))
      .map((c) => c.title)
      .toList();
}

SubjectStats computeStats(AppState st, Subject s) {
  final atts = st.attemptsOf(s.id);
  final map = <String, ChapterStat>{};
  for (final l in st.lecturesOf(s.id).reversed) {
    final ch = l.chapters;
    for (var i = 0; i < ch.length; i++) {
      final k = '${l.id}|$i';
      map[k] = ChapterStat(k, '${ch[i]['title'] ?? ''}');
    }
  }
  for (final a in atts) {
    a.chapters.forEach((k, v) {
      final c = map[k];
      if (c != null) {
        c.correct += v[0];
        c.total += v[1];
      }
    });
  }
  return SubjectStats(atts, map.values.toList());
}

// ================================================================== past papers
class PastPapersView extends StatefulWidget {
  final Subject subject;
  const PastPapersView({super.key, required this.subject});

  @override
  State<PastPapersView> createState() => _PastPapersViewState();
}

class _PastPapersViewState extends State<PastPapersView> {
  int count = 20;

  List<SourceFile> get files => asMapList(widget.subject.past['files']).map(SourceFile.fromJson).toList();

  Future<void> _upload() async {
    final st = AppScope.read(context);
    try {
      final list = await pickSources(st, onlyExt: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'docx', 'txt']);
      if (list.isEmpty) return;
      widget.subject.past['files'] = [...files.map((f) => f.toJson()), ...list.map((f) => f.toJson())];
      st.touch();
    } catch (e) {
      if (mounted) showMessage(context, tr('read_error'), '$e');
    }
  }

  Future<void> _camera() async {
    final st = AppScope.read(context);
    final f = await takePhoto(st);
    if (f == null) return;
    widget.subject.past['files'] = [...files.map((x) => x.toJson()), f.toJson()];
    st.touch();
  }

  Future<void> _analyze() async {
    final st = AppScope.read(context);
    final err = st.quotaError();
    if (err != null) {
      showMessage(context, tr('error'), err);
      return;
    }
    final s = widget.subject;
    final res = await runBusy<Map<String, dynamic>>(context, tr('past_analyzing'), (step) async {
      final parts = await buildParts(files);
      final ctx = lectureContext(st.lecturesOf(s.id), maxChars: 20000);
      return analyzePastPapers(Ai.of(st), parts, ctx, count: count, lang: 'auto');
    });
    if (res == null) return;
    final qs = asMapList(res['questions']);
    String? examId;
    if (qs.isNotEmpty) {
      final e = Exam(
          id: newId(),
          subjectId: s.id,
          title: '${tr('past_exam')} — ${s.name}',
          kind: 'past',
          questions: qs,
          model: st.model);
      st.exams.add(e);
      examId = e.id;
    }
    s.past['analysis'] = res['analysis'];
    s.past['examId'] = examId;
    s.past['date'] = DateTime.now().toIso8601String();
    st.addUsage();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final s = widget.subject;
    final color = subjectColor(s.color);
    final a = asMap(s.past['analysis']);
    final exam = s.past['examId'] == null ? null : st.exam('${s.past['examId']}');
    final topics = asMapList(a['topics'])..sort((x, y) => ((y['weight'] ?? 0) as num).compareTo((x['weight'] ?? 0) as num));
    return ListView(padding: const EdgeInsets.all(16), children: [
      SoftCard(
        gradient: Grad.gold,
        child: Row(children: [
          const Icon(Icons.history_edu_rounded, color: Colors.white, size: 34),
          const SizedBox(width: 12),
          Expanded(child: Text(tr('past_intro'), style: const TextStyle(color: Colors.white, height: 1.55))),
        ]),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: TonalButton(label: tr('past_upload'), icon: Icons.upload_file_rounded, color: color, onTap: _upload)),
        const SizedBox(width: 8),
        TonalButton(label: tr('camera'), icon: Icons.photo_camera_outlined, color: color, onTap: _camera),
      ]),
      const SizedBox(height: 10),
      for (final f in files)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Icon(f.kind == 'pdf' ? Icons.picture_as_pdf_outlined : Icons.image_outlined, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
            IconButton(
              icon: const Icon(Icons.close_rounded, color: badColor),
              onPressed: () {
                widget.subject.past['files'] =
                    files.where((x) => x.path != f.path || x.name != f.name).map((x) => x.toJson()).toList();
                st.touch();
              },
            ),
          ]),
        ),
      if (files.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(tr('q_count', {'n': count}), style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        ChoiceWrap<int>(
            options: [(10, '10'), (20, '20'), (30, '30'), (40, '40')], selected: {count}, onTap: (v) => setState(() => count = v)),
        const SizedBox(height: 14),
        GradButton(label: tr('past_analyze'), icon: Icons.auto_awesome, gradient: Grad.gold, onTap: _analyze),
      ],
      if (a.isNotEmpty) ...[
        const SizedBox(height: 20),
        if (s.past['date'] != null)
          Text(tr('updated_at', {'d': _date('${s.past['date']}')}), style: TextStyle(color: context.sub, fontSize: 12)),
        if (exam != null) ...[
          const SizedBox(height: 10),
          GradButton(label: '${tr('start')}: ${tr('past_exam')}', icon: Icons.play_arrow_rounded, onTap: () => startQuizFlow(context, exam)),
        ],
        if (topics.isNotEmpty) ...[
          SectionTitle(tr('topics_freq'), icon: Icons.bar_chart_rounded, color: warnColor),
          SoftCard(
            child: Column(children: [
              for (final t in topics)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(child: Text('${t['topic'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
                      Text('${((t['weight'] ?? 0) as num).round()}%', style: const TextStyle(color: warnColor, fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 6),
                    Bar(value: ((t['weight'] ?? 0) as num) / 100, color: warnColor),
                    if ('${t['note'] ?? ''}'.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('${t['note']}', style: TextStyle(color: context.sub, fontSize: 12.5)),
                      ),
                  ]),
                ),
            ]),
          ),
        ],
        if ('${a['difficulty'] ?? ''}'.isNotEmpty) ...[
          SectionTitle(tr('difficulty'), icon: Icons.speed_rounded, color: badColor),
          SoftCard(child: Text('${a['difficulty']}', style: const TextStyle(height: 1.55))),
        ],
        if (asStrList(a['styles']).isNotEmpty) ...[
          SectionTitle(tr('styles'), icon: Icons.format_list_bulleted_rounded),
          SoftCard(child: BulletList(asStrList(a['styles']), icon: Icons.label_important_rounded)),
        ],
        if (asStrList(a['predicted']).isNotEmpty) ...[
          SectionTitle(tr('predicted'), icon: Icons.online_prediction_rounded, color: okColor),
          SoftCard(child: BulletList(asStrList(a['predicted']), icon: Icons.trending_up_rounded, color: okColor)),
        ],
        if (asStrList(a['tips']).isNotEmpty) ...[
          SectionTitle(tr('past_tips'), icon: Icons.tips_and_updates_outlined, color: const Color(0xFF3B82F6)),
          SoftCard(child: BulletList(asStrList(a['tips']), icon: Icons.lightbulb_rounded, color: const Color(0xFF3B82F6))),
        ],
      ],
    ]);
  }
}

// ================================================================== evaluation
class EvaluationView extends StatelessWidget {
  final Subject subject;
  const EvaluationView({super.key, required this.subject});

  Future<void> _run(BuildContext context, SubjectStats stats) async {
    final st = AppScope.read(context);
    if (stats.attempts.isEmpty) {
      toast(context, tr('eval_need'));
      return;
    }
    final err = st.quotaError();
    if (err != null) {
      showMessage(context, tr('error'), err);
      return;
    }
    final data = {
      'subject': subject.name,
      'days_to_exam': subject.examDate == null ? null : daysUntil(subject.examDate),
      'attempts': stats.attempts.length,
      'overall_accuracy_percent': stats.accuracy.round(),
      'recent_scores_percent': stats.attempts.reversed.take(10).map((a) => a.pct.round()).toList().reversed.toList(),
      'chapters': [
        for (final c in stats.chapters) {'title': c.title, 'correct': c.correct, 'questions': c.total, 'percent': c.pct.round()}
      ],
      'chapters_never_tested': stats.chapters.where((c) => c.total == 0).map((c) => c.title).toList(),
      'study_tasks_done': st.tasks.where((t) => t.subjectId == subject.id && t.done).length,
      'study_tasks_total': st.tasks.where((t) => t.subjectId == subject.id).length,
    };
    final r = await runBusy<Map<String, dynamic>>(context, tr('eval_running'), (_) => evaluateStudent(Ai.of(st), data));
    if (r == null) return;
    subject.evaluation = {'data': r, 'date': DateTime.now().toIso8601String()};
    st.addUsage();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final stats = computeStats(st, subject);
    final ev = asMap(subject.evaluation['data']);
    final color = subjectColor(subject.color);
    final trend = stats.attempts.map((a) => a.pct).toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        for (final x in [
          (tr('accuracy'), stats.attempts.isEmpty ? '—' : '${stats.accuracy.round()}%', color),
          (tr('attempts'), '${stats.attempts.length}', const Color(0xFF3B82F6)),
          (tr('coverage'), '${stats.coverage.round()}%', okColor),
        ])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Column(children: [
                  Text(x.$2, style: TextStyle(color: x.$3, fontSize: 22, fontWeight: FontWeight.w800)),
                  Text(x.$1, style: TextStyle(color: context.sub, fontSize: 12.5)),
                ]),
              ),
            ),
          ),
      ]),
      if (trend.length >= 2) ...[
        SectionTitle(tr('trend'), icon: Icons.show_chart_rounded, color: color),
        SoftCard(child: SizedBox(height: 120, child: CustomPaint(painter: _TrendPainter(trend, color), size: Size.infinite))),
      ],
      if (stats.chapters.isNotEmpty) ...[
        SectionTitle(tr('by_chapter'), icon: Icons.stacked_bar_chart_rounded, color: color),
        SoftCard(
          child: Column(children: [
            for (final c in stats.chapters)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                    Text(c.total == 0 ? '—' : '${c.pct.round()}%',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: c.total == 0 ? context.sub : (c.pct >= 75 ? okColor : (c.pct >= 50 ? warnColor : badColor)))),
                  ]),
                  const SizedBox(height: 6),
                  Bar(value: c.pct / 100, color: c.pct >= 75 ? okColor : (c.pct >= 50 ? warnColor : badColor)),
                ]),
              ),
          ]),
        ),
      ],
      const SizedBox(height: 16),
      SoftCard(
        gradient: Grad.night,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.psychology_alt_rounded, color: Colors.white, size: 30),
            const SizedBox(width: 10),
            Expanded(child: Text(tr('eval_title'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 8),
          Text(tr('eval_intro'), style: const TextStyle(color: Colors.white70, height: 1.5)),
          const SizedBox(height: 14),
          GradButton(label: tr('eval_run'), icon: Icons.auto_awesome, gradient: Grad.warm, onTap: () => _run(context, stats)),
        ]),
      ),
      if (ev.isNotEmpty) ...[
        const SizedBox(height: 16),
        _EvalResult(ev: ev, date: '${subject.evaluation['date'] ?? ''}'),
      ],
    ]);
  }
}

class _EvalResult extends StatelessWidget {
  final Map<String, dynamic> ev;
  final String date;
  const _EvalResult({required this.ev, required this.date});

  @override
  Widget build(BuildContext context) {
    final r = ev['readiness'] is num ? (ev['readiness'] as num).toDouble() : 0.0;
    final c = r >= 75 ? okColor : (r >= 50 ? warnColor : badColor);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FadeIn(
        child: SoftCard(
          child: Row(children: [
            Ring(
              value: r / 100,
              size: 96,
              stroke: 9,
              color: c,
              track: c.withValues(alpha: 0.15),
              child: Text('${r.round()}%', style: TextStyle(color: c, fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('readiness'), style: TextStyle(color: context.sub)),
                Text('${ev['level'] ?? ''}', style: TextStyle(color: c, fontSize: 20, fontWeight: FontWeight.w800)),
                if (date.isNotEmpty) Text(tr('updated_at', {'d': _date(date)}), style: TextStyle(color: context.sub, fontSize: 12)),
              ]),
            ),
          ]),
        ),
      ),
      SectionTitle(tr('verdict'), icon: Icons.gavel_rounded, color: c),
      SoftCard(child: SelectableText('${ev['verdict'] ?? ''}', style: const TextStyle(fontSize: 15.5, height: 1.65))),
      if ('${ev['warning'] ?? ''}'.trim().isNotEmpty) ...[
        const SizedBox(height: 12),
        SoftCard(
          color: badColor.withValues(alpha: 0.10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.warning_amber_rounded, color: badColor),
            const SizedBox(width: 10),
            Expanded(child: Text('${ev['warning']}', style: const TextStyle(color: badColor, height: 1.5, fontWeight: FontWeight.w600))),
          ]),
        ),
      ],
      if (asStrList(ev['strengths']).isNotEmpty) ...[
        SectionTitle(tr('strengths'), icon: Icons.thumb_up_alt_outlined, color: okColor),
        SoftCard(child: BulletList(asStrList(ev['strengths']), icon: Icons.check_circle_rounded, color: okColor)),
      ],
      if (asStrList(ev['weaknesses']).isNotEmpty) ...[
        SectionTitle(tr('weaknesses'), icon: Icons.thumb_down_alt_outlined, color: badColor),
        SoftCard(child: BulletList(asStrList(ev['weaknesses']), icon: Icons.error_rounded, color: badColor)),
      ],
      if (asStrList(ev['plan']).isNotEmpty) ...[
        SectionTitle(tr('action_plan'), icon: Icons.route_rounded),
        SoftCard(child: BulletList(asStrList(ev['plan']), icon: Icons.arrow_circle_left_rounded)),
      ],
    ]);
  }
}

class _TrendPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  _TrendPainter(this.values, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final vs = values.length > 12 ? values.sublist(values.length - 12) : values;
    if (vs.length < 2) return;
    final dx = size.width / (vs.length - 1);
    Offset pt(int i) => Offset(i * dx, size.height - (vs[i].clamp(0, 100) / 100) * (size.height - 10) - 5);
    final grid = Paint()
      ..color = color.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    for (final y in [0.25, 0.5, 0.75]) {
      canvas.drawLine(Offset(0, size.height * y), Offset(size.width, size.height * y), grid);
    }
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < vs.length; i++) {
      final a = pt(i - 1), b = pt(i);
      final mid = (a.dx + b.dx) / 2;
      path.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
                  colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0.0)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter)
              .createShader(Offset.zero & size));
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    for (var i = 0; i < vs.length; i++) {
      canvas.drawCircle(pt(i), 4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) => old.values != values;
}

// ================================================================== night review
void openNightReview(BuildContext context, Subject s) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => NightReviewPage(subjectId: s.id)));
}

class NightReviewPage extends StatelessWidget {
  final String subjectId;
  const NightReviewPage({super.key, required this.subjectId});

  Future<void> _generate(BuildContext context, Subject s) async {
    final st = AppScope.read(context);
    final lectures = st.lecturesOf(s.id).where((l) => l.analyzed).toList();
    if (lectures.isEmpty) {
      toast(context, tr('night_need'));
      return;
    }
    final err = st.quotaError();
    if (err != null) {
      showMessage(context, tr('error'), err);
      return;
    }
    final weak = computeStats(st, s).weak;
    final days = s.examDate == null ? 1 : math.max(0, daysUntil(s.examDate));
    final r = await runBusy<Map<String, dynamic>>(
        context, tr('night_running'), (_) => nightReview(Ai.of(st), lectureContext(lectures), weak, days));
    if (r == null) return;
    s.night = {'data': r, 'date': DateTime.now().toIso8601String()};
    st.addUsage();
  }

  void _flash(BuildContext context, Subject s) {
    final st = AppScope.read(context);
    final stats = computeStats(st, s);
    final weakKeys = stats.tested.where((c) => c.pct < 60).map((c) => c.key).toSet();
    final pool = <Map<String, dynamic>>[];
    final weakPool = <Map<String, dynamic>>[];
    for (final e in st.examsOf(s.id)) {
      if (e.kind == 'flash') continue;
      for (final q in e.questions) {
        final key = '${e.lectureId}|${q['ch']}';
        (weakKeys.contains(key) ? weakPool : pool).add(q);
      }
    }
    weakPool.shuffle();
    pool.shuffle();
    final qs = [...weakPool, ...pool].take(10).toList();
    if (qs.length < 3) {
      toast(context, tr('flash_need'));
      return;
    }
    st.exams.removeWhere((e) => e.subjectId == s.id && e.kind == 'flash');
    final exam = Exam(id: newId(), subjectId: s.id, title: '${tr('flash_quiz')} — ${s.name}', kind: 'flash', questions: qs);
    st.exams.add(exam);
    st.touch();
    startQuizFlow(context, exam);
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final s = st.subject(subjectId);
    if (s == null) return const Scaffold();
    final n = asMap(s.night['data']);
    final top = MediaQuery.of(context).padding.top;
    Widget section(String key, String title, IconData icon, Color c) {
      final items = asStrList(n[key]);
      if (items.isEmpty) return const SizedBox.shrink();
      return FadeIn(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(title, icon: icon, color: c),
            SoftCard(child: BulletList(items, icon: icon, color: c)),
          ]),
        ),
      );
    }

    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Container(
            padding: EdgeInsets.fromLTRB(8, top + 6, 20, 28),
            decoration: const BoxDecoration(gradient: Grad.night, borderRadius: BorderRadius.vertical(bottom: Radius.circular(34))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(isAr ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded, color: Colors.white)),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.nights_stay_rounded, color: Color(0xFFFFD66B), size: 40),
                  const SizedBox(height: 8),
                  Text(tr('night_title'), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                  Text(s.name, style: const TextStyle(color: Colors.white70, fontSize: 16)),
                  const SizedBox(height: 10),
                  Text(tr('night_intro'), style: const TextStyle(color: Colors.white70, height: 1.55)),
                ]),
              ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              Row(children: [
                Expanded(
                  child: GradButton(
                      label: n.isEmpty ? tr('night_run') : tr('regenerate'),
                      icon: Icons.auto_awesome,
                      gradient: Grad.night,
                      onTap: () => _generate(context, s)),
                ),
                const SizedBox(width: 10),
                Expanded(child: GradButton(label: tr('flash_quiz'), icon: Icons.flash_on_rounded, gradient: Grad.warm, onTap: () => _flash(context, s))),
              ]),
              if (s.night['date'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(tr('updated_at', {'d': _date('${s.night['date']}')}), style: TextStyle(color: context.sub, fontSize: 12)),
                ),
              const SizedBox(height: 8),
              section('must_know', tr('must_know'), Icons.star_rounded, const Color(0xFF6C5CE7)),
              section('formulas', tr('formulas'), Icons.functions_rounded, const Color(0xFFEC4899)),
              section('traps', tr('traps'), Icons.report_gmailerrorred_rounded, badColor),
              section('mnemonics', tr('mnemonics'), Icons.psychology_rounded, const Color(0xFF14B8A6)),
              section('final_tips', tr('final_tips'), Icons.emoji_events_outlined, warnColor),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ================================================================== planner
class PlannerPage extends StatelessWidget {
  const PlannerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final today = dayKey(DateTime.now());
    final days = <String, List<StudyTask>>{};
    for (final t in st.tasks) {
      if (t.day.compareTo(today) < 0 && t.done) continue;
      days.putIfAbsent(t.day, () => []).add(t);
    }
    final keys = days.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: Text(tr('planner'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 30), children: [
        SoftCard(
          gradient: Grad.fresh,
          child: Row(children: [
            const Icon(Icons.calendar_month_rounded, color: Colors.white, size: 34),
            const SizedBox(width: 12),
            Expanded(child: Text(tr('planner_intro'), style: const TextStyle(color: Colors.white, height: 1.55))),
          ]),
        ),
        SectionTitle(tr('set_dates'), icon: Icons.event_rounded),
        if (st.subjects.isEmpty) Text(tr('need_subject'), style: TextStyle(color: context.sub)),
        for (final s in st.subjects)
          SoftCard(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () => editSubject(context, subject: s),
            child: Row(children: [
              CircleAvatar(radius: 7, backgroundColor: subjectColor(s.color)),
              const SizedBox(width: 12),
              Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700))),
              Text(
                s.examDate == null ? tr('choose_date') : '${s.examDate!.year}/${s.examDate!.month}/${s.examDate!.day}',
                style: TextStyle(color: s.examDate == null ? context.sub : context.cs.primary, fontWeight: FontWeight.w700),
              ),
            ]),
          ),
        const SizedBox(height: 10),
        GradButton(
          label: tr('generate_plan'),
          icon: Icons.auto_fix_high_rounded,
          gradient: Grad.fresh,
          onTap: () {
            if (!st.subjects.any((s) => s.examDate != null)) {
              toast(context, tr('plan_need_date'));
              return;
            }
            final n = st.generatePlan();
            toast(context, tr('plan_done', {'n': n}));
          },
        ),
        const SizedBox(height: 18),
        if (keys.isEmpty) EmptyState(icon: Icons.event_available_outlined, text: tr('no_plan')),
        for (final k in keys) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 8),
            child: Row(children: [
              Tag(_dayLabel(k, today), color: k == today ? okColor : context.cs.primary, solid: k == today),
            ]),
          ),
          for (final t in days[k]!) TaskTile(task: t),
        ],
      ]),
    );
  }

  String _dayLabel(String k, String today) {
    if (k == today) return tr('today');
    final d = DateTime.tryParse(k);
    if (d == null) return k;
    if (dayKey(DateTime.now().add(const Duration(days: 1))) == k) return tr('tomorrow');
    const arDays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    const enDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${isAr ? arDays[d.weekday - 1] : enDays[d.weekday - 1]} ${d.day}/${d.month}';
  }
}
