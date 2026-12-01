// بطاقات الحفظ بالتكرار المتباعد  © عمر كريم
import 'dart:math';

import 'package:flutter/material.dart';

import 'ai.dart';
import 'i18n.dart';
import 'sources.dart';
import 'state.dart';
import 'ui.dart';

void openReview(BuildContext context, {String? subjectId, String? lectureId, bool all = false}) {
  Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReviewPage(subjectId: subjectId, lectureId: lectureId, all: all)));
}

/// Builds cards from the lecture glossary (no AI needed).
int cardsFromGlossary(AppState st, Lecture l) {
  final items = <(String, String)>[];
  for (final g in l.glossary) {
    final term = '${g['term'] ?? ''}'.trim();
    final def = '${g['def'] ?? ''}'.trim();
    final trn = '${g['tr'] ?? ''}'.trim();
    if (term.isEmpty || def.isEmpty) continue;
    items.add((term, trn.isEmpty ? def : '$def\n($trn)'));
  }
  for (final c in l.chapters) {
    for (final f in asStrList(c['formulas'])) {
      items.add(('${tr('formula_of')}: ${c['title'] ?? ''}', f));
    }
  }
  return st.addCards(l.subjectId, l.id, items);
}

Future<void> cardsWithAi(BuildContext context, Lecture l) async {
  final st = AppScope.read(context);
  final err = st.quotaError();
  if (err != null) {
    showMessage(context, tr('error'), err);
    return;
  }
  final ctx = lectureContext([l], maxChars: 24000);
  if (ctx.trim().isEmpty) {
    toast(context, tr('analyze_first'));
    return;
  }
  final res = await runBusy<List<(String, String)>>(
      context, tr('making_cards'), (_) => makeFlashcards(Ai.of(st, cheap: true), ctx, l.lang, 25));
  if (res == null) return;
  st.addUsage();
  final n = st.addCards(l.subjectId, l.id, res);
  if (context.mounted) toast(context, tr('cards_added', {'n': n}));
}

// ================================================================== lecture tab
class CardsTab extends StatelessWidget {
  final Lecture lecture;
  const CardsTab({super.key, required this.lecture});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final list = st.cards.where((c) => c['lec'] == lecture.id).toList();
    final due = st.dueCards(lectureId: lecture.id).length;
    final learned = list.where((c) => ((c['reps'] ?? 0) as num) >= 3).length;
    return ListView(padding: const EdgeInsets.all(16), children: [
      SoftCard(
        gradient: Grad.fresh,
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('cards_due', {'n': due}),
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(tr('cards_stats', {'a': list.length, 'b': learned}), style: const TextStyle(color: Colors.white70)),
            ]),
          ),
          const Icon(Icons.style_rounded, color: Colors.white, size: 40),
        ]),
      ),
      const SizedBox(height: 12),
      if (list.isNotEmpty)
        GradButton(
            label: due > 0 ? tr('review_now') : tr('review_all'),
            icon: Icons.play_arrow_rounded,
            onTap: () => openReview(context, lectureId: lecture.id, all: due == 0)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: TonalButton(
              label: tr('cards_from_terms'),
              icon: Icons.translate_rounded,
              onTap: () {
                final n = cardsFromGlossary(st, lecture);
                toast(context, n == 0 ? tr('no_new_cards') : tr('cards_added', {'n': n}));
              }),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TonalButton(
              label: tr('cards_ai'), icon: Icons.auto_awesome, color: okColor, onTap: () => cardsWithAi(context, lecture)),
        ),
      ]),
      const SizedBox(height: 10),
      TonalButton(label: tr('card_add_manual'), icon: Icons.add_rounded, color: warnColor, onTap: () => editCard(context, lecture)),
      const SizedBox(height: 14),
      if (list.isEmpty) EmptyState(icon: Icons.style_outlined, text: tr('no_cards')),
      for (var i = 0; i < list.length; i++)
        FadeIn(
          index: min(i, 10),
          child: SoftCard(
            margin: const EdgeInsets.only(bottom: 10),
            onTap: () => editCard(context, lecture, card: list[i]),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${list[i]['front']}', style: const TextStyle(fontWeight: FontWeight.w800, height: 1.4)),
                  const SizedBox(height: 4),
                  Text('${list[i]['back']}',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.sub, height: 1.4)),
                ]),
              ),
              const SizedBox(width: 8),
              Tag(_dueLabel(list[i]), color: context.cs.primary),
            ]),
          ),
        ),
    ]);
  }
}

String _dueLabel(Map<String, dynamic> c) {
  final d = DateTime.tryParse('${c['due'] ?? ''}');
  final n = daysUntil(d);
  if (n <= 0) return tr('today');
  return tr('in_days', {'n': n});
}

