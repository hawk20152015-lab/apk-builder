import 'dart:async';

import 'package:flutter/material.dart';

import 'cloud.dart';

import 'ai.dart';
import 'export.dart';
import 'grading.dart';
import 'i18n.dart';
import 'lecture.dart';
import 'state.dart';
import 'study.dart';
import 'ui.dart';

// ================================================================== exam actions
class ExamCardSmall extends StatelessWidget {
  final Exam exam;
  const ExamCardSmall({super.key, required this.exam});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final best = st.bestScore(exam.id);
    return SoftCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: () => examActions(context, exam),
      child: Row(children: [
        Icon(exam.kind == 'chapter' ? Icons.segment_rounded : Icons.quiz_outlined, color: context.cs.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(exam.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(tr('n_q', {'n': exam.questions.length}), style: TextStyle(color: context.sub, fontSize: 12.5)),
          ]),
        ),
        Tag(best == null ? tr('not_taken') : '${best.round()}%',
            color: best == null ? context.sub : (best >= 50 ? okColor : badColor)),
      ]),
    );
  }
}

Future<void> examActions(BuildContext context, Exam exam) async {
  final st = AppScope.read(context);
  final action = await sheet<String>(
      context,
      (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(exam.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(tr('n_q', {'n': exam.questions.length}), style: TextStyle(color: c.sub)),
            const SizedBox(height: 16),
            GradButton(label: tr('start'), icon: Icons.play_arrow_rounded, onTap: () => Navigator.pop(c, 'start')),
            const SizedBox(height: 10),
            TonalButton(label: tr('print_paper'), icon: Icons.print_outlined, onTap: () => Navigator.pop(c, 'print')),
            const SizedBox(height: 10),
            TonalButton(label: tr('delete'), icon: Icons.delete_outline, color: badColor, onTap: () => Navigator.pop(c, 'delete')),
          ]));
  if (!context.mounted || action == null) return;
  if (action == 'start') startQuizFlow(context, exam);
  if (action == 'print') printPaper(context, exam);
  if (action == 'delete' &&
      await confirm(context, tr('delete'), tr('delete_q'), yes: tr('yes_delete'), danger: true)) {
    st.deleteExam(exam);
  }
}

Future<void> printPaper(BuildContext context, Exam exam) async {
  final st = AppScope.read(context);
  final v = await sheet<String>(
      context,
      (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('print_paper'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(tr('paper_msg'), style: TextStyle(color: c.sub, height: 1.5)),
            const SizedBox(height: 14),
            for (final x in ['A', 'B', 'C']) ...[
              TonalButton(label: tr('version_x', {'v': x}), icon: Icons.description_outlined, onTap: () => Navigator.pop(c, x)),
              const SizedBox(height: 8),
            ],
          ]));
  if (v == null) return;
  final qs = v == 'A' ? exam.questions : prepare(exam.questions, true);
  final lec = st.lecture(exam.lectureId);
  final html = buildPaper(exam.title, qs,
      school: st.s('school'),
      teacher: st.s('teacher'),
      subject: st.subject(exam.subjectId)?.name ?? '',
      version: v,
      glossary: lec?.glossary ?? const []);
  await sharePaper('exam_${exam.id}_$v.html', html);
}

