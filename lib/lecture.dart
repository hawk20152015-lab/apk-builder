import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ai.dart';
import 'cards.dart';
import 'chat.dart';
import 'diagrams.dart';
import 'i18n.dart';
import 'quiz.dart';
import 'reader.dart';
import 'sources.dart';
import 'state.dart';
import 'ui.dart';

void openNewLecture(BuildContext context, Subject s) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => NewLecturePage(subject: s)));
}

void openLecture(BuildContext context, Lecture l) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => LecturePage(lectureId: l.id)));
}

// ================================================================== new lecture
class NewLecturePage extends StatefulWidget {
  final Subject subject;
  const NewLecturePage({super.key, required this.subject});

  @override
  State<NewLecturePage> createState() => _NewLecturePageState();
}

class _NewLecturePageState extends State<NewLecturePage> {
  final title = TextEditingController();
  final sources = <SourceFile>[];
  final opts = <String>{'summary', 'visuals', 'chem', 'figures'};
  String lang = 'auto';

  Future<void> _addFiles() async {
    try {
      final list = await pickSources(AppScope.read(context));
      setState(() => sources.addAll(list));
    } catch (e) {
      if (mounted) showMessage(context, tr('read_error'), '$e');
    }
  }

  Future<void> _camera() async {
    try {
      final s = await takePhoto(AppScope.read(context));
      if (s != null) setState(() => sources.add(s));
    } catch (e) {
      if (mounted) toast(context, tr('camera_fail'));
    }
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final txt = (data?.text ?? '').trim();
    if (txt.length < 200) {
      if (mounted) toast(context, tr('paste_hint'));
      return;
    }
    setState(() => sources.add(SourceFile(name: tr('pasted'), kind: 'text', text: txt)));
  }

