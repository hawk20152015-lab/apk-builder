import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud.dart';
import 'config.dart';
import 'i18n.dart';
import 'state.dart';
import 'ui.dart';

SupabaseClient get sb => Supabase.instance.client;

Future<void> initCloud() async {
  if (!cloudEnabled) return;
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
}

/// Stable per-install device id (kept in app storage).
Future<String> deviceId(AppState st) async {
  final f = File('${st.dir.path}/device.id');
  if (await f.exists()) {
    final v = (await f.readAsString()).trim();
    if (v.isNotEmpty) return v;
  }
  final r = Random.secure();
  final id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  await f.writeAsString(id);
  return id;
}

String get deviceModel {
  final s = '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
  return s.length > 60 ? s.substring(0, 60) : s;
}

final _phoneRe = RegExp(r'^07[0-9]{9}$');
final _nidRe = RegExp(r'^[0-9]{12}$');

String toE164(String phone) => '+964${phone.substring(1)}';

String serverMessage(String code) {
  switch (code) {
    case 'nid_taken':
      return tr('err_nid_taken');
    case 'phone_taken':
      return tr('err_phone_taken');
    case 'nid_invalid':
      return tr('err_nid');
    case 'phone_invalid':
      return tr('err_phone');
    case 'device_limit':
      return tr('err_device_limit');
    case 'banned':
      return tr('err_banned');
    default:
      return code;
  }
}

String authError(Object e) {
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return tr('err_login');
    if (m.contains('already registered') || m.contains('already been registered')) return tr('err_email_taken');
    if (m.contains('email not confirmed')) return tr('err_confirm_email');
    if (m.contains('password')) return tr('err_password');
    if (m.contains('sms') || m.contains('phone provider')) return tr('err_sms');
    return e.message;
  }
  if (e is SocketException) return tr('err_network');
  return '$e';
}

