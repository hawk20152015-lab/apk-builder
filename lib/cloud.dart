// اتصال التطبيق بالسيرفر: المفتاح وحدود الباقة، المزامنة، البلاغات، بنك الأسئلة.
// © عمر كريم
import 'dart:async';

import 'package:flutter/material.dart';

import 'auth.dart';
import 'config.dart';
import 'i18n.dart';
import 'state.dart';
import 'ui.dart';

class Cloud {
  static AppState? _st;
  static Timer? _pushTimer;
  static bool _pulling = false;
  static bool ready = false;

  /// Called once the account is verified (AuthGate phase ok).
  static Future<void> start(AppState st) async {
    _st = st;
    AppState.onChanged = _schedulePush;
    AppState.onUsage = consume;
    await refreshConfig();
    await pull();
    ready = true;
  }

  static void stop() {
    ready = false;
    _pushTimer?.cancel();
    AppState.onChanged = null;
    AppState.onUsage = null;
  }

  static bool get _signedIn => cloudEnabled && sb.auth.currentSession != null;

  // ------------------------------------------------------------ AI key + plan
  static Future<void> refreshConfig() async {
    final st = _st;
    if (st == null || !_signedIn) return;
    try {
      final r = await sb.rpc('get_app_config');
      if (r is Map) {
        final m = Map<String, dynamic>.from(r);
        m['day'] = dayKey(DateTime.now());
        st.settings['cloud'] = m;
        st.settings['plan'] = '${m['plan'] ?? 'free'}';
        st.touch();
      }
    } catch (_) {}
  }

  /// Count one AI action on the server (the server keeps the real counter).
  static Future<void> consume() async {
    final st = _st;
    if (st == null || !_signedIn) return;
    try {
      final r = await sb.rpc('consume_ai');
      if (r is Map) {
        final c = Map<String, dynamic>.from(st.cloud);
        for (final k in ['used_day', 'used_month', 'daily', 'monthly']) {
          if (r[k] != null) c[k] = r[k];
        }
        c['day'] = dayKey(DateTime.now());
        st.settings['cloud'] = c;
        st.save();
      }
    } catch (_) {}
  }

  // ------------------------------------------------------------ sync
  static Map<String, dynamic> _payload(AppState st) {
    final j = st.toJson();
    final s = Map<String, dynamic>.from(st.settings);
    for (final k in ['cloud', 'account', 'claudeKey', 'geminiKey', 'syncedAt']) {
      s.remove(k);
    }
    j['settings'] = s;
    return j;
  }

  static void _schedulePush() {
    if (!ready || _pulling) return;
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(seconds: 20), push);
  }

  static Future<bool> push() async {
    final st = _st;
    if (st == null || !_signedIn) return false;
    try {
      final uid = sb.auth.currentUser!.id;
      final now = DateTime.now().toUtc().toIso8601String();
      await sb.from('user_data').upsert({
        'user_id': uid,
        'data': _payload(st),
        'device': deviceModel,
        'updated_at': now,
      });
      st.settings['syncedAt'] = now;
      st.save();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> pull() async {
    final st = _st;
    if (st == null || !_signedIn) return false;
    _pulling = true;
    try {
      final uid = sb.auth.currentUser!.id;
      final rows = await sb.from('user_data').select('data, updated_at').eq('user_id', uid).limit(1);
      if (rows.isNotEmpty) {
        final row = Map<String, dynamic>.from(rows.first);
        final remoteAt = '${row['updated_at'] ?? ''}';
        if (remoteAt != st.s('syncedAt')) st.mergeRemote(asMap(row['data']));
      }
      _pulling = false;
      return await push();
    } catch (_) {
      _pulling = false;
      return false;
    }
  }

  static Future<bool> syncNow() async => pull();

  // ------------------------------------------------------------ reports
  static Future<bool> report(Map<String, dynamic> q, {String subject = '', String source = '', String reason = '', String note = ''}) async {
    if (!_signedIn) return false;
    try {
      final clean = Map<String, dynamic>.from(q)..removeWhere((k, _) => k.startsWith('_'));
      await sb.from('question_reports').insert({
        'user_id': sb.auth.currentUser!.id,
        'subject': subject,
        'source': source,
        'question': clean,
        'reason': reason,
        'note': note,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------ question bank
  static String bankKey(String stage, String subject) => '$stage|$subject';

  /// Downloads the ministerial questions for one subject and caches them for offline use.
  static Future<List<Map<String, dynamic>>?> fetchBank(AppState st, String stage, String subject) async {
    if (!_signedIn) return null;
    try {
      final rows = await sb
          .from('bank_questions')
          .select('id, chapter, year, round, question')
          .eq('stage', stage)
          .eq('subject', subject)
          .order('year', ascending: false)
          .limit(2000);
      final list = rows.map((e) => Map<String, dynamic>.from(e)).toList();
      st.bank[bankKey(stage, subject)] = {'at': DateTime.now().toIso8601String(), 'items': list};
      st.save();
      return list;
    } catch (_) {
      return null;
    }
  }
}

// ================================================================== report dialog
Future<void> reportQuestion(BuildContext context, Map<String, dynamic> q, {String subject = '', String source = ''}) async {
  if (!cloudEnabled) {
    toast(context, tr('report_offline'));
    return;
  }
  final reasons = ['rep_wrong', 'rep_unclear', 'rep_outside', 'rep_typo', 'rep_other'];
  var reason = reasons.first;
  final note = TextEditingController();
  final ok = await sheet<bool>(
      context,
      (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('report_title'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('${q['q'] ?? ''}', maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.sub, height: 1.5)),
            const SizedBox(height: 14),
            ChoiceWrap<String>(
              options: [for (final r in reasons) (r, tr(r))],
              selected: {reason},
              onTap: (v) => set(() => reason = v),
            ),
            const SizedBox(height: 12),
            TextField(controller: note, maxLines: 3, decoration: InputDecoration(labelText: tr('report_note'))),
            const SizedBox(height: 14),
            GradButton(label: tr('send'), icon: Icons.send_rounded, onTap: () => Navigator.pop(c, true)),
          ]));
  if (ok != true || !context.mounted) return;
  final sent = await Cloud.report(q, subject: subject, source: source, reason: tr(reason), note: note.text.trim());
  if (context.mounted) toast(context, sent ? tr('report_sent') : tr('err_network'));
}