  Future<void> _range(SourceFile s) async {
    final a = TextEditingController(text: '${s.start}');
    final b = TextEditingController(text: '${s.end}');
    final ok = await sheet<bool>(
        context,
        (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('page_range'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('${s.name} — ${tr('pages_sel', {'a': 1, 'b': s.pages, 'n': s.pages})}', style: TextStyle(color: c.sub)),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                    child: TextField(
                        controller: a, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('from')))),
                const SizedBox(width: 12),
                Expanded(
                    child: TextField(
                        controller: b, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('to')))),
              ]),
              const SizedBox(height: 16),
              GradButton(label: tr('apply'), icon: Icons.check_rounded, onTap: () => Navigator.pop(c, true)),
            ]));
    if (ok != true) return;
    var x = int.tryParse(a.text) ?? 1, y = int.tryParse(b.text) ?? s.pages;
    x = x.clamp(1, s.pages).toInt();
    y = y.clamp(1, s.pages).toInt();
    if (x > y) {
      final t = x;
      x = y;
      y = t;
    }
    setState(() {
      s.start = x;
      s.end = y;
    });
  }

  Future<void> _analyze() async {
    final st = AppScope.read(context);
    if (sources.isEmpty) {
      toast(context, tr('need_source'));
      return;
    }
    final err = st.quotaError();
    if (err != null) {
      showMessage(context, tr('error'), err);
      return;
    }
    final lec = Lecture(
      id: newId(),
      subjectId: widget.subject.id,
      title: title.text.trim().isEmpty ? sources.first.name : title.text.trim(),
      sources: List.of(sources),
      lang: lang,
    );
    final hasPdf = sources.any((s) => s.kind == 'pdf');
    final ok = await runBusy<bool>(context, tr('step_read'), (step) async {
      final parts = await buildParts(lec.sources);
      final ai = Ai.of(st);
      step.value = tr('step_summary');
      lec.analysis = await analyzeLecture(ai, parts, lang);
      if (opts.contains('visuals') || opts.contains('chem') || (opts.contains('figures') && hasPdf)) {
        step.value = tr('step_visuals');
        try {
          final v = await extractVisuals(ai, parts, lang,
              chem: opts.contains('chem'), figures: opts.contains('figures'), hasPdf: hasPdf);
          if (!opts.contains('visuals')) {
            v.remove('mindmap');
            v.remove('flows');
            v.remove('tables');
          }
          lec.visuals = v;
        } catch (_) {
          // summaries are still useful even if diagrams fail
        }
      }
      step.value = tr('step_save');
      if ('${lec.analysis['title'] ?? ''}'.isNotEmpty && title.text.trim().isEmpty) {
        lec.title = '${lec.analysis['title']}';
      }
      st.lectures.add(lec);
      st.addUsage();
      return true;
    });
    if (ok == true && mounted) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => LecturePage(lectureId: lec.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = subjectColor(widget.subject.color);
    return Scaffold(
      appBar: AppBar(title: Text('${tr('new_lecture')} — ${widget.subject.name}')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 30), children: [
        TextField(
            controller: title,
            decoration: InputDecoration(hintText: tr('lecture_title'), prefixIcon: const Icon(Icons.title_rounded))),
        const SizedBox(height: 16),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(tr('sources'), icon: Icons.folder_open_rounded, color: color),
            Row(children: [
              Expanded(child: TonalButton(label: tr('files'), icon: Icons.attach_file_rounded, onTap: _addFiles, color: color)),
              const SizedBox(width: 8),
              Expanded(child: TonalButton(label: tr('camera'), icon: Icons.photo_camera_outlined, onTap: _camera, color: color)),
              const SizedBox(width: 8),
              Expanded(child: TonalButton(label: tr('paste'), icon: Icons.content_paste_rounded, onTap: _paste, color: color)),
            ]),
            const SizedBox(height: 8),
            Text(tr('formats'), style: TextStyle(color: context.sub, fontSize: 12)),
            const SizedBox(height: 10),
            if (sources.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Icon(Icons.cloud_upload_outlined, color: context.sub),
                  const SizedBox(width: 10),
                  Text(tr('no_sources'), style: TextStyle(color: context.sub)),
                ]),
              ),
            for (final s in sources)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(16)),
                child: ListTile(
                  onTap: s.kind == 'pdf' && s.pages > 1 ? () => _range(s) : null,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  leading: Icon(
                    s.kind == 'pdf'
                        ? Icons.picture_as_pdf_outlined
                        : (s.kind == 'image' ? Icons.image_outlined : Icons.description_outlined),
                    color: color,
                  ),
                  title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(s.kind == 'pdf'
                      ? tr('pages_sel', {'a': s.start, 'b': s.end, 'n': s.pages})
                      : (s.kind == 'image' ? tr('k_image') : tr('k_text'))),
                  trailing: IconButton(
                    icon: const Icon(Icons.close_rounded, color: badColor),
                    onPressed: () => setState(() => sources.remove(s)),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(tr('analyze_opts'), icon: Icons.auto_awesome_outlined, color: color),
            for (final o in [
              ('summary', tr('opt_summary'), Icons.summarize_outlined),
              ('visuals', tr('opt_visuals'), Icons.account_tree_outlined),
              ('chem', tr('opt_chem'), Icons.science_outlined),
              ('figures', tr('opt_figures'), Icons.image_search_outlined),
            ])
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(o.$3, color: color),
                title: Text(o.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
                value: opts.contains(o.$1),
                onChanged: o.$1 == 'summary'
                    ? null
                    : (v) => setState(() => v ? opts.add(o.$1) : opts.remove(o.$1)),
              ),
            const SizedBox(height: 6),
            Text(tr('out_lang'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ChoiceWrap<String>(
              options: [('auto', tr('like_lecture')), ('ar', tr('arabic')), ('en', tr('english'))],
              selected: {lang},
              onTap: (v) => setState(() => lang = v),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        GradButton(label: tr('analyze'), icon: Icons.auto_awesome, gradient: gradOf(color), onTap: _analyze),
      ]),
    );
  }
}

// ================================================================== lecture page
class LecturePage extends StatelessWidget {
  final String lectureId;
  const LecturePage({super.key, required this.lectureId});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final l = st.lecture(lectureId);
    if (l == null) return const Scaffold();
    final s = st.subject(l.subjectId);
    final color = subjectColor(s?.color ?? 0);
    return DefaultTabController(
      length: 7,
      child: Scaffold(
        appBar: AppBar(
          title: Text('${l.analysis['title'] ?? l.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
                tooltip: tr('read_lecture'),
                icon: const Icon(Icons.menu_book_outlined),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReaderPage(lecture: l)))),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, tr('delete'), tr('delete_q'), yes: tr('yes_delete'), danger: true)) {
                  st.deleteLecture(l);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            labelStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w800, fontSize: 14.5),
            tabs: [
              Tab(text: tr('tab_summary')),
              Tab(text: tr('tab_chapters')),
              Tab(text: tr('tab_visuals')),
              Tab(text: tr('tab_terms')),
              Tab(text: tr('tab_quiz')),
              Tab(text: tr('tab_cards')),
              Tab(text: tr('tab_ask')),
            ],
          ),
        ),
        body: TabBarView(children: [
          _SummaryTab(lecture: l, color: color),
          _ChaptersTab(lecture: l, color: color),
          _VisualsTab(lecture: l),
          _TermsTab(lecture: l),
          _QuizTab(lecture: l, color: color),
          CardsTab(lecture: l),
          AskTab(lecture: l),
        ]),
      ),
    );
  }
}