// ================================================================== gate
class AuthGate extends StatefulWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String phase = 'checking'; // checking | out | profile | blocked | offline | ok
  String reason = '';
  dynamic _sub;

  @override
  void initState() {
    super.initState();
    _sub = sb.auth.onAuthStateChange.listen((_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final st = AppScope.read(context);
    if (sb.auth.currentSession == null) {
      if (mounted) setState(() => phase = 'out');
      return;
    }
    try {
      final prof = await sb.rpc('my_profile');
      if (prof == null) {
        if (mounted) setState(() => phase = 'profile');
        return;
      }
      final p = asMap(prof);
      final r = '${await sb.rpc('touch_device', params: {'p_device_id': await deviceId(st), 'p_model': deviceModel})}';
      if (r != 'ok') {
        if (mounted) {
          setState(() {
            phase = 'blocked';
            reason = serverMessage(r);
          });
        }
        return;
      }
      st.settings['account'] = p;
      st.settings['plan'] = '${p['plan'] ?? 'free'}';
      st.touch();
      if (mounted) setState(() => phase = 'ok');
      unawaited(Cloud.start(st));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        phase = st.settings['account'] is Map ? 'offline' : 'blocked';
        reason = authError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (phase) {
      case 'ok':
      case 'offline':
        return widget.child;
      case 'out':
        return const LoginPage();
      case 'profile':
        return CompleteProfilePage(onDone: _check);
      case 'blocked':
        return BlockedPage(reason: reason, onRetry: _check);
      default:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
  }
}

// ================================================================== login
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  String mode = 'email';
  final email = TextEditingController();
  final pass = TextEditingController();
  final phone = TextEditingController();
  final code = TextEditingController();
  bool codeSent = false;
  bool busy = false;
  bool hide = true;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) showMessage(context, tr('error'), authError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _emailLogin() => _run(() async {
        await sb.auth.signInWithPassword(email: email.text.trim(), password: pass.text);
      });

  void _sendCode() {
    if (!_phoneRe.hasMatch(phone.text.trim())) {
      toast(context, tr('err_phone'));
      return;
    }
    _run(() async {
      await sb.auth.signInWithOtp(phone: toE164(phone.text.trim()));
      setState(() => codeSent = true);
    });
  }

  void _verify() => _run(() async {
        await sb.auth.verifyOTP(phone: toE164(phone.text.trim()), token: code.text.trim(), type: OtpType.sms);
      });

  void _forgot() {
    if (!email.text.contains('@')) {
      toast(context, tr('enter_email_first'));
      return;
    }
    _run(() async {
      await sb.auth.resetPasswordForEmail(email.text.trim());
      if (mounted) showMessage(context, tr('forgot'), tr('reset_sent'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        Container(
          padding: EdgeInsets.fromLTRB(24, top + 40, 24, 40),
          decoration: const BoxDecoration(gradient: Grad.main, borderRadius: BorderRadius.vertical(bottom: Radius.circular(36))),
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(24)),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 40),
            ),
            const SizedBox(height: 14),
            Text(tr('app'), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
            Text(tr('login_sub'), style: const TextStyle(color: Colors.white70)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ChoiceWrap<String>(
              options: [('email', tr('by_email')), ('phone', tr('by_phone'))],
              selected: {mode},
              onTap: (v) => setState(() => mode = v),
            ),
            const SizedBox(height: 18),
            if (mode == 'email') ...[
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: tr('email'), prefixIcon: const Icon(Icons.alternate_email_rounded)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pass,
                obscureText: hide,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: tr('password'),
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                      icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => hide = !hide)),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(onPressed: busy ? null : _forgot, child: Text(tr('forgot'))),
              ),
              GradButton(label: tr('login'), icon: Icons.login_rounded, onTap: busy ? null : _emailLogin),
            ] else ...[
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: tr('phone'), hintText: '07XXXXXXXXX', prefixIcon: const Icon(Icons.phone_iphone_rounded)),
              ),
              const SizedBox(height: 12),
              if (codeSent) ...[
                TextField(
                  controller: code,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(labelText: tr('sms_code'), prefixIcon: const Icon(Icons.sms_outlined)),
                ),
                const SizedBox(height: 12),
                GradButton(label: tr('verify'), icon: Icons.verified_rounded, onTap: busy ? null : _verify),
                TextButton(onPressed: busy ? null : _sendCode, child: Text(tr('resend'))),
              ] else
                GradButton(label: tr('send_code'), icon: Icons.sms_rounded, onTap: busy ? null : _sendCode),
            ],
            const SizedBox(height: 16),
            if (busy) const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 8),
            TonalButton(
              label: tr('create_account'),
              icon: Icons.person_add_alt_1_rounded,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SignUpPage())),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ================================================================== sign up
class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});
  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final nid = TextEditingController();
  final pass = TextEditingController();
  final pass2 = TextEditingController();
  bool agree = false;
  bool busy = false;

  String? _validate() {
    if (name.text.trim().split(' ').where((x) => x.isNotEmpty).length < 2) return tr('err_name');
    if (!email.text.contains('@')) return tr('err_email');
    if (!_phoneRe.hasMatch(phone.text.trim())) return tr('err_phone');
    if (!_nidRe.hasMatch(nid.text.trim())) return tr('err_nid');
    if (pass.text.length < 8) return tr('err_password');
    if (pass.text != pass2.text) return tr('err_password_match');
    if (!agree) return tr('err_agree');
    return null;
  }

  Future<void> _submit() async {
    final err = _validate();
    if (err != null) {
      toast(context, err);
      return;
    }
    final st = AppScope.read(context);
    setState(() => busy = true);
    try {
      final r = await sb.auth.signUp(
        email: email.text.trim(),
        password: pass.text,
        data: {'full_name': name.text.trim(), 'phone': phone.text.trim()},
      );
      if (r.session != null) {
        final res = '${await sb.rpc('register_account', params: {
              'p_full_name': name.text.trim(),
              'p_phone': phone.text.trim(),
              'p_national_id': nid.text.trim(),
              'p_device_id': await deviceId(st),
              'p_model': deviceModel,
            })}';
        if (res != 'ok') {
          await sb.auth.signOut();
          if (mounted) showMessage(context, tr('error'), serverMessage(res));
          return;
        }
        if (mounted) Navigator.pop(context);
      } else {
        st.settings['pending_name'] = name.text.trim();
        st.settings['pending_phone'] = phone.text.trim();
        st.save();
        if (mounted) {
          await showMessage(context, tr('create_account'), tr('confirm_email_sent'));
          if (mounted) Navigator.pop(context);
        }
      }
    } catch (e) {
      if (mounted) showMessage(context, tr('error'), authError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('create_account'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 30), children: [
        _f(name, tr('full_name'), Icons.person_outline_rounded),
        _f(email, tr('email'), Icons.alternate_email_rounded, type: TextInputType.emailAddress, ltr: true),
        _f(phone, tr('phone'), Icons.phone_iphone_rounded, type: TextInputType.phone, ltr: true, hint: '07XXXXXXXXX'),
        _f(nid, tr('national_id'), Icons.badge_outlined, type: TextInputType.number, ltr: true, hint: tr('nid_hint')),
        _f(pass, tr('password'), Icons.lock_outline_rounded, obscure: true, ltr: true),
        _f(pass2, tr('password_again'), Icons.lock_outline_rounded, obscure: true, ltr: true),
        SoftCard(
          color: context.soft,
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.shield_outlined, color: context.cs.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(tr('nid_privacy'), style: TextStyle(color: context.sub, fontSize: 12.5, height: 1.5))),
          ]),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: agree,
          onChanged: (v) => setState(() => agree = v == true),
          title: Text(tr('agree_terms'), style: const TextStyle(fontSize: 13.5)),
        ),
        const SizedBox(height: 8),
        GradButton(label: tr('create_account'), icon: Icons.person_add_alt_1_rounded, onTap: busy ? null : _submit),
        if (busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
      ]),
    );
  }

  Widget _f(TextEditingController c, String label, IconData icon,
          {TextInputType? type, bool ltr = false, bool obscure = false, String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          keyboardType: type,
          obscureText: obscure,
          textDirection: ltr ? TextDirection.ltr : null,
          decoration: InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon)),
        ),
      );
}