Future<void> editCard(BuildContext context, Lecture l, {Map<String, dynamic>? card}) async {
  final st = AppScope.read(context);
  final f = TextEditingController(text: '${card?['front'] ?? ''}');
  final b = TextEditingController(text: '${card?['back'] ?? ''}');
  final r = await sheet<String>(
      context,
      (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(card == null ? tr('card_add_manual') : tr('edit'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(controller: f, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: tr('card_front'))),
            const SizedBox(height: 10),
            TextField(controller: b, maxLines: 5, minLines: 2, decoration: InputDecoration(labelText: tr('card_back'))),
            const SizedBox(height: 14),
            Row(children: [
              if (card != null) ...[
                Expanded(child: TonalButton(label: tr('delete'), icon: Icons.delete_outline, color: badColor, onTap: () => Navigator.pop(c, 'del'))),
                const SizedBox(width: 10),
              ],
              Expanded(child: GradButton(label: tr('save'), icon: Icons.check_rounded, height: 50, onTap: () => Navigator.pop(c, 'save'))),
            ]),
          ]));
  if (r == 'del' && card != null) {
    st.cards.remove(card);
    st.deleted.add('${card['id']}');
    st.touch();
  } else if (r == 'save') {
    if (f.text.trim().isEmpty || b.text.trim().isEmpty) return;
    if (card == null) {
      st.addCards(l.subjectId, l.id, [(f.text, b.text)]);
    } else {
      card['front'] = f.text.trim();
      card['back'] = b.text.trim();
      st.touch();
    }
  }
}

// ================================================================== review session
class ReviewPage extends StatefulWidget {
  final String? subjectId;
  final String? lectureId;
  final bool all;
  const ReviewPage({super.key, this.subjectId, this.lectureId, this.all = false});

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late List<Map<String, dynamic>> queue;
  int done = 0;
  int correct = 0;
  bool flipped = false;

  @override
  void initState() {
    super.initState();
    final st = AppScope.read(context);
    queue = widget.all
        ? st.cards
            .where((c) =>
                (widget.subjectId == null || c['subj'] == widget.subjectId) &&
                (widget.lectureId == null || c['lec'] == widget.lectureId))
            .toList()
        : st.dueCards(subjectId: widget.subjectId, lectureId: widget.lectureId);
    queue.shuffle();
    if (queue.length > 60) queue = queue.sublist(0, 60);
  }

  void _rate(int q) {
    final st = AppScope.read(context);
    final c = queue.removeAt(0);
    st.reviewCard(c, q);
    done++;
    if (q >= 3) {
      correct++;
    } else {
      queue.insert(min(queue.length, 3), c); // show it again shortly
    }
    setState(() => flipped = false);
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    if (queue.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('cards'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.celebration_rounded, size: 72, color: okColor),
              const SizedBox(height: 12),
              Text(done == 0 ? tr('no_due') : tr('review_done', {'n': done}),
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(tr('streak_n', {'n': st.streak}), style: TextStyle(color: context.sub)),
              const SizedBox(height: 20),
              GradButton(label: tr('close'), expand: false, onTap: () => Navigator.pop(context)),
            ]),
          ),
        ),
      );
    }
    final c = queue.first;
    final total = done + queue.length;
    return Scaffold(
      appBar: AppBar(title: Text(tr('cards')), actions: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 14),
          child: Center(child: Tag('${queue.length}', color: context.cs.primary, icon: Icons.style_outlined)),
        ),
      ]),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Bar(value: total == 0 ? 0 : done / total, color: context.cs.primary, height: 7),
          const SizedBox(height: 16),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => flipped = !flipped),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (child, a) => ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: child)),
                child: SoftCard(
                  key: ValueKey('${c['id']}$flipped'),
                  gradient: flipped ? null : Grad.main,
                  padding: const EdgeInsets.all(24),
                  child: SizedBox.expand(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(flipped ? tr('answer') : tr('question'),
                          style: TextStyle(color: flipped ? context.sub : Colors.white70, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 14),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Text(flipped ? '${c['back']}' : '${c['front']}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: flipped ? null : Colors.white,
                                  fontSize: flipped ? 18 : 22,
                                  fontWeight: FontWeight.w800,
                                  height: 1.6)),
                        ),
                      ),
                      if (!flipped) ...[
                        const SizedBox(height: 18),
                        Text(tr('tap_to_flip'), style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (!flipped)
            GradButton(label: tr('show_answer'), icon: Icons.flip_rounded, onTap: () => setState(() => flipped = true))
          else
            Row(children: [
              for (final x in [
                (0, tr('rate_again'), badColor),
                (3, tr('rate_hard'), warnColor),
                (4, tr('rate_good'), okColor),
                (5, tr('rate_easy'), const Color(0xFF3B82F6)),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: TonalButton(label: x.$2, color: x.$3, onTap: () => _rate(x.$1)),
                  ),
                ),
            ]),
        ]),
      ),
    );
  }
}