/// Translate a block of text (cached) and show it.
class TranslatableText extends StatefulWidget {
  final String text;
  final String cacheKey;
  final TextStyle? style;
  const TranslatableText({super.key, required this.text, required this.cacheKey, this.style});

  @override
  State<TranslatableText> createState() => _TranslatableTextState();
}

class _TranslatableTextState extends State<TranslatableText> {
  bool showTr = false;

  String _target() {
    final st = AppScope.read(context);
    final t = st.s('trLang');
    final ar = RegExp('[؀-ۿ]').hasMatch(widget.text);
    if (t == 'ar' && ar) return 'en';
    if (t == 'en' && !ar) return 'ar';
    return t;
  }

  Future<void> _toggle() async {
    final st = AppScope.read(context);
    if (showTr) {
      setState(() => showTr = false);
      return;
    }
    final key = 'txt:${widget.cacheKey}:${_target()}';
    if (st.trCache[key] == null) {
      if (st.apiKey.trim().isEmpty) {
        showMessage(context, tr('error'), tr('need_key'));
        return;
      }
      final r = await runBusy<String>(context, tr('translating'),
          (_) => translateText(Ai.of(st, cheap: true), [AiPart.text(widget.text)], _target()));
      if (r == null) return;
      st.trCache[key] = r;
      st.save();
    }
    if (mounted) setState(() => showTr = true);
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final key = 'txt:${widget.cacheKey}:${_target()}';
    final txt = showTr ? '${st.trCache[key] ?? widget.text}' : widget.text;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: SelectableText(txt, key: ValueKey(showTr), style: widget.style ?? const TextStyle(fontSize: 15.5, height: 1.65)),
      ),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton.icon(
          onPressed: _toggle,
          icon: const Icon(Icons.translate_rounded, size: 18),
          label: Text(showTr ? tr('original') : tr('translate')),
        ),
      ),
    ]);
  }
}

class _SummaryTab extends StatelessWidget {
  final Lecture lecture;
  final Color color;
  const _SummaryTab({required this.lecture, required this.color});