// ================================================================== complete profile
class CompleteProfilePage extends StatefulWidget {
  final VoidCallback onDone;
  const CompleteProfilePage({super.key, required this.onDone});
  @override
  State<CompleteProfilePage> createState() => _CompleteProfilePageState();
}

class _CompleteProfilePageState extends State<CompleteProfilePage> {
  late final TextEditingController name;
  late final TextEditingController phone;
  final nid = TextEditingController();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final st = AppScope.read(context);
    final meta = sb.auth.currentUser?.userMetadata ?? {};
    final userPhone = sb.auth.currentUser?.phone ?? '';
    name = TextEditingController(text: '${meta['full_name'] ?? st.settings['pending_name'] ?? ''}');
    phone = TextEditingController(
        text: userPhone.startsWith('964') ? '0${userPhone.substring(3)}' : '${meta['phone'] ?? st.settings['pending_phone'] ?? ''}');
  }

  Future<void> _save() async {
    final st = AppScope.read(context);
    String? err;
    if (name.text.trim().isEmpty) err = tr('err_name');
    if (err == null && !_phoneRe.hasMatch(phone.text.trim())) err = tr('err_phone');
    if (err == null && !_nidRe.hasMatch(nid.text.trim())) err = tr('err_nid');
    if (err != null) {
      toast(context, err);
      return;
    }
    setState(() => busy = true);
    try {
      final res = '${await sb.rpc('register_account', params: {
            'p_full_name': name.text.trim(),
            'p_phone': phone.text.trim(),
            'p_national_id': nid.text.trim(),
            'p_device_id': await deviceId(st),
            'p_model': deviceModel,
          })}';
      if (res == 'ok') {
        st.settings.remove('pending_name');
        st.settings.remove('pending_phone');
        st.save();
        widget.onDone();
      } else if (mounted) {
        showMessage(context, tr('error'), serverMessage(res));
      }
    } catch (e) {
      if (mounted) showMessage(context, tr('error'), authError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('complete_profile')),
        actions: [IconButton(icon: const Icon(Icons.logout_rounded), onPressed: () => sb.auth.signOut())],
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(tr('complete_profile_sub'), style: TextStyle(color: context.sub, height: 1.5)),
        const SizedBox(height: 16),
        TextField(controller: name, decoration: InputDecoration(labelText: tr('full_name'), prefixIcon: const Icon(Icons.person_outline_rounded))),
        const SizedBox(height: 12),
        TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: tr('phone'), hintText: '07XXXXXXXXX', prefixIcon: const Icon(Icons.phone_iphone_rounded))),
        const SizedBox(height: 12),
        TextField(
            controller: nid,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: tr('national_id'), hintText: tr('nid_hint'), prefixIcon: const Icon(Icons.badge_outlined))),
        const SizedBox(height: 10),
        Text(tr('nid_privacy'), style: TextStyle(color: context.sub, fontSize: 12.5, height: 1.5)),
        const SizedBox(height: 18),
        GradButton(label: tr('save'), icon: Icons.check_rounded, onTap: busy ? null : _save),
        if (busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
      ]),
    );
  }
}

