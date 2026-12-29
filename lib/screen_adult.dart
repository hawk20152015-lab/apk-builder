import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'scope.dart';
import 'screen_home.dart';
import 'theme.dart';

/// منطقة الكبار: التقارير، الأطفال، الإعدادات.
class AdultScreen extends StatelessWidget {
  const AdultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('للأخصائي والأهل'),
          bottom: const TabBar(
            labelStyle: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w600),
            tabs: [
              Tab(icon: Icon(Icons.insights_rounded), text: 'التقرير'),
              Tab(icon: Icon(Icons.people_alt_rounded), text: 'الأطفال'),
              Tab(icon: Icon(Icons.tune_rounded), text: 'الإعدادات'),
            ],
          ),
        ),
        body: const TabBarView(children: [_ReportTab(), _ChildrenTab(), _SettingsTab()]),
      ),
    );
  }
}

class _ReportTab extends StatefulWidget {
  const _ReportTab();

  @override
  State<_ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends State<_ReportTab> {
  String? childId;
  final noteCtrl = TextEditingController();

  @override
  void dispose() {
    noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context).state;
    if (st.children.isEmpty) {
      return const Center(child: Text('ماكو أطفال بعد. ضيف طفل من تبويب الأطفال.'));
    }
    final child = st.children.firstWhere((c) => c.id == childId, orElse: () => st.children.first);
    final r = st.report(child);
    final tt = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Text('الطفل: ', style: TextStyle(fontSize: 20)),
            DropdownButton<String>(
              value: child.id,
              style: const TextStyle(fontSize: 20, color: Calm.text),
              items: [
                for (final c in st.children) DropdownMenuItem(value: c.id, child: Text(c.nickname)),
              ],
              onChanged: (v) => setState(() => childId = v),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: st.reportText(child)));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('انسخ التقرير')));
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('نسخ التقرير'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _stat('الجلسات', '${r.sessions}'),
            _stat('تمارين مكتملة', '${r.completed}'),
            _stat('آخر جلسة', r.lastSession == null ? '-' : fmtDate(r.lastSession!)),
          ],
        ),
        const SizedBox(height: 16),
        Text('حسب التمرين', style: tt.titleLarge),
        const SizedBox(height: 8),
        Card(
          color: Calm.card,
          child: Column(
            children: [
              for (final e in r.perActivity.entries)
                ListTile(title: Text(activityNames[e.key]!), trailing: Text('${e.value}', style: tt.titleMedium)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('آخر التمارين', style: tt.titleLarge),
        const SizedBox(height: 8),
        if (r.recent.isEmpty) const Text('ماكو تمارين مسجلة بعد.'),
        for (final e in r.recent)
          ListTile(
            leading: Icon(e.completed ? Icons.check_circle_rounded : Icons.timelapse_rounded,
                color: e.completed ? Calm.good : Calm.muted),
            title: Text(activityNames[e.activity] ?? e.activity),
            subtitle: Text('${fmtDate(e.at)}${e.detail.isEmpty ? '' : '  •  ${e.detail}'}'),
          ),
        const SizedBox(height: 16),
        Text('ملاحظات الأخصائي', style: tt.titleLarge),
        const SizedBox(height: 8),
        TextField(
          controller: noteCtrl,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'اكتب ملاحظة عن الجلسة'),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton(
            onPressed: () {
              st.addNote(child.id, noteCtrl.text);
              noteCtrl.clear();
            },
            child: const Text('حفظ الملاحظة'),
          ),
        ),
        for (final n in r.notes) ListTile(title: Text(n.text), subtitle: Text(fmtDate(n.at))),
        const SizedBox(height: 16),
        const Text('هذا تقرير استخدام فقط، مو تقييم طبي. التقييم يسويه الأخصائي بأداته المعتادة.',
            style: TextStyle(color: Calm.muted, fontSize: 15)),
      ],
    );
  }

  Widget _stat(String label, String value) => Container(
        width: 200,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Calm.card, borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Calm.muted, fontSize: 16)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

class _ChildrenTab extends StatelessWidget {
  const _ChildrenTab();

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context).state;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(
          onPressed: () async {
            final name = await askNickname(context);
            if (name != null && name.isNotEmpty) st.addChild(name);
          },
          icon: const Icon(Icons.person_add_rounded),
          label: const Text('إضافة طفل'),
        ),
        const SizedBox(height: 12),
        for (final c in st.children)
          Card(
            color: Calm.card,
            child: ListTile(
              leading: const Text('🧒', style: TextStyle(fontSize: 30)),
              title: Text(c.nickname, style: const TextStyle(fontSize: 20)),
              subtitle: Text('أضيف: ${fmtDate(c.created)}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'تعديل الاسم',
                    icon: const Icon(Icons.edit_rounded),
                    onPressed: () async {
                      final name = await askNickname(context, initial: c.nickname);
                      if (name != null && name.isNotEmpty) st.renameChild(c, name);
                    },
                  ),
                  IconButton(
                    tooltip: 'حذف الطفل وبياناته',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text('حذف ${c.nickname}؟'),
                          content: const Text('راح تنمسح كل جلساته وتقاريره وملاحظاته من هذا الجهاز، وما ترجع.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
                            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
                          ],
                        ),
                      );
                      if (ok == true) st.deleteChild(c);
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SettingsTab extends StatelessWidget {
  const _SettingsTab();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final st = scope.state;
    final s = st.settings;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          title: const Text('صوت الشخصية'),
          value: s.voiceOn,
          onChanged: (v) => st.updateSettings((x) => x.voiceOn = v),
        ),
        ListTile(
          title: const Text('سرعة الكلام'),
          subtitle: Slider(
            value: s.speechRate,
            min: 0.2,
            max: 0.7,
            divisions: 10,
            onChanged: (v) => st.updateSettings((x) => x.speechRate = v),
          ),
        ),
        ListTile(
          title: const Text('علو الصوت'),
          subtitle: Slider(
            value: s.volume,
            min: 0.1,
            max: 1.0,
            divisions: 9,
            onChanged: (v) => st.updateSettings((x) => x.volume = v),
          ),
        ),
        SwitchListTile(
          title: const Text('تقليل الحركة'),
          subtitle: const Text('الشخصية تبقى ثابتة بدون اهتزاز أو رمش'),
          value: s.reduceMotion,
          onChanged: (v) => st.updateSettings((x) => x.reduceMotion = v),
        ),
        ListTile(
          leading: const Icon(Icons.record_voice_over_rounded),
          title: const Text('جرّب الصوت'),
          onTap: () => scope.voice.say(scope.content.line('hello', {'name': 'حبيبي'}), audioKey: 'hello'),
        ),
        const Divider(height: 32),
        Card(
          color: Calm.card,
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('عن التطبيق', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                SizedBox(height: 8),
                Text('صديقي: أداة تدعم جلسات الأخصائي والأهل للأطفال. مو علاج ولا تشخيص، وما تغني عن الأخصائي.'),
                SizedBox(height: 6),
                Text('يشتغل بالكامل بدون إنترنت. يحفظ على هذا الجهاز بس: اسم مستعار للطفل، نتائج التمارين، وملاحظات الأخصائي. ما يستخدم كاميرا ولا يسجل صوت الطفل.'),
                SizedBox(height: 6),
                Text('الجلسة لازم تكون بوجود شخص كبير.'),
                SizedBox(height: 12),
                Text('© 2026 عمر كريم', style: TextStyle(color: Calm.muted)),
                Text('نسخة تجريبية 0.1', style: TextStyle(color: Calm.muted)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