  @override
  Widget build(BuildContext context) {
    AppScope.of(context);
    final a = lecture.analysis;
    final ch = lecture.chapters;
    final notes = asMapList(a['notes']);
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (a.isNotEmpty && '${a['summary'] ?? ''}'.isNotEmpty) ...[
        FadeIn(
          child: SoftCard(
            gradient: gradOf(color),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${a['title'] ?? lecture.title}',
                  style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 6, children: [
                Tag(tr('n_chapters', {'n': ch.length}), color: Colors.white, icon: Icons.segment_rounded),
                Tag('${lecture.glossary.length} ${tr('terms')}', color: Colors.white, icon: Icons.translate_rounded),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 14),
      ],
      GradButton(
        label: tr('scoped_summary'),
        icon: Icons.content_cut_rounded,
        gradient: Grad.fresh,
        onTap: () => showScopedSummary(context, lecture),
      ),
      const SizedBox(height: 6),
      Text(tr('scoped_summary_sub'), textAlign: TextAlign.center, style: TextStyle(color: context.sub, fontSize: 12.5)),
      const SizedBox(height: 14),
      if (notes.isNotEmpty) ...[
        SectionTitle(tr('my_summaries'), icon: Icons.bookmark_rounded, color: const Color(0xFF14B8A6)),
        for (var i = 0; i < notes.length; i++) FadeIn(index: i, child: _NoteCard(lecture: lecture, index: i, note: notes[i])),
        const SizedBox(height: 8),
      ],
      if (a.isNotEmpty && '${a['summary'] ?? ''}'.isNotEmpty)
        FadeIn(
          index: 1,
          child: SoftCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionTitle(tr('overview'), icon: Icons.lightbulb_outline_rounded, color: color),
              TranslatableText(text: '${a['summary'] ?? ''}', cacheKey: '${lecture.id}:summary'),
            ]),
          ),
        ),
      if (a.isEmpty && notes.isEmpty) EmptyState(icon: Icons.summarize_outlined, text: tr('not_analyzed')),
      const SizedBox(height: 14),
      for (var i = 0; i < ch.length; i++)
        FadeIn(
          index: i + 2,
          child: SoftCard(
            margin: const EdgeInsets.only(bottom: 10),
            onTap: () => DefaultTabController.of(context).animateTo(1),
            child: Row(children: [
              CircleAvatar(
                  radius: 16,
                  backgroundColor: color.withValues(alpha: 0.15),
                  child: Text('${i + 1}', style: TextStyle(color: color, fontWeight: FontWeight.w800))),
              const SizedBox(width: 12),
              Expanded(child: Text('${ch[i]['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
            ]),
          ),
        ),
    ]);
  }
}

class _NoteCard extends StatelessWidget {
  final Lecture lecture;
  final int index;
  final Map<String, dynamic> note;
  const _NoteCard({required this.lecture, required this.index, required this.note});

