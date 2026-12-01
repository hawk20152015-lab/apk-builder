import 'package:flutter/material.dart';

import 'curriculum.dart';
import 'i18n.dart';
import 'state.dart';
import 'ui.dart';

void openStageSetup(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StageSetupPage()));
}

/// Choose study stage (school grade/branch or college) and create the subjects.
class StageSetupPage extends StatefulWidget {
  final bool firstRun;
  final VoidCallback? onDone;
  const StageSetupPage({super.key, this.firstRun = false, this.onDone});

  @override
  State<StageSetupPage> createState() => _StageSetupPageState();
}

class _StageSetupPageState extends State<StageSetupPage> {
  String? stage;
  int grade = 0;
  String branch = '';
  final picked = <String>{};
  final college = TextEditingController();
  final custom = TextEditingController();
  List<String> extra = [];

  StageInfo? get info => stage == null ? null : stages.firstWhere((s) => s.key == stage);

  List<String> get subjects => stage == null || stage == 'college' || grade == 0
      ? <String>[]
      : [...subjectsFor(stage!, grade, branch), ...extra];

  void _pickStage(String k) {
    setState(() {
      stage = k;
      final i = info!;
      grade = i.grades.isEmpty ? 0 : i.grades.first;
      branch = i.branches.isEmpty ? '' : i.branches.first.$1;
      _resetPicked();
    });
  }

  void _resetPicked() {
    picked
      ..clear()
      ..addAll(subjects);
  }

  void _finish() {
    final st = AppScope.read(context);
    if (stage == null) return;
    st.settings['stage'] = stage;
    st.settings['grade'] = '$grade';
    st.settings['branch'] = branch;
    st.settings['college'] = college.text.trim();
    st.settings['onboarded'] = '1';
    var added = 0;
    if (stage != 'college') {
      final tag = stageLabel(stage!, grade, branch);
      final existing = st.subjects.map((s) => '${s.name}|${s.tag}').toSet();
      var color = st.subjects.length;
      for (final name in subjects) {
        if (!picked.contains(name) || existing.contains('$name|$tag')) continue;
        st.subjects.add(Subject(id: newId(), name: name, color: color++ % subjectColors.length, tag: tag));
        added++;
      }
    }
    st.touch();
    toast(context, stage == 'college' ? tr('college_hint') : tr('subjects_added', {'n': added}));
    if (widget.onDone != null) {
      widget.onDone!();
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = info;
    return Scaffold(
      appBar: AppBar(title: Text(tr('my_stage')), automaticallyImplyLeading: !widget.firstRun),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 30), children: [
        if (widget.firstRun)
          SoftCard(
            gradient: Grad.main,
            child: Row(children: [
              const Icon(Icons.school_rounded, color: Colors.white, size: 34),
              const SizedBox(width: 12),
              Expanded(child: Text(tr('stage_intro'), style: const TextStyle(color: Colors.white, height: 1.55))),
            ]),
          ),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (c, box) {
          final cols = box.maxWidth > 600 ? 4 : 2;
          const icons = {
            'intermediate': Icons.menu_book_rounded,
            'preparatory': Icons.science_rounded,
            'vocational': Icons.engineering_rounded,
            'college': Icons.account_balance_rounded,
          };
          return GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.5,
            children: [
              for (var k = 0; k < stages.length; k++)
                FadeIn(
                  index: k,
                  child: SoftCard(
                    gradient: stage == stages[k].key ? gradOf(subjectColors[k]) : null,
                    onTap: () => _pickStage(stages[k].key),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(icons[stages[k].key], size: 32, color: stage == stages[k].key ? Colors.white : subjectColors[k]),
                      const SizedBox(height: 8),
                      Text(isAr ? stages[k].nameAr : stages[k].nameEn,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: stage == stages[k].key ? Colors.white : null)),
                    ]),
                  ),
                ),
            ],
          );
        }),
        if (i != null && i.key != 'college') ...[
          SectionTitle(tr('grade'), icon: Icons.stairs_rounded),
          ChoiceWrap<int>(
            options: [for (final g in i.grades) (g, (isAr ? gradeNamesAr : gradeNamesEn)[g]!)],
            selected: {grade},
            onTap: (v) => setState(() {
              grade = v;
              _resetPicked();
            }),
          ),
          if (i.branches.isNotEmpty) ...[
            SectionTitle(tr('branch'), icon: Icons.call_split_rounded),
            ChoiceWrap<String>(
              options: [for (final b in i.branches) (b.$1, isAr ? b.$2 : b.$3)],
              selected: {branch},
              onTap: (v) => setState(() {
                branch = v;
                _resetPicked();
              }),
            ),
          ],
          SectionTitle(tr('subjects_of', {'g': stageLabel(stage!, grade, branch, ar: isAr)}), icon: Icons.checklist_rounded),
          if (isMinisterial(stage!, grade))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Tag(tr('ministerial'), color: badColor, icon: Icons.workspace_premium_outlined),
            ),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              for (final s in subjects)
                CheckboxListTile(
                  dense: true,
                  value: picked.contains(s),
                  title: Text(s, style: const TextStyle(fontWeight: FontWeight.w600)),
                  onChanged: (v) => setState(() => v == true ? picked.add(s) : picked.remove(s)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                child: Row(children: [
                  Expanded(child: TextField(controller: custom, decoration: InputDecoration(hintText: tr('add_other_subject')))),
                  IconButton(
                    icon: const Icon(Icons.add_circle_rounded),
                    color: context.cs.primary,
                    onPressed: () {
                      final t = custom.text.trim();
                      if (t.isEmpty) return;
                      setState(() {
                        extra.add(t);
                        picked.add(t);
                        custom.clear();
                      });
                    },
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          Text(tr('books_note'), style: TextStyle(color: context.sub, fontSize: 12.5, height: 1.5)),
        ],
        if (i != null && i.key == 'college') ...[
          const SizedBox(height: 14),
          TextField(
            controller: college,
            decoration: InputDecoration(hintText: tr('college_name'), prefixIcon: const Icon(Icons.account_balance_outlined)),
          ),
          const SizedBox(height: 10),
          Text(tr('college_hint'), style: TextStyle(color: context.sub, height: 1.5)),
        ],
        const SizedBox(height: 18),
        GradButton(label: tr('continue'), icon: Icons.check_rounded, onTap: stage == null ? null : _finish),
        if (widget.firstRun) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () {
                final st = AppScope.read(context);
                st.settings['onboarded'] = '1';
                st.touch();
                widget.onDone?.call();
              },
              child: Text(tr('skip')),
            ),
          ),
        ],
      ]),
    );
  }
}
