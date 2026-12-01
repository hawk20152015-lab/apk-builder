import 'package:flutter/material.dart';

import 'bank.dart';
import 'cards.dart';
import 'i18n.dart';
import 'lecture.dart';
import 'onboarding.dart';
import 'quiz.dart';
import 'state.dart';
import 'study.dart';
import 'ui.dart';

void openSubject(BuildContext context, Subject s, {int tab = 0}) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => SubjectPage(subjectId: s.id, initialTab: tab)));
}

void openPastPapers(BuildContext context, Subject s) => openSubject(context, s, tab: 1);
void openEvaluation(BuildContext context, Subject s) => openSubject(context, s, tab: 3);

Future<void> editSubject(BuildContext context, {Subject? subject}) async {
  final st = AppScope.read(context);
  final name = TextEditingController(text: subject?.name ?? '');
  var color = subject?.color ?? st.subjects.length % subjectColors.length;
  DateTime? date = subject?.examDate;
  final ok = await sheet<bool>(
      context,
      (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(subject == null ? tr('new_subject') : tr('edit'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            TextField(
              controller: name,
              autofocus: subject == null,
              decoration: InputDecoration(hintText: tr('subject_name'), prefixIcon: const Icon(Icons.book_outlined)),
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (var i = 0; i < subjectColors.length; i++)
                GestureDetector(
                  onTap: () => set(() => color = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: gradOf(subjectColors[i]),
                      shape: BoxShape.circle,
                      border: Border.all(color: color == i ? c.cs.onSurface : Colors.transparent, width: 3),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            SoftCard(
              color: c.soft,
              onTap: () async {
                final now = DateTime.now();
                final first = now.subtract(const Duration(days: 1));
                final init = (date != null && date!.isAfter(first)) ? date! : now.add(const Duration(days: 14));
                final d = await showDatePicker(
                  context: c,
                  initialDate: init,
                  firstDate: first,
                  lastDate: now.add(const Duration(days: 365)),
                );
                if (d != null) set(() => date = d);
              },
              child: Row(children: [
                Icon(Icons.event_rounded, color: c.cs.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(tr('exam_date'), style: const TextStyle(fontWeight: FontWeight.w700))),
                Text(date == null ? tr('choose_date') : '${date!.year}/${date!.month}/${date!.day}',
                    style: TextStyle(color: c.cs.primary, fontWeight: FontWeight.w700)),
              ]),
            ),
            const SizedBox(height: 18),
            GradButton(label: tr('save'), icon: Icons.check_rounded, onTap: () => Navigator.pop(c, true)),
          ]));
  if (ok != true || name.text.trim().isEmpty) return;
  if (subject == null) {
    st.subjects.add(Subject(id: newId(), name: name.text.trim(), color: color, examDate: date));
  } else {
    subject.name = name.text.trim();
    subject.color = color;
    subject.examDate = date;
  }
  st.touch();
}

// ================================================================== list
class SubjectsPage extends StatelessWidget {
  const SubjectsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('subjects')), actions: [
        IconButton(tooltip: tr('my_stage'), icon: const Icon(Icons.school_outlined), onPressed: () => openStageSetup(context)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editSubject(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('new_subject')),
      ),
      body: st.subjects.isEmpty
          ? EmptyState(
              icon: Icons.auto_stories_outlined,
              text: tr('no_subjects'),
              action: GradButton(label: tr('my_stage'), icon: Icons.school_rounded, expand: false, onTap: () => openStageSetup(context)))
          : LayoutBuilder(builder: (c, box) {
              final cols = box.maxWidth > 700 ? 2 : 1;
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 132),
                itemCount: st.subjects.length,
                itemBuilder: (c, i) => FadeIn(index: i, child: _SubjectCard(subject: st.subjects[i])),
              );
            }),
    );
  }
}

class _SubjectCard extends StatelessWidget {
  final Subject subject;
  const _SubjectCard({required this.subject});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final color = subjectColor(subject.color);
    final n = st.lecturesOf(subject.id).length;
    final r = st.readiness(subject.id);
    final d = daysUntil(subject.examDate);
    return SoftCard(
      onTap: () => openSubject(context, subject),
      padding: EdgeInsets.zero,
      child: Row(children: [
        Container(
          width: 8,
          decoration: BoxDecoration(
            gradient: gradOf(color),
            borderRadius: const BorderRadiusDirectional.horizontal(start: Radius.circular(22)).resolve(Directionality.of(context)),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(subject.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              if (subject.tag.isNotEmpty)
                Text(subject.tag, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.sub, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                Tag(tr('n_lectures', {'n': n}), color: color, icon: Icons.description_outlined),
                if (subject.examDate != null && d >= 0)
                  Tag(d == 0 ? tr('exam_day') : tr('days_left', {'n': d}),
                      color: d <= 3 ? badColor : warnColor, icon: Icons.alarm_rounded),
              ]),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 16),
          child: Ring(
            value: (r ?? 0) / 100,
            size: 62,
            stroke: 7,
            color: color,
            track: color.withValues(alpha: 0.15),
            child: Text(r == null ? '—' : '${r.round()}%',
                style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 14)),
          ),
        ),
      ]),
    );
  }
}