Future<void> startQuizFlow(BuildContext context, Exam exam) async {
  final st = AppScope.read(context);
  var mode = st.s('lastMode').isEmpty ? 'train' : st.s('lastMode');
  var minutes = int.tryParse(st.s('lastTimer')) ?? 0;
  var shuffle = true;
  final go = await sheet<bool>(context, (c, set) {
    Widget modeCard(String key, IconData icon, String title, String sub) => Expanded(
          child: GestureDetector(
            onTap: () => set(() => mode = key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: mode == key ? Grad.main : null,
                color: mode == key ? null : c.soft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, color: mode == key ? Colors.white : c.cs.primary),
                const SizedBox(height: 8),
                Text(title,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: mode == key ? Colors.white : null)),
                Text(sub, style: TextStyle(fontSize: 12, color: mode == key ? Colors.white70 : c.sub)),
              ]),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(exam.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 14),
      Text(tr('mode'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Row(children: [
        modeCard('train', Icons.school_outlined, tr('mode_train'), tr('mode_train_sub')),
        const SizedBox(width: 10),
        modeCard('exam', Icons.timer_outlined, tr('mode_exam'), tr('mode_exam_sub')),
      ]),
      const SizedBox(height: 16),
      Text(tr('timer'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      ChoiceWrap<int>(
        options: [(0, tr('no_timer')), for (final m in [10, 20, 30, 60]) (m, tr('min_n', {'n': m}))],
        selected: {minutes},
        onTap: (v) => set(() => minutes = v),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(tr('shuffle')),
        value: shuffle,
        onChanged: (v) => set(() => shuffle = v),
      ),
      const SizedBox(height: 8),
      GradButton(label: tr('start'), icon: Icons.play_arrow_rounded, onTap: () => Navigator.pop(c, true)),
    ]);
  });
  if (go != true || !context.mounted) return;
  st.settings['lastMode'] = mode;
  st.settings['lastTimer'] = '$minutes';
  st.save();
  Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => QuizPage(exam: exam, mode: mode, minutes: minutes, shuffle: shuffle)));
}

// ================================================================== quiz page
class QuizPage extends StatefulWidget {
  final Exam exam;
  final String mode;
  final int minutes;
  final bool shuffle;
  const QuizPage({super.key, required this.exam, required this.mode, required this.minutes, required this.shuffle});

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  late List<Map<String, dynamic>> qs;
  late List<dynamic> answers;
  late List<bool?> results;
  late List<bool> flags;
  final textCtrl = TextEditingController();
  int i = 0;
  int elapsed = 0;
  Timer? timer;
  bool showTr = false;
  List<Map<String, dynamic>?>? translation;
  bool revealed = false;

  bool get train => widget.mode == 'train';
  int get limit => widget.minutes * 60;

