import 'package:flutter/material.dart';

import 'ai.dart';
import 'notify.dart';
import 'auth.dart';
import 'config.dart';
import 'curriculum.dart';
import 'i18n.dart';
import 'onboarding.dart';
import 'main.dart' show appVersion;
import 'state.dart';
import 'ui.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController claudeKey;
  late final TextEditingController geminiKey;
  late final TextEditingController geminiModel;
  late final TextEditingController school;
  late final TextEditingController teacher;
  bool hideKey = true;

  @override
  void initState() {
    super.initState();
    final st = AppScope.read(context);
    claudeKey = TextEditingController(text: st.s('claudeKey'));
    geminiKey = TextEditingController(text: st.s('geminiKey'));
    geminiModel = TextEditingController(text: st.s('geminiModel'));
    school = TextEditingController(text: st.s('school'));
    teacher = TextEditingController(text: st.s('teacher'));
  }

  void _storeFields(AppState st) {
    st.settings['claudeKey'] = claudeKey.text.trim();
    st.settings['geminiKey'] = geminiKey.text.trim();
    st.settings['geminiModel'] = geminiModel.text.trim().isEmpty ? 'gemini-3.5-flash-lite' : geminiModel.text.trim();
    st.settings['school'] = school.text.trim();
    st.settings['teacher'] = teacher.text.trim();
  }

  Future<void> _test() async {
    final st = AppScope.read(context);
    _storeFields(st);
    st.touch();
    if (st.apiKey.isEmpty) {
      showMessage(context, tr('test_conn'), tr('need_key'));
      return;
    }
    final r = await runBusy<String>(context, tr('test_conn'), (_) => Ai.of(st).test());
    if (r != null && mounted) showMessage(context, tr('test_conn'), '${tr('conn_ok')}\n$r');
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final gem = st.provider == 'gemini';
    return Scaffold(
      appBar: AppBar(title: Text(tr('settings'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        if (cloudEnabled && st.settings['account'] is Map) ...[const AccountCard(), const SizedBox(height: 14)],
        SoftCard(
          onTap: () => openStageSetup(context),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(gradient: Grad.fresh, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.school_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('my_stage'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                Text(
                    st.s('stage').isEmpty
                        ? tr('choose_stage')
                        : stageLabel(st.s('stage'), int.tryParse(st.s('grade')) ?? 0, st.s('branch'),
                            ar: isAr, college: st.s('college')),
                    style: TextStyle(color: context.sub, fontSize: 12.5)),
              ]),
            ),
            Icon(isAr ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: context.sub),
          ]),
        ),
        const SizedBox(height: 14),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(tr('appearance'), icon: Icons.palette_outlined),
            ChoiceWrap<String>(
              options: [('light', tr('light')), ('dark', tr('dark')), ('system', tr('system'))],
              selected: {st.s('theme')},
              onTap: (v) => st.set('theme', v),
            ),
            const SizedBox(height: 10),
            SectionTitle(tr('ui_lang'), icon: Icons.language_rounded),
            ChoiceWrap<String>(
              options: [('auto', tr('system')), ('ar', 'العربية'), ('en', 'English')],
              selected: {st.s('lang')},
              onTap: (v) => st.set('lang', v),
            ),
            const SizedBox(height: 10),
            SectionTitle(tr('tr_lang'), icon: Icons.translate_rounded),
            ChoiceWrap<String>(
              options: [('ar', 'العربية'), ('en', 'English')],
              selected: {st.s('trLang')},
              onTap: (v) => st.set('trLang', v),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        _notifyCardFor(context, st),
        const SizedBox(height: 14),
        if (st.managed)
          SoftCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionTitle(tr('ai_service'), icon: Icons.smart_toy_outlined),
              Row(children: [
                Icon(st.apiKey.isEmpty ? Icons.cloud_off_rounded : Icons.verified_rounded,
                    color: st.apiKey.isEmpty ? warnColor : okColor),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(st.apiKey.isEmpty ? tr('service_off') : tr('service_on'),
                        style: const TextStyle(fontWeight: FontWeight.w700, height: 1.5))),
              ]),
              const SizedBox(height: 10),
              Text(tr('usage_today', {'a': st.usedToday, 'b': st.plan.daily}), style: TextStyle(color: context.sub)),
              Text(tr('usage_month', {'a': st.usedMonth, 'b': st.plan.monthly}), style: TextStyle(color: context.sub)),
              if (st.apiKey.isNotEmpty) ...[
                const SizedBox(height: 10),
                TonalButton(label: tr('test_conn'), icon: Icons.wifi_tethering_rounded, color: okColor, onTap: _test),
              ],
            ]),
          )
        else
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(tr('provider'), icon: Icons.smart_toy_outlined),
            ChoiceWrap<String>(
              options: [('gemini', tr('gemini_free')), ('claude', 'Claude')],
              selected: {st.provider},
              onTap: (v) {
                _storeFields(st);
                st.set('provider', v);
              },
            ),
            const SizedBox(height: 12),
            Text(gem ? tr('gemini_note') : tr('claude_note'), style: TextStyle(color: context.sub, fontSize: 12.5, height: 1.5)),
            const SizedBox(height: 12),
            TextField(
              controller: gem ? geminiKey : claudeKey,
              obscureText: hideKey,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: '${gem ? 'Gemini' : 'Claude'} ${tr('api_key')}',
                hintText: gem ? 'AIza...' : 'sk-ant-...',
                prefixIcon: const Icon(Icons.key_rounded),
                suffixIcon: IconButton(
                    icon: Icon(hideKey ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => hideKey = !hideKey)),
              ),
              onChanged: (_) => _storeFields(st),
            ),
            const SizedBox(height: 12),
            if (gem)
              TextField(
                controller: geminiModel,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: tr('gemini_model'), prefixIcon: const Icon(Icons.memory_rounded)),
                onChanged: (_) => _storeFields(st),
              )
            else ...[
              Text(tr('model'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ChoiceWrap<String>(
                options: [('claude-haiku-5-5', tr('haiku')), ('claude-sonnet-5-5', tr('sonnet'))],
                selected: {st.s('claudeModel')},
                onTap: (v) => st.set('claudeModel', v),
              ),
            ],
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                  child: TonalButton(
                      label: tr('save'),
                      icon: Icons.save_outlined,
                      onTap: () {
                        _storeFields(st);
                        st.touch();
                        toast(context, tr('saved'));
                      })),
              const SizedBox(width: 10),
              Expanded(child: TonalButton(label: tr('test_conn'), icon: Icons.wifi_tethering_rounded, color: okColor, onTap: _test)),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(tr('paper_info'), icon: Icons.print_outlined),
            TextField(controller: school, decoration: InputDecoration(labelText: tr('school')), onChanged: (_) => _storeFields(st)),
            const SizedBox(height: 10),
            TextField(controller: teacher, decoration: InputDecoration(labelText: tr('teacher')), onChanged: (_) => _storeFields(st)),
          ]),
        ),
        const SizedBox(height: 14),
        SoftCard(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlansPage())),
          gradient: Grad.gold,
          child: Row(children: [
            const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('plans'), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                Text('${tr('plan_${st.plan.key}')} • ${st.usedMonth}/${st.plan.monthly}', style: const TextStyle(color: Colors.white70)),
              ]),
            ),
            Icon(isAr ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: Colors.white),
          ]),
        ),
        const SizedBox(height: 14),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(tr('usage_stats'), icon: Icons.donut_large_rounded),
            Text(tr('ai_ops', {'n': st.cost['ops'] ?? 0})),
            const SizedBox(height: 4),
            Text(tr('tokens', {'i': st.cost['tin'] ?? 0, 'o': st.cost['tout'] ?? 0})),
            const SizedBox(height: 4),
            Text(tr('est_cost', {'c': ((st.cost['usd'] ?? 0) as num).toStringAsFixed(4)}),
                style: TextStyle(color: context.cs.primary, fontWeight: FontWeight.w800)),
          ]),
        ),
        const SizedBox(height: 20),
        Center(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(gradient: Grad.main, borderRadius: BorderRadius.circular(20)),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 30),
            ),
            const SizedBox(height: 8),
            Text('${tr('app')} — ${tr('version')} $appVersion', style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(tr('copyright'), style: TextStyle(color: context.sub, fontSize: 12.5)),
          ]),
        ),
      ]),
    );
  }
}