  @override
  Widget build(BuildContext context) {
    final d = asMap(note['data']);
    final defs = asMapList(d['definitions']);
    return SoftCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          leading: const Icon(Icons.bookmark_rounded, color: Color(0xFF14B8A6)),
          title: Text('${d['title'] ?? note['scope'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('${note['scope'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.sub, fontSize: 12)),
          children: [
            if ('${d['summary'] ?? ''}'.isNotEmpty)
              TranslatableText(text: '${d['summary']}', cacheKey: '${lecture.id}:note:${note['id']}'),
            if (asStrList(d['points']).isNotEmpty) BulletList(asStrList(d['points']), icon: Icons.check_circle_rounded, color: const Color(0xFF14B8A6)),
            for (final x in defs)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${x['term'] ?? ''}: ', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF3B82F6))),
                  TextSpan(text: '${x['def'] ?? ''}'),
                ]), style: const TextStyle(height: 1.5)),
              ),
            if (asStrList(d['formulas']).isNotEmpty) ...[
              const SizedBox(height: 6),
              BulletList(asStrList(d['formulas']), icon: Icons.functions_rounded, color: const Color(0xFFEC4899)),
            ],
            if (asStrList(d['tips']).isNotEmpty) BulletList(asStrList(d['tips']), icon: Icons.lightbulb_rounded, color: warnColor),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () {
                  final st = AppScope.read(context);
                  final list = asMapList(lecture.analysis['notes']);
                  if (index < list.length) list.removeAt(index);
                  lecture.analysis['notes'] = list;
                  st.touch();
                },
                icon: const Icon(Icons.delete_outline, color: badColor, size: 18),
                label: Text(tr('delete'), style: const TextStyle(color: badColor)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showScopedSummary(BuildContext context, Lecture lecture) async {
  final st = AppScope.read(context);
  final titles = lecture.chapters.map((c) => '${c['title'] ?? ''}').toList();
  final pdfs = lecture.sources.where((s) => s.kind == 'pdf').toList();
  var mode = titles.isNotEmpty ? 'chapters' : (pdfs.isNotEmpty ? 'pages' : 'topic');
  final chosen = <int>{};
  var length = 'medium';
  var lang = lecture.lang;
  final topic = TextEditingController();
  final from = TextEditingController(text: pdfs.isEmpty ? '1' : '${pdfs.first.start}');
  final to = TextEditingController(text: pdfs.isEmpty ? '1' : '${pdfs.first.end}');
  final go = await sheet<bool>(
      context,
      (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('scoped_summary'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            ChoiceWrap<String>(
              options: [
                if (titles.isNotEmpty) ('chapters', tr('by_chapters')),
                if (pdfs.isNotEmpty) ('pages', tr('by_pages')),
                ('topic', tr('by_topic')),
              ],
              selected: {mode},
              onTap: (v) => set(() => mode = v),
            ),
            const SizedBox(height: 14),
            if (mode == 'chapters') ...[
              for (var i = 0; i < titles.length; i++)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: chosen.contains(i),
                  title: Text('${i + 1}. ${titles[i]}'),
                  onChanged: (v) => set(() => v == true ? chosen.add(i) : chosen.remove(i)),
                ),
            ],
            if (mode == 'pages') ...[
              Text('${pdfs.first.name} — ${tr('pages_sel', {'a': 1, 'b': pdfs.first.pages, 'n': pdfs.first.pages})}',
                  style: TextStyle(color: c.sub, fontSize: 12.5)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: from, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('from')))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: to, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('to')))),
              ]),
              const SizedBox(height: 6),
              Text(tr('semester_hint'), style: TextStyle(color: c.sub, fontSize: 12)),
            ],
            if (mode == 'topic')
              TextField(
                controller: topic,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(hintText: tr('topic_hint'), prefixIcon: const Icon(Icons.search_rounded)),
              ),
            const SizedBox(height: 14),
            Text(tr('summary_length'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ChoiceWrap<String>(
              options: [('short', tr('len_short')), ('medium', tr('len_medium')), ('long', tr('len_long'))],
              selected: {length},
              onTap: (v) => set(() => length = v),
            ),
            const SizedBox(height: 14),
            Text(tr('out_lang'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ChoiceWrap<String>(
              options: [('auto', tr('like_lecture')), ('ar', tr('arabic')), ('en', tr('english'))],
              selected: {lang},
              onTap: (v) => set(() => lang = v),
            ),
            const SizedBox(height: 18),
            GradButton(label: tr('summarize'), icon: Icons.auto_awesome, gradient: Grad.fresh, onTap: () => Navigator.pop(c, true)),
          ]));
  if (go != true || !context.mounted) return;
  String scope;
  List<SourceFile> srcs = lecture.sources;
  if (mode == 'chapters') {
    if (chosen.isEmpty) {
      toast(context, tr('pick_something'));
      return;
    }
    final list = chosen.toList()..sort();
    scope = '${tr('tab_chapters')}: ${list.map((i) => titles[i]).join('، ')}';
  } else if (mode == 'pages') {
    final p = pdfs.first;
    var a = (int.tryParse(from.text) ?? 1).clamp(1, p.pages).toInt();
    var b = (int.tryParse(to.text) ?? p.pages).clamp(1, p.pages).toInt();
    if (a > b) {
      final t = a;
      a = b;
      b = t;
    }
    scope = '${tr('page_range')} $a–$b (${p.name})';
    srcs = [SourceFile(name: p.name, kind: 'pdf', path: p.path, pages: p.pages, start: a, end: b)];
  } else {
    if (topic.text.trim().isEmpty) {
      toast(context, tr('pick_something'));
      return;
    }
    scope = topic.text.trim();
  }
  final err = st.quotaError();
  if (err != null) {
    showMessage(context, tr('error'), err);
    return;
  }
  final res = await runBusy<Map<String, dynamic>>(context, tr('summarizing'), (step) async {
    final parts = await buildParts(srcs);
    return summarizeScope(Ai.of(st), parts, scope: scope, length: length, lang: lang);
  });
  if (res == null) return;
  final notes = asMapList(lecture.analysis['notes']);
  notes.insert(0, {'id': newId(), 'scope': scope, 'data': res, 'date': DateTime.now().toIso8601String()});
  lecture.analysis['notes'] = notes;
  st.addUsage();
  if (context.mounted) toast(context, tr('summary_ready'));
}