  @override
  void initState() {
    super.initState();
    qs = prepare(widget.exam.questions, widget.shuffle);
    answers = List<dynamic>.filled(qs.length, null);
    results = List<bool?>.filled(qs.length, null);
    flags = List<bool>.filled(qs.length, false);
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => elapsed++);
      if (limit > 0 && elapsed >= limit) {
        timer?.cancel();
        toast(context, tr('time_up'));
        _finish();
      }
    });
    _syncField();
  }

  @override
  void dispose() {
    timer?.cancel();
    textCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> get q => qs[i];
  bool get answered => train ? results[i] != null || (q['type'] == 'short' && answers[i] != null) : answers[i] != null;

  void _syncField() {
    final a = answers[i];
    textCtrl.text = a is String ? a : '';
    revealed = train && q['type'] == 'short' && answers[i] != null;
  }

  void _goto(int k) {
    if (k < 0 || k >= qs.length) return;
    setState(() {
      i = k;
      _syncField();
    });
  }

  void _answer(dynamic v) {
    if (train && results[i] != null) return;
    setState(() {
      answers[i] = v;
      if (train) results[i] = grade(q, v);
    });
  }

  Map<String, dynamic>? get _tr {
    if (!showTr || translation == null) return null;
    final k = q['_i'] as int;
    return k < translation!.length ? translation![k] : null;
  }

  Future<void> _toggleTr() async {
    if (showTr) {
      setState(() => showTr = false);
      return;
    }
    final st = AppScope.read(context);
    if (translation == null) {
      final sample = '${widget.exam.questions.first['q']}';
      var target = st.s('trLang');
      if (target == 'ar' && hasArabic(sample)) target = 'en';
      if (target == 'en' && !hasArabic(sample)) target = 'ar';
      final key = 'exam:${widget.exam.id}:$target';
      if (st.trCache[key] is List) {
        translation = (st.trCache[key] as List).map((e) => e == null ? null : asMap(e)).toList();
      } else {
        if (st.apiKey.trim().isEmpty) {
          showMessage(context, tr('error'), tr('need_key'));
          return;
        }
        final r = await runBusy<List<Map<String, dynamic>?>>(
            context, tr('translating'), (_) => translateQuestions(Ai.of(st, cheap: true), widget.exam.questions, target));
        if (r == null) return;
        translation = r;
        st.trCache[key] = r;
        st.save();
      }
    }
    if (mounted) setState(() => showTr = true);
  }

  List<Map<String, dynamic>> _terms() {
    final st = AppScope.read(context);
    final lec = st.lecture(widget.exam.lectureId);
    final gl = lec?.glossary ?? <Map<String, dynamic>>[];
    final hay = '${q['q']} ${(q['options'] ?? []).join(' ')} ${q['answer']}'.toLowerCase();
    return gl.where((g) {
      final t = '${g['term'] ?? ''}'.toLowerCase();
      final r = '${g['tr'] ?? ''}'.toLowerCase();
      return (t.isNotEmpty && hay.contains(t)) || (r.isNotEmpty && hay.contains(r));
    }).toList();
  }

  void _palette() {
    sheet<void>(
        context,
        (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('questions'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 6,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  for (var k = 0; k < qs.length; k++)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        Navigator.pop(c);
                        _goto(k);
                      },
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: k == i ? Grad.main : null,
                          color: k == i
                              ? null
                              : flags[k]
                                  ? warnColor.withValues(alpha: 0.18)
                                  : (train && results[k] != null)
                                      ? (results[k]! ? okColor : badColor).withValues(alpha: 0.16)
                                      : answers[k] != null
                                          ? c.cs.primary.withValues(alpha: 0.14)
                                          : c.soft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text('${k + 1}',
                            style: TextStyle(fontWeight: FontWeight.w800, color: k == i ? Colors.white : null)),
                      ),
                    ),
                ],
              ),
            ]));
  }

  Future<void> _tryFinish() async {
    if (!train) {
      final u = answers.where((a) => a == null).length;
      final f = flags.where((x) => x).length;
      final ok = await confirm(context, tr('submit'), tr('submit_msg', {'u': u, 'f': f}), yes: tr('submit'));
      if (!ok) return;
    }
    _finish();
  }

  void _finish() {
    timer?.cancel();
    if (!train) {
      for (var k = 0; k < qs.length; k++) {
        results[k] = answers[k] == null ? false : grade(qs[k], answers[k]);
      }
    } else {
      for (var k = 0; k < qs.length; k++) {
        if (answers[k] == null) results[k] = false;
      }
    }
    final st = AppScope.read(context);
    final att = Attempt(
      id: newId(),
      examId: widget.exam.id,
      subjectId: widget.exam.subjectId,
      seconds: elapsed,
      total: qs.length,
      score: results.where((r) => r == true).length,
    );
    _fillChapters(att);
    st.attempts.add(att);
    st.markActive();
    Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ResultPage(exam: widget.exam, qs: qs, answers: answers, results: results, attempt: att)));
  }

  void _fillChapters(Attempt att) {
    att.chapters.clear();
    for (var k = 0; k < qs.length; k++) {
      final ch = qs[k]['ch'] is int ? qs[k]['ch'] as int : -1;
      if (ch < 0 || widget.exam.lectureId == null) continue;
      final key = '${widget.exam.lectureId}|$ch';
      final v = att.chapters[key] ?? [0, 0];
      if (results[k] == true) v[0]++;
      v[1]++;
      att.chapters[key] = v;
    }
  }

  void _report(Map<String, dynamic> q) {
    final st = AppScope.read(context);
    reportQuestion(context, q,
        subject: st.subject(widget.exam.subjectId)?.name ?? '', source: '${widget.exam.title} (${widget.exam.kind})');
  }

  Future<bool> _confirmLeave() async {
    if (answers.every((a) => a == null)) return true;
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(tr('leave_q')),
        content: Text(tr('leave_msg')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, 'leave'), child: Text(tr('leave_nosave'))),
          FilledButton(onPressed: () => Navigator.pop(c, 'finish'), child: Text(tr('finish_show'))),
        ],
      ),
    );
    if (r == 'finish') {
      _finish();
      return false;
    }
    return r == 'leave';
  }

  @override
  Widget build(BuildContext context) {
    final n = qs.length;
    final trq = _tr;
    final terms = _terms();
    final letters = hasArabic('${q['q']}') ? arLetters : enLetters;
    final last = i == n - 1;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave()) nav.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.exam.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            if (limit > 0)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Center(
                  child: Tag(fmtTime(limit - elapsed),
                      color: limit - elapsed < 60 ? badColor : context.cs.primary, icon: Icons.timer_outlined),
                ),
              ),
          ],
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              Row(children: [
                Text(tr('q_of', {'a': i + 1, 'b': n}), style: TextStyle(color: context.cs.primary, fontWeight: FontWeight.w800)),
                const Spacer(),
                Tag(tr('${q['type']}'), color: context.sub),
              ]),
              const SizedBox(height: 8),
              Bar(value: (i + 1) / n, color: context.cs.primary, height: 7),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _tool(Icons.translate_rounded, showTr ? tr('original') : tr('translate'), showTr, _toggleTr),
                  _tool(Icons.menu_book_outlined, '${tr('terms')} (${terms.length})', false, () {
                    if (terms.isEmpty) {
                      toast(context, tr('no_terms_q'));
                      return;
                    }
                    sheet<void>(
                        context,
                        (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Text(tr('terms'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 12),
                              for (final g in terms) GlossaryCard(item: g),
                            ]));
                  }),
                  _tool(flags[i] ? Icons.flag_rounded : Icons.outlined_flag_rounded, tr('flag'), flags[i],
                      () => setState(() => flags[i] = !flags[i])),
                  _tool(Icons.grid_view_rounded, tr('questions'), false, _palette),
                  _tool(Icons.report_gmailerrorred_rounded, tr('report'), false, () => _report(q)),
                ]),
              ),
            ]),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                      position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a), child: child)),
              child: ListView(
                key: ValueKey(i),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  SoftCard(
                    gradient: Grad.main,
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${q['q']}',
                          style: const TextStyle(color: Colors.white, fontSize: 18.5, fontWeight: FontWeight.w800, height: 1.5)),
                      if (trq != null && '${trq['q'] ?? ''}'.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text('${trq['q']}', style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.5)),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 14),
                  ..._answerArea(letters, trq),
                  const SizedBox(height: 12),
                  if (train && answered) _feedback(trq),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: Row(children: [
                Expanded(
                    child: TonalButton(
                        label: tr('prev'), icon: isAr ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded, onTap: i == 0 ? null : () => _goto(i - 1))),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: last
                      ? GradButton(
                          label: train ? tr('finish') : tr('submit'), icon: Icons.flag_circle_rounded, gradient: Grad.warm, height: 50, onTap: _tryFinish)
                      : GradButton(label: tr('next'), height: 50, onTap: () => _goto(i + 1)),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _tool(IconData icon, String label, bool active, VoidCallback onTap) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Material(
          color: active ? context.cs.primary.withValues(alpha: 0.18) : context.soft,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: [
                Icon(icon, size: 17, color: context.cs.primary),
                const SizedBox(width: 5),
                Text(label, style: TextStyle(color: context.cs.primary, fontWeight: FontWeight.w700, fontSize: 13)),
              ]),
            ),
          ),
        ),
      );

  Color _optColor(dynamic v) {
    final a = answers[i];
    if (train && results[i] != null) {
      if (v == q['answer']) return okColor.withValues(alpha: 0.16);
      if (v == a) return badColor.withValues(alpha: 0.16);
      return context.card;
    }
    return a == v ? context.cs.primary.withValues(alpha: 0.14) : context.card;
  }

  Color? _optBorder(dynamic v) {
    final a = answers[i];
    if (train && results[i] != null) {
      if (v == q['answer']) return okColor;
      if (v == a) return badColor;
      return null;
    }
    return a == v ? context.cs.primary : null;
  }

  Widget _option({required Widget child, required dynamic value}) {
    final border = _optBorder(value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          color: _optColor(value),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border ?? (context.dark ? const Color(0xFF262C4B) : const Color(0xFFE6E8F2)), width: border == null ? 1 : 2),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _answer(value),
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      ),
    );
  }

  List<Widget> _answerArea(List<String> letters, Map<String, dynamic>? trq) {
    switch (q['type']) {
      case 'mcq':
        final opts = (q['options'] as List).map((e) => '$e').toList();
        final perm = (q['_perm'] as List?)?.cast<int>();
        final trOpts = trq == null ? null : asStrList(trq['options']);
        return [
          for (var k = 0; k < opts.length; k++)
            _option(
              value: k,
              child: Row(children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: context.soft, shape: BoxShape.circle),
                  child: Text(letters[k], style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(opts[k], style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, height: 1.4)),
                    if (trOpts != null && perm != null && perm[k] < trOpts.length)
                      Text(trOpts[perm[k]], style: TextStyle(color: context.sub, fontSize: 13)),
                  ]),
                ),
              ]),
            ),
        ];
      case 'tf':
        return [
          Row(children: [
            for (final v in [true, false]) ...[
              Expanded(
                child: _option(
                  value: v,
                  child: Column(children: [
                    Icon(v ? Icons.check_circle_rounded : Icons.cancel_rounded, color: v ? okColor : badColor, size: 30),
                    const SizedBox(height: 6),
                    Text(v ? tr('true') : tr('false'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
              if (v) const SizedBox(width: 10),
            ],
          ]),
        ];
      default:
        final isFill = q['type'] == 'fill';
        final locked = train && answered;
        return [
          TextField(
            controller: textCtrl,
            enabled: !locked,
            maxLines: isFill ? 1 : 4,
            minLines: 1,
            decoration: InputDecoration(hintText: isFill ? tr('fill_hint') : tr('short_hint')),
            onChanged: train ? null : (v) => setState(() => answers[i] = v.trim().isEmpty ? null : v),
          ),
          const SizedBox(height: 10),
          if (train && !locked && !revealed)
            GradButton(
              label: isFill ? tr('check') : tr('show_model'),
              icon: Icons.check_rounded,
              gradient: Grad.fresh,
              height: 48,
              onTap: () {
                if (isFill) {
                  if (textCtrl.text.trim().isEmpty) {
                    toast(context, tr('fill_hint'));
                    return;
                  }
                  _answer(textCtrl.text.trim());
                } else {
                  setState(() => revealed = true);
                }
              },
            ),
          if (train && revealed && !isFill && results[i] == null) _selfMark(trq),
        ];
    }
  }

  Widget _selfMark(Map<String, dynamic>? trq) {
    return SoftCard(
      color: context.soft,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('model_answer'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('${q['answer']}', style: const TextStyle(height: 1.5)),
        if (trq != null && '${trq['answer'] ?? ''}'.isNotEmpty)
          Text('${trq['answer']}', style: TextStyle(color: context.sub, height: 1.5)),
        const SizedBox(height: 10),
        Text(tr('self_mark'), style: TextStyle(color: context.sub)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: TonalButton(
                  label: tr('missed'),
                  icon: Icons.close_rounded,
                  color: badColor,
                  onTap: () => setState(() {
                        answers[i] = textCtrl.text.trim().isEmpty ? '—' : textCtrl.text.trim();
                        results[i] = false;
                      }))),
          const SizedBox(width: 10),
          Expanded(
              child: TonalButton(
                  label: tr('got_it'),
                  icon: Icons.check_rounded,
                  color: okColor,
                  onTap: () => setState(() {
                        answers[i] = textCtrl.text.trim().isEmpty ? '—' : textCtrl.text.trim();
                        results[i] = true;
                      }))),
        ]),
      ]),
    );
  }

  Widget _feedback(Map<String, dynamic>? trq) {
    final ok = results[i] == true;
    if (results[i] == null) return const SizedBox.shrink();
    final c = ok ? okColor : badColor;
    return FadeIn(
      child: SoftCard(
        color: c.withValues(alpha: 0.10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(ok ? Icons.verified_rounded : Icons.error_rounded, color: c),
            const SizedBox(width: 8),
            Text(ok ? tr('correct') : tr('wrong'), style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
          if (!ok || q['type'] == 'fill' || q['type'] == 'short') ...[
            const SizedBox(height: 8),
            Text(tr('right_answer') + correctText(q), style: const TextStyle(fontWeight: FontWeight.w700, height: 1.5)),
          ],
          if ('${q['explain'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('${q['explain']}', style: TextStyle(color: context.sub, height: 1.5)),
          ],
          if (trq != null && '${trq['explain'] ?? ''}'.isNotEmpty)
            Text('${trq['explain']}', style: TextStyle(color: context.sub, height: 1.5)),
        ]),
      ),
    );
  }
}