// ================================================================== detail
class SubjectPage extends StatelessWidget {
  final String subjectId;
  final int initialTab;
  const SubjectPage({super.key, required this.subjectId, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final s = st.subject(subjectId);
    if (s == null) return const Scaffold();
    final color = subjectColor(s.color);
    final d = daysUntil(s.examDate);
    return DefaultTabController(
      length: 4,
      initialIndex: initialTab,
      child: Scaffold(
        body: NestedScrollView(
          headerSliverBuilder: (c, inner) => [
            SliverAppBar(
              pinned: true,
              expandedHeight: 190,
              foregroundColor: Colors.white,
              backgroundColor: color,
              actions: [
                IconButton(
                    tooltip: tr('bank'),
                    icon: const Icon(Icons.account_balance_outlined),
                    onPressed: () => openBank(context, s)),
                IconButton(
                    tooltip: tr('cards'),
                    icon: const Icon(Icons.style_outlined),
                    onPressed: () {
                      if (!st.cards.any((c) => c['subj'] == s.id)) {
                        toast(context, tr('no_cards'));
                        return;
                      }
                      openReview(context, subjectId: s.id, all: st.dueCards(subjectId: s.id).isEmpty);
                    }),
                IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => editSubject(context, subject: s)),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirm(context, tr('delete'), tr('delete_q'), yes: tr('yes_delete'), danger: true)) {
                      st.deleteSubject(s);
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: Container(
                  decoration: BoxDecoration(gradient: gradOf(color)),
                  padding: EdgeInsets.fromLTRB(20, MediaQuery.of(c).padding.top + 56, 20, 60),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Tag(
                          s.examDate == null
                              ? tr('no_date')
                              : (d == 0 ? tr('exam_day') : (d < 0 ? '${s.examDate!.year}/${s.examDate!.month}/${s.examDate!.day}' : tr('days_left', {'n': d}))),
                          color: Colors.white,
                          icon: Icons.alarm_rounded),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => openNightReview(context, s),
                        borderRadius: BorderRadius.circular(20),
                        child: Tag(tr('night_review'), color: Colors.white, icon: Icons.nights_stay_outlined),
                      ),
                    ]),
                  ]),
                ),
              ),
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                indicatorColor: Colors.white,
                indicatorWeight: 3,
                dividerColor: Colors.transparent,
                labelStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w800, fontSize: 14.5),
                tabs: [
                  Tab(text: tr('tab_lectures')),
                  Tab(text: tr('tab_past')),
                  Tab(text: tr('tab_exams')),
                  Tab(text: tr('tab_eval')),
                ],
              ),
            ),
          ],
          body: TabBarView(children: [
            _LecturesTab(subject: s),
            PastPapersView(subject: s),
            _ExamsTab(subject: s),
            EvaluationView(subject: s),
          ]),
        ),
      ),
    );
  }
}

class _LecturesTab extends StatelessWidget {
  final Subject subject;
  const _LecturesTab({required this.subject});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final list = st.lecturesOf(subject.id);
    return ListView(padding: const EdgeInsets.all(16), children: [
      GradButton(
          label: tr('add_lecture'),
          icon: Icons.note_add_outlined,
          gradient: gradOf(subjectColor(subject.color)),
          onTap: () => openNewLecture(context, subject)),
      const SizedBox(height: 14),
      if (list.isEmpty) EmptyState(icon: Icons.description_outlined, text: tr('no_lectures')),
      for (var i = 0; i < list.length; i++) FadeIn(index: i, child: LectureTile(lecture: list[i])),
    ]);
  }
}

class LectureTile extends StatelessWidget {
  final Lecture lecture;
  const LectureTile({super.key, required this.lecture});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final s = st.subject(lecture.subjectId);
    final color = subjectColor(s?.color ?? 0);
    final chapters = lecture.chapters.length;
    return SoftCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: () => openLecture(context, lecture),
      child: Row(children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(gradient: gradOf(color), borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.auto_stories_rounded, color: Colors.white),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${lecture.analysis['title'] ?? lecture.title}',
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
                [
                  if (s != null) s.name,
                  if (chapters > 0) tr('n_chapters', {'n': chapters}) else tr('not_analyzed'),
                ].join(' • '),
                style: TextStyle(color: context.sub, fontSize: 12.5)),
          ]),
        ),
        Icon(isAr ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: context.sub),
      ]),
    );
  }
}

class _ExamsTab extends StatelessWidget {
  final Subject subject;
  const _ExamsTab({required this.subject});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final list = st.examsOf(subject.id);
    if (list.isEmpty) return EmptyState(icon: Icons.quiz_outlined, text: tr('no_exams'));
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (c, i) => FadeIn(index: i, child: ExamTile(exam: list[i])),
    );
  }
}

class ExamTile extends StatelessWidget {
  final Exam exam;
  const ExamTile({super.key, required this.exam});

  static const kindIcons = {
    'lecture': Icons.quiz_outlined,
    'chapter': Icons.segment_rounded,
    'past': Icons.history_edu_outlined,
    'flash': Icons.flash_on_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final best = st.bestScore(exam.id);
    final color = best == null ? context.sub : (best >= 50 ? okColor : badColor);
    return SoftCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: () => examActions(context, exam),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: context.cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
          child: Icon(kindIcons[exam.kind] ?? Icons.quiz_outlined, color: context.cs.primary),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(exam.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 4),
            Text(tr('n_q', {'n': exam.questions.length}), style: TextStyle(color: context.sub, fontSize: 12.5)),
          ]),
        ),
        Tag(best == null ? tr('not_taken') : '${best.round()}%', color: color),
      ]),
    );
  }
}