class _ChaptersTab extends StatelessWidget {
  final Lecture lecture;
  final Color color;
  const _ChaptersTab({required this.lecture, required this.color});

  @override
  Widget build(BuildContext context) {
    final ch = lecture.chapters;
    if (ch.isEmpty) return EmptyState(icon: Icons.segment_rounded, text: tr('not_analyzed'));
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: ch.length,
      itemBuilder: (c, i) {
        final x = ch[i];
        final defs = asMapList(x['definitions']);
        final formulas = asStrList(x['formulas']);
        final tips = asStrList(x['tips']);
        return FadeIn(
          index: i,
          child: SoftCard(
            margin: const EdgeInsets.only(bottom: 12),
            padding: EdgeInsets.zero,
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                initiallyExpanded: i == 0,
                tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                leading: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(gradient: gradOf(color), borderRadius: BorderRadius.circular(12)),
                  child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
                title: Text('${x['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TranslatableText(text: '${x['overview'] ?? ''}', cacheKey: '${lecture.id}:ch$i'),
                  if (asStrList(x['points']).isNotEmpty) ...[
                    _miniTitle(context, tr('key_points'), Icons.star_rounded, color),
                    BulletList(asStrList(x['points']), icon: Icons.check_circle_rounded, color: color),
                  ],
                  if (defs.isNotEmpty) ...[
                    _miniTitle(context, tr('definitions'), Icons.menu_book_rounded, const Color(0xFF3B82F6)),
                    for (final d in defs)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(14)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${d['term'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF3B82F6))),
                          const SizedBox(height: 4),
                          SelectableText('${d['def'] ?? ''}', style: const TextStyle(height: 1.5)),
                        ]),
                      ),
                  ],
                  if (formulas.isNotEmpty) ...[
                    _miniTitle(context, tr('formulas'), Icons.functions_rounded, const Color(0xFFEC4899)),
                    for (final f in formulas)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEC4899).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFEC4899).withValues(alpha: 0.25)),
                        ),
                        child: SelectableText(f, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.5)),
                      ),
                  ],
                  if (tips.isNotEmpty) ...[
                    _miniTitle(context, tr('tips'), Icons.tips_and_updates_outlined, warnColor),
                    BulletList(tips, icon: Icons.lightbulb_rounded, color: warnColor),
                  ],
                  const SizedBox(height: 10),
                  TonalButton(
                    label: tr('chapter_quiz'),
                    icon: Icons.quiz_outlined,
                    color: color,
                    onTap: () => showQuizBuilder(context, lecture, chapter: i),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _miniTitle(BuildContext context, String t, IconData icon, Color c) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Row(children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(width: 6),
          Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: c)),
        ]),
      );
}

class _VisualsTab extends StatefulWidget {
  final Lecture lecture;
  const _VisualsTab({required this.lecture});

  @override
  State<_VisualsTab> createState() => _VisualsTabState();
}

class _VisualsTabState extends State<_VisualsTab> {
  String sel = 'mindmap';

  Future<void> _extract() async {
    final st = AppScope.read(context);
    final err = st.quotaError();
    if (err != null) {
      showMessage(context, tr('error'), err);
      return;
    }
    final l = widget.lecture;
    final hasPdf = l.sources.any((s) => s.kind == 'pdf');
    final v = await runBusy<Map<String, dynamic>>(context, tr('step_visuals'), (step) async {
      final parts = await buildParts(l.sources);
      return extractVisuals(Ai.of(st), parts, l.lang, hasPdf: hasPdf);
    });
    if (v == null) return;
    l.visuals = v;
    st.addUsage();
  }