// ================================================================== result page
class ResultPage extends StatefulWidget {
  final Exam exam;
  final List<Map<String, dynamic>> qs;
  final List<dynamic> answers;
  final List<bool?> results;
  final Attempt attempt;
  const ResultPage(
      {super.key, required this.exam, required this.qs, required this.answers, required this.results, required this.attempt});

  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  bool onlyWrong = true;

  int get score => widget.results.where((r) => r == true).length;

  void _grade(int k, bool ok) {
    final st = AppScope.read(context);
    setState(() => widget.results[k] = ok);
    widget.attempt.score = score;
    final ch = widget.qs[k]['ch'] is int ? widget.qs[k]['ch'] as int : -1;
    if (ch >= 0 && widget.exam.lectureId != null && ok) {
      final key = '${widget.exam.lectureId}|$ch';
      final v = widget.attempt.chapters[key];
      if (v != null) v[0]++;
    }
    st.touch();
  }

  List<String> _weakChapters() {
    final st = AppScope.read(context);
    final lec = st.lecture(widget.exam.lectureId);
    if (lec == null) return [];
    final titles = lec.chapters.map((c) => '${c['title']}').toList();
    final out = <String>[];
    widget.attempt.chapters.forEach((k, v) {
      final idx = int.tryParse(k.split('|').last) ?? -1;
      if (idx >= 0 && idx < titles.length && v[1] > 0 && v[0] / v[1] < 0.6) out.add(titles[idx]);
    });
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final total = widget.qs.length;
    final pct = total == 0 ? 0.0 : score * 100 / total;
    final wrong = [for (var k = 0; k < total; k++) if (widget.results[k] == false && widget.answers[k] != null) k].length;
    final skipped = widget.answers.where((a) => a == null).length;
    final msg = pct >= 90 ? tr('excellent') : pct >= 75 ? tr('very_good') : pct >= 50 ? tr('good') : tr('weak');
    final weak = _weakChapters();
    final subject = st.subject(widget.exam.subjectId);
    return Scaffold(
      appBar: AppBar(title: Text(tr('result'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 30), children: [
        FadeIn(
          child: SoftCard(
            gradient: pct >= 50 ? Grad.main : Grad.warm,
            padding: const EdgeInsets.all(22),
            child: Column(children: [
              Ring(
                value: pct / 100,
                size: 150,
                stroke: 12,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${pct.round()}%', style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
                  Text('$score / $total', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                ]),
              ),
              const SizedBox(height: 14),
              Text(msg, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
              if (weak.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(tr('weak_chapters', {'c': weak.join('، ')}),
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.5)),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          for (final x in [
            (tr('n_correct'), '$score', okColor),
            (tr('n_wrong'), '$wrong', badColor),
            (tr('n_skipped'), '$skipped', warnColor),
            (tr('time'), fmtTime(widget.attempt.seconds), context.cs.primary),
          ])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SoftCard(
                  color: x.$3.withValues(alpha: 0.10),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(children: [
                    Text(x.$2, style: TextStyle(color: x.$3, fontWeight: FontWeight.w800, fontSize: 18)),
                    Text(x.$1, style: TextStyle(color: x.$3, fontSize: 12)),
                  ]),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
              child: TonalButton(
                  label: tr('home'), icon: Icons.home_outlined, onTap: () => Navigator.of(context).popUntil((r) => r.isFirst))),
          const SizedBox(width: 10),
          Expanded(
              child: GradButton(
                  label: tr('retake'),
                  icon: Icons.refresh_rounded,
                  height: 50,
                  onTap: () => startQuizFlow(context, widget.exam))),
        ]),
        if (subject != null) ...[
          const SizedBox(height: 10),
          TonalButton(
              label: tr('full_eval'),
              icon: Icons.insights_outlined,
              color: okColor,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => Scaffold(appBar: AppBar(title: Text(tr('eval_title'))), body: EvaluationView(subject: subject))))),
        ],
        const SizedBox(height: 18),
        SectionTitle(tr('review'), icon: Icons.fact_check_outlined),
        ChoiceWrap<bool>(
          options: [(true, tr('only_wrong')), (false, tr('all'))],
          selected: {onlyWrong},
          onTap: (v) => setState(() => onlyWrong = v),
        ),
        const SizedBox(height: 12),
        for (var k = 0; k < total; k++)
          if (!onlyWrong || widget.results[k] != true) _reviewCard(k),
      ]),
    );
  }

  Widget _reviewCard(int k) {
    final q = widget.qs[k];
    final a = widget.answers[k];
    final r = widget.results[k];
    String ua;
    if (a == null) {
      ua = tr('not_answered');
    } else if (q['type'] == 'mcq') {
      ua = '${(q['options'] as List)[a as int]}';
    } else if (q['type'] == 'tf') {
      ua = a == true ? tr('true') : tr('false');
    } else {
      ua = '$a';
    }
    final c = r == true ? okColor : (r == null ? warnColor : badColor);
    return SoftCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(r == true ? Icons.check_circle_rounded : (r == null ? Icons.help_rounded : Icons.cancel_rounded), color: c),
          const SizedBox(width: 8),
          Expanded(child: Text('${k + 1}. ${q['q']}', style: const TextStyle(fontWeight: FontWeight.w800, height: 1.5))),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: tr('report'),
            icon: Icon(Icons.report_gmailerrorred_rounded, color: context.sub, size: 20),
            onPressed: () => reportQuestion(context, q,
                subject: AppScope.read(context).subject(widget.exam.subjectId)?.name ?? '',
                source: '${widget.exam.title} (${widget.exam.kind})'),
          ),
        ]),
        const SizedBox(height: 8),
        Text(tr('your_answer') + ua, style: TextStyle(color: c, height: 1.5)),
        if (r != true) Text(tr('right_answer') + correctText(q), style: const TextStyle(color: okColor, fontWeight: FontWeight.w700, height: 1.5)),
        if ('${q['explain'] ?? ''}'.isNotEmpty) Text('${q['explain']}', style: TextStyle(color: context.sub, height: 1.5)),
        if (q['type'] == 'short' && r == null && a != null) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TonalButton(label: tr('missed'), icon: Icons.close_rounded, color: badColor, onTap: () => _grade(k, false))),
            const SizedBox(width: 8),
            Expanded(child: TonalButton(label: tr('got_it'), icon: Icons.check_rounded, color: okColor, onTap: () => _grade(k, true))),
          ]),
        ],
      ]),
    );
  }
}

/// Opens the lecture's quiz builder from anywhere (used by planner tasks).
void quizForLecture(BuildContext context, Lecture l) => showQuizBuilder(context, l);