Widget _notifyCardFor(BuildContext context, AppState st) {
    final on = st.s('notify') != '0';
    final hour = int.tryParse(st.s('notifyHour')) ?? 20;
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionTitle(tr('reminders'), icon: Icons.notifications_active_outlined),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('reminders_on')),
          subtitle: Text(tr('reminders_sub'), style: TextStyle(color: context.sub, fontSize: 12.5)),
          value: on,
          onChanged: (v) async {
            st.set('notify', v ? '1' : '0');
            if (v) await Notify.requestPermission();
            await Notify.reschedule(st);
          },
        ),
        if (on) ...[
          Text(tr('reminder_time'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ChoiceWrap<int>(
            options: [for (final h in [16, 18, 19, 20, 21, 22]) (h, '${h > 12 ? h - 12 : h}:00 ${tr('pm')}')],
            selected: {hour},
            onTap: (v) async {
              st.set('notifyHour', '$v');
              await Notify.reschedule(st);
            },
          ),
        ],
      ]),
    );
}

class PlansPage extends StatelessWidget {
  const PlansPage({super.key});

  static const icons = {
    'free': Icons.card_giftcard_rounded,
    'student': Icons.school_rounded,
    'plus': Icons.rocket_launch_rounded,
    'teacher': Icons.co_present_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('plans'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SoftCard(
          color: warnColor.withValues(alpha: 0.12),
          child: Row(children: [
            const Icon(Icons.info_outline_rounded, color: warnColor),
            const SizedBox(width: 10),
            Expanded(
                child: Text(cloudEnabled ? tr('plan_by_account') : tr('trial_note'),
                    style: const TextStyle(color: warnColor, height: 1.5))),
          ]),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < plans.length; i++)
          FadeIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Builder(builder: (c) {
                final p = plans[i];
                final cur = p.key == st.plan.key;
                final fg = cur ? Colors.white : null;
                final sub = cur ? Colors.white70 : context.sub;
                return SoftCard(
                  gradient: cur ? Grad.main : null,
                  padding: const EdgeInsets.all(20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Icon(icons[p.key], color: cur ? Colors.white : subjectColor(i), size: 30),
                      const SizedBox(width: 10),
                      Expanded(child: Text(tr('plan_${p.key}'), style: TextStyle(color: fg, fontSize: 20, fontWeight: FontWeight.w800))),
                      if (cur) Tag(tr('current_plan'), color: Colors.white, icon: Icons.check_rounded),
                    ]),
                    const SizedBox(height: 8),
                    if (!cloudEnabled)
                      Text(p.price == 0 ? tr('free') : tr('per_month', {'p': p.price}),
                          style: TextStyle(color: fg, fontSize: 17, fontWeight: FontWeight.w800)),
                    Text(tr('plan_limits', {'m': p.monthly, 'd': p.daily}), style: TextStyle(color: sub)),
                    if (!cur && !cloudEnabled) ...[
                      const SizedBox(height: 12),
                      TonalButton(label: tr('choose_plan'), onTap: () => st.set('plan', p.key)),
                    ],
                  ]),
                );
              }),
            ),
          ),
      ]),
    );
  }
}