  @override
  Widget build(BuildContext context) {
    AppScope.of(context);
    final v = widget.lecture.visuals;
    final mind = asMap(v['mindmap']);
    final flows = asMapList(v['flows']);
    final tables = asMapList(v['tables']);
    final chems = asMapList(v['chemicals']).where((c) => '${c['smiles'] ?? ''}'.isNotEmpty).toList();
    final figs = asMapList(v['figures']);
    final options = <(String, String)>[
      if (mind.isNotEmpty) ('mindmap', tr('mindmap')),
      if (flows.isNotEmpty) ('flows', tr('flows')),
      if (tables.isNotEmpty) ('tables', tr('tables')),
      if (chems.isNotEmpty) ('chem', tr('chem')),
      if (figs.isNotEmpty) ('figures', tr('figures')),
    ];
    if (options.isEmpty) {
      return EmptyState(
        icon: Icons.account_tree_outlined,
        text: tr('no_visuals'),
        action: GradButton(label: tr('make_visuals'), icon: Icons.auto_awesome, expand: false, onTap: _extract),
      );
    }
    if (!options.any((o) => o.$1 == sel)) sel = options.first.$1;
    Widget body;
    switch (sel) {
      case 'flows':
        body = Column(children: [
          for (var i = 0; i < flows.length; i++)
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: FadeIn(index: i, child: FlowView(flow: flows[i], color: subjectColors[(i + 1) % subjectColors.length]))),
        ]);
        break;
      case 'tables':
        body = Column(children: [
          for (final t in tables) Padding(padding: const EdgeInsets.only(bottom: 12), child: TableView(table: t)),
        ]);
        break;
      case 'chem':
        body = Column(children: [
          for (final c in chems) Padding(padding: const EdgeInsets.only(bottom: 12), child: ChemCard(chem: c)),
        ]);
        break;
      case 'figures':
        body = Column(children: [
          for (final f in figs)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: FigureCard(lecture: widget.lecture, fig: f)),
        ]);
        break;
      default:
        body = SoftCard(child: MindMapView(root: mind));
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      ChoiceWrap<String>(options: options, selected: {sel}, onTap: (x) => setState(() => sel = x)),
      const SizedBox(height: 14),
      AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: KeyedSubtree(key: ValueKey(sel), child: body)),
      const SizedBox(height: 8),
      Center(child: TextButton.icon(onPressed: _extract, icon: const Icon(Icons.refresh_rounded), label: Text(tr('regenerate')))),
    ]);
  }
}

class _TermsTab extends StatefulWidget {
  final Lecture lecture;
  const _TermsTab({required this.lecture});

  @override
  State<_TermsTab> createState() => _TermsTabState();
}

class _TermsTabState extends State<_TermsTab> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final all = widget.lecture.glossary;
    if (all.isEmpty) return EmptyState(icon: Icons.translate_rounded, text: tr('no_terms'));
    final list = all
        .where((g) => q.isEmpty || '${g['term']} ${g['tr']} ${g['def']}'.toLowerCase().contains(q.toLowerCase()))
        .toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      TextField(
        onChanged: (v) => setState(() => q = v),
        decoration: InputDecoration(hintText: tr('search'), prefixIcon: const Icon(Icons.search_rounded)),
      ),
      const SizedBox(height: 12),
      for (var i = 0; i < list.length; i++) FadeIn(index: i, child: GlossaryCard(item: list[i])),
    ]);
  }
}

class GlossaryCard extends StatelessWidget {
  final Map<String, dynamic> item;
  const GlossaryCard({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${item['term'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          if ('${item['tr'] ?? ''}'.isNotEmpty) Tag('${item['tr']}', color: context.cs.primary),
        ]),
        if ('${item['def'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('${item['def']}', style: TextStyle(color: context.sub, height: 1.5)),
        ],
      ]),
    );
  }
}

class _QuizTab extends StatelessWidget {
  final Lecture lecture;
  final Color color;
  const _QuizTab({required this.lecture, required this.color});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final list = st.exams.where((e) => e.lectureId == lecture.id).toList()..sort((a, b) => b.created.compareTo(a.created));
    return ListView(padding: const EdgeInsets.all(16), children: [
      GradButton(
          label: tr('generate'),
          icon: Icons.auto_awesome,
          gradient: gradOf(color),
          onTap: () => showQuizBuilder(context, lecture)),
      const SizedBox(height: 14),
      if (list.isEmpty) EmptyState(icon: Icons.quiz_outlined, text: tr('no_exams')),
      for (var i = 0; i < list.length; i++) FadeIn(index: i, child: ExamCardSmall(exam: list[i])),
    ]);
  }
}