// ================================================================== blocked
class BlockedPage extends StatelessWidget {
  final String reason;
  final VoidCallback onRetry;
  const BlockedPage({super.key, required this.reason, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: badColor.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: const Icon(Icons.gpp_bad_outlined, color: badColor, size: 48),
            ),
            const SizedBox(height: 18),
            Text(reason, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.6, fontWeight: FontWeight.w600)),
            const SizedBox(height: 22),
            GradButton(label: tr('retry'), icon: Icons.refresh_rounded, onTap: onRetry),
            const SizedBox(height: 10),
            TonalButton(label: tr('logout'), icon: Icons.logout_rounded, color: badColor, onTap: () => sb.auth.signOut()),
          ]),
        ),
      ),
    );
  }
}

/// Account card for the settings page.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final a = asMap(st.settings['account']);
    final exp = DateTime.tryParse('${a['plan_expires'] ?? ''}');
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionTitle(tr('account'), icon: Icons.account_circle_outlined),
        Text('${a['full_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 4),
        Text('${a['email'] ?? ''}  •  ${a['phone'] ?? ''}', style: TextStyle(color: context.sub), textDirection: TextDirection.ltr),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          Tag('${tr('plan_badge', {'p': tr('plan_${a['plan'] ?? 'free'}')})}', color: context.cs.primary, icon: Icons.workspace_premium_outlined),
          if (exp != null) Tag('${tr('expires')} ${exp.year}/${exp.month}/${exp.day}', color: warnColor, icon: Icons.event_outlined),
        ]),
        const SizedBox(height: 12),
        Text(
            st.s('syncedAt').isEmpty
                ? tr('sync_never')
                : tr('sync_last', {'t': _fmtSync(st.s('syncedAt'))}),
            style: TextStyle(color: context.sub, fontSize: 12.5)),
        const SizedBox(height: 8),
        TonalButton(
          label: tr('sync_now'),
          icon: Icons.cloud_sync_outlined,
          onTap: () async {
            final ok = await runBusy<bool>(context, tr('syncing'), (_) => Cloud.syncNow());
            if (context.mounted) toast(context, ok == true ? tr('synced') : tr('err_network'));
          },
        ),
        const SizedBox(height: 8),
        TonalButton(
          label: tr('logout'),
          icon: Icons.logout_rounded,
          color: badColor,
          onTap: () async {
            if (await confirm(context, tr('logout'), tr('logout_q'), yes: tr('logout'), danger: true)) {
              await Cloud.push();
              Cloud.stop();
              st.settings.remove('account');
              st.settings.remove('cloud');
              st.touch();
              await sb.auth.signOut();
            }
          },
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: () => deleteAccountFlow(context),
          icon: const Icon(Icons.person_remove_outlined, size: 18, color: badColor),
          label: Text(tr('delete_account'), style: const TextStyle(color: badColor)),
        ),
        const SizedBox(height: 4),
        SelectableText('${tr('privacy_policy')}: $privacyUrl',
            style: TextStyle(color: context.sub, fontSize: 12), textDirection: TextDirection.ltr),
      ]),
    );
  }
}

const privacyUrl = 'https://hawk20152015-lab.github.io/apk-builder/privacy/';

/// Permanently deletes the account and every copy of the student's data on the server.
Future<void> deleteAccountFlow(BuildContext context) async {
  final st = AppScope.read(context);
  final typed = TextEditingController();
  final ok = await sheet<bool>(
      context,
      (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('delete_account'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: badColor)),
            const SizedBox(height: 8),
            Text(tr('delete_account_info'), style: const TextStyle(height: 1.6)),
            const SizedBox(height: 12),
            TextField(
                controller: typed,
                onChanged: (_) => set(() {}),
                decoration: InputDecoration(labelText: tr('delete_type_word'))),
            const SizedBox(height: 14),
            GradButton(
              label: tr('delete_account_final'),
              icon: Icons.delete_forever_rounded,
              gradient: const LinearGradient(colors: [Color(0xFFEF4444), Color(0xFFB91C1C)]),
              onTap: typed.text.trim() == tr('delete_word') ? () => Navigator.pop(c, true) : null,
            ),
          ]));
  if (ok != true || !context.mounted) return;
  final res = await runBusy<String>(context, tr('deleting_account'), (_) async {
    final r = await sb.rpc('delete_my_account');
    return '$r';
  });
  if (res != 'ok') {
    if (context.mounted) toast(context, tr('err_network'));
    return;
  }
  Cloud.stop();
  st.settings.remove('account');
  st.settings.remove('cloud');
  st.settings.remove('syncedAt');
  st.touch();
  try {
    await sb.auth.signOut();
  } catch (_) {}
  if (context.mounted) showMessage(context, tr('delete_account'), tr('account_deleted'));
}

String _fmtSync(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return iso;
  return '${d.year}/${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}
