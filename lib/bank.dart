// بنك الأسئلة الوزارية  © عمر كريم
import 'package:flutter/material.dart';

import 'cloud.dart';
import 'config.dart';
import 'i18n.dart';
import 'quiz.dart';
import 'state.dart';
import 'ui.dart';

void openBank(BuildContext context, Subject s) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => BankPage(subject: s)));
}

class BankPage extends StatefulWidget {
  final Subject subject;
  const BankPage({super.key, required this.subject});

  @override
  State<BankPage> createState() => _BankPageState();
}

class _BankPageState extends State<BankPage> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  bool offline = false;
  String year = '';
  String chapter = '';

  String get stage => widget.subject.tag;

  @override
  void initState() {
    super.initState();
    final st = AppScope.read(context);
    final cached = asMap(st.bank[Cloud.bankKey(stage, widget.subject.name)]);
    items = asMapList(cached['items']);
    _load();
  }

  Future<void> _load() async {
    final st = AppScope.read(context);
    if (!cloudEnabled || stage.isEmpty) {
      setState(() => loading = false);
      return;
    }
    final r = await Cloud.fetchBank(st, stage, widget.subject.name);
    if (!mounted) return;
    setState(() {
      loading = false;
      offline = r == null;
      if (r != null) items = r;
    });
  }

  List<Map<String, dynamic>> get filtered => items.where((e) {
        if (year.isNotEmpty && '${e['year'] ?? ''} ${e['round'] ?? ''}'.trim() != year) return false;
        if (chapter.isNotEmpty && '${e['chapter'] ?? ''}' != chapter) return false;
        return true;
      }).toList();

  void _start(List<Map<String, dynamic>> list, String title) {
    if (list.isEmpty) return;
    final st = AppScope.read(context);
    final qs = <Map<String, dynamic>>[];
    for (final e in list) {
      final q = asMap(e['question']);
      if (q.isEmpty) continue;
      q['ch'] = -1;
      q['_bank'] = e['id'];
      if ('${e['year'] ?? ''}'.isNotEmpty) q['src'] = '${tr('bank_src')} ${e['year']} ${e['round'] ?? ''}'.trim();
      qs.add(q);
    }
    if (qs.isEmpty) return;
    final id = 'bank-${widget.subject.id}';
    st.exams.removeWhere((x) => x.id == id);
    final ex = Exam(id: id, subjectId: widget.subject.id, title: title, kind: 'past', questions: qs, model: 'bank');
    st.exams.add(ex);
    st.touch();
    startQuizFlow(context, ex);
  }

  @override
  Widget build(BuildContext context) {
    final years = <String>{for (final e in items) '${e['year'] ?? ''} ${e['round'] ?? ''}'.trim()}..removeWhere((x) => x.isEmpty);
    final chapters = <String>{for (final e in items) '${e['chapter'] ?? ''}'}..removeWhere((x) => x.isEmpty);
    final list = filtered;
    final sorted = years.toList()..sort((a, b) => b.compareTo(a));
    return Scaffold(
      appBar: AppBar(title: Text('${tr('bank')} — ${widget.subject.name}', maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          SoftCard(
            gradient: Grad.night,
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('bank_count', {'n': items.length}),
                      style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(stage.isEmpty ? tr('bank_no_stage') : stage, style: const TextStyle(color: Colors.white70)),
                ]),
              ),
              const Icon(Icons.account_balance_rounded, color: Colors.white, size: 40),
            ]),
          ),
          if (loading) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
          if (offline && items.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('bank_cached'), style: TextStyle(color: context.sub, fontSize: 12.5))),
          const SizedBox(height: 12),
          if (!loading && items.isEmpty)
            EmptyState(icon: Icons.hourglass_empty_rounded, text: stage.isEmpty ? tr('bank_no_stage') : tr('bank_empty'))
          else ...[
            if (sorted.isNotEmpty) ...[
              SectionTitle(tr('bank_years'), icon: Icons.event_note_outlined),
              ChoiceWrap<String>(
                options: [('', tr('all')), for (final y in sorted) (y, y)],
                selected: {year},
                onTap: (v) => setState(() => year = v),
              ),
              const SizedBox(height: 10),
            ],
            if (chapters.isNotEmpty) ...[
              SectionTitle(tr('tab_chapters'), icon: Icons.segment_rounded),
              ChoiceWrap<String>(
                options: [('', tr('all')), for (final c in chapters) (c, c)],
                selected: {chapter},
                onTap: (v) => setState(() => chapter = v),
              ),
              const SizedBox(height: 14),
            ],
            GradButton(
                label: tr('bank_start', {'n': list.length}),
                icon: Icons.play_arrow_rounded,
                onTap: () => _start(list, '${tr('bank')} — ${widget.subject.name}${year.isEmpty ? '' : ' $year'}')),
            const SizedBox(height: 10),
            TonalButton(
                label: tr('bank_random'),
                icon: Icons.shuffle_rounded,
                onTap: () => _start((list..shuffle()).take(20).toList(), '${tr('bank_random')} — ${widget.subject.name}')),
            const SizedBox(height: 16),
            for (var i = 0; i < list.length && i < 40; i++) _preview(context, list[i], i),
            if (list.length > 40)
              Center(child: Text(tr('and_more', {'n': list.length - 40}), style: TextStyle(color: context.sub))),
          ],
        ]),
      ),
    );
  }

  Widget _preview(BuildContext context, Map<String, dynamic> e, int i) {
    final q = asMap(e['question']);
    return SoftCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 4, children: [
          if ('${e['year'] ?? ''}'.isNotEmpty) Tag('${e['year']} ${e['round'] ?? ''}'.trim(), color: context.cs.primary),
          if ('${e['chapter'] ?? ''}'.isNotEmpty) Tag('${e['chapter']}', color: okColor),
          Tag(tr('${q['type'] ?? 'mcq'}'), color: context.sub),
        ]),
        const SizedBox(height: 6),
        Text('${i + 1}. ${q['q'] ?? ''}', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.5)),
      ]),
    );
  }
}