// ================================================================== quiz builder
Future<void> showQuizBuilder(BuildContext context, Lecture lecture, {int? chapter}) async {
  final st = AppScope.read(context);
  final titles = lecture.chapters.map((c) => '${c['title'] ?? ''}').toList();
  var count = 15.0;
  final types = <String>{'mcq', 'tf', 'fill'};
  var level = 'medium';
  var lang = lecture.lang;
  int? scope = chapter;
  final go = await sheet<bool>(
      context,
      (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('build_quiz'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            if (titles.isNotEmpty) ...[
              Text(tr('scope'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ChoiceWrap<int>(
                options: [
                  (-1, tr('whole_lecture')),
                  for (var i = 0; i < titles.length; i++) (i, '${i + 1}'),
                ],
                selected: {scope ?? -1},
                onTap: (v) => set(() => scope = v < 0 ? null : v),
              ),
              if (scope != null) ...[
                const SizedBox(height: 6),
                Text(titles[scope!], style: TextStyle(color: c.cs.primary, fontWeight: FontWeight.w700)),
              ],
              const SizedBox(height: 14),
            ],
            Text(tr('q_count', {'n': count.round()}), style: const TextStyle(fontWeight: FontWeight.w700)),
            Slider(value: count, min: 5, max: 50, divisions: 45, label: '${count.round()}', onChanged: (v) => set(() => count = v)),
            Text(tr('q_types'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ChoiceWrap<String>(
              options: [('mcq', tr('mcq')), ('tf', tr('tf')), ('fill', tr('fill')), ('short', tr('short'))],
              selected: types,
              onTap: (v) => set(() => types.contains(v) ? types.remove(v) : types.add(v)),
            ),
            const SizedBox(height: 14),
            Text(tr('level'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ChoiceWrap<String>(
              options: [('easy', tr('easy')), ('medium', tr('medium')), ('hard', tr('hard')), ('mixed', tr('mixed'))],
              selected: {level},
              onTap: (v) => set(() => level = v),
            ),
            const SizedBox(height: 14),
            Text(tr('q_lang'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ChoiceWrap<String>(
              options: [('auto', tr('like_lecture')), ('ar', tr('arabic')), ('en', tr('english'))],
              selected: {lang},
              onTap: (v) => set(() => lang = v),
            ),
            const SizedBox(height: 20),
            GradButton(label: tr('generate'), icon: Icons.auto_awesome, onTap: () => Navigator.pop(c, true)),
          ]));
  if (go != true || !context.mounted) return;
  if (types.isEmpty) {
    toast(context, tr('need_type'));
    return;
  }
  final err = st.quotaError();
  if (err != null) {
    showMessage(context, tr('error'), err);
    return;
  }
  final res = await runBusy<Map<String, dynamic>>(context, tr('generating'), (step) async {
    final parts = await buildParts(lecture.sources);
    return generateQuestions(Ai.of(st), parts,
        count: count.round(), types: types.toList(), level: level, lang: lang, chapterTitles: titles, focusChapter: scope);
  });
  if (res == null || !context.mounted) return;
  final qs = asMapList(res['questions']);
  final name = scope == null ? '${lecture.analysis['title'] ?? lecture.title}' : titles[scope!];
  final exam = Exam(
    id: newId(),
    subjectId: lecture.subjectId,
    lectureId: lecture.id,
    title: '${res['title']}'.trim().isEmpty ? name : '${res['title']}',
    kind: scope == null ? 'lecture' : 'chapter',
    questions: qs,
    model: st.model,
  );
  st.exams.add(exam);
  st.addUsage();
  toast(context, tr('generated', {'n': qs.length}));
  startQuizFlow(context, exam);
}
