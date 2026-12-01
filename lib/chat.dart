// اسأل المحاضرة — مدرّس خصوصي يجيب من محتوى المحاضرة  © عمر كريم
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ai.dart';
import 'i18n.dart';
import 'sources.dart';
import 'state.dart';
import 'ui.dart';

class AskTab extends StatefulWidget {
  final Lecture lecture;
  const AskTab({super.key, required this.lecture});

  @override
  State<AskTab> createState() => _AskTabState();
}

class _AskTabState extends State<AskTab> {
  final ctrl = TextEditingController();
  final scroll = ScrollController();
  bool busy = false;
  bool deep = false;

  List<Map<String, dynamic>> get msgs {
    final a = widget.lecture.analysis;
    if (a['chat'] is! List) a['chat'] = <Map<String, dynamic>>[];
    return (a['chat'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  void _setMsgs(List<Map<String, dynamic>> m) => widget.lecture.analysis['chat'] = m;

  bool get _filesHere => widget.lecture.sources.isNotEmpty &&
      widget.lecture.sources.every((s) => s.kind == 'text' || (s.path.isNotEmpty && File(s.path).existsSync()));

  Future<List<AiPart>> _context() async {
    final l = widget.lecture;
    if (deep && _filesHere) return buildParts(l.sources);
    final b = StringBuffer(lectureContext([l], maxChars: 40000));
    for (final s in l.sources) {
      if (s.kind == 'text' && s.text.isNotEmpty && b.length < 60000) b.writeln(s.text);
    }
    if (b.toString().trim().isEmpty && _filesHere) return buildParts(l.sources);
    return [AiPart.text('محتوى المحاضرة:\n$b')];
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? ctrl.text).trim();
    if (text.isEmpty || busy) return;
    final st = AppScope.read(context);
    final err = st.quotaError();
    if (err != null) {
      showMessage(context, tr('error'), err);
      return;
    }
    final list = msgs..add({'role': 'user', 'text': text, 'at': DateTime.now().toIso8601String()});
    _setMsgs(list);
    ctrl.clear();
    setState(() => busy = true);
    _down();
    try {
      final parts = await _context();
      final ans = await askLecture(Ai.of(st, cheap: !deep), parts, list.sublist(0, list.length - 1), text);
      list.add({'role': 'ai', 'text': ans, 'at': DateTime.now().toIso8601String()});
      _setMsgs(list);
      st.addUsage();
    } catch (e) {
      list.add({'role': 'err', 'text': '$e'});
      _setMsgs(list);
    }
    if (mounted) setState(() => busy = false);
    st.touch();
    _down();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) {
          scroll.animateTo(scroll.position.maxScrollExtent + 200,
              duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });

  @override
  void dispose() {
    ctrl.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final raw = msgs;
    final list = [for (var i = 0; i < raw.length; i++) if (raw[i]['role'] != 'err' || i == raw.length - 1) raw[i]];
    final suggestions = [tr('ask_s1'), tr('ask_s2'), tr('ask_s3'), tr('ask_s4')];
    return Column(children: [
      Expanded(
        child: list.isEmpty
            ? ListView(padding: const EdgeInsets.all(20), children: [
                const SizedBox(height: 10),
                Icon(Icons.forum_rounded, size: 64, color: context.cs.primary),
                const SizedBox(height: 10),
                Text(tr('ask_title'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(tr('ask_sub'), textAlign: TextAlign.center, style: TextStyle(color: context.sub, height: 1.5)),
                const SizedBox(height: 18),
                for (final s in suggestions)
                  SoftCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    onTap: () => _send(s),
                    child: Row(children: [
                      Icon(Icons.lightbulb_outline_rounded, color: context.cs.primary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(s)),
                    ]),
                  ),
              ])
            : ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                itemCount: list.length + (busy ? 1 : 0),
                itemBuilder: (c, i) {
                  if (i == list.length) return _bubble(context, {'role': 'ai', 'text': tr('thinking')}, typing: true);
                  return _bubble(context, list[i]);
                },
              ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              FilterChip(
                label: Text(tr('ask_deep'), style: const TextStyle(fontSize: 12.5)),
                selected: deep,
                onSelected: (v) {
                  if (v && !_filesHere) {
                    toast(context, tr('ask_no_files'));
                    return;
                  }
                  setState(() => deep = v);
                },
              ),
              const Spacer(),
              if (msgs.isNotEmpty)
                TextButton.icon(
                  onPressed: () async {
                    if (await confirm(context, tr('ask_clear'), tr('delete_q'), yes: tr('yes_delete'), danger: true)) {
                      _setMsgs([]);
                      if (context.mounted) AppScope.read(context).touch();
                      setState(() {});
                    }
                  },
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: Text(tr('ask_clear')),
                ),
            ]),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: ctrl,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(hintText: tr('ask_hint')),
                ),
              ),
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: const BoxDecoration(gradient: Grad.main, shape: BoxShape.circle),
                child: IconButton(
                  onPressed: busy ? null : () => _send(),
                  icon: busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send_rounded, color: Colors.white),
                ),
              ),
            ]),
          ]),
        ),
      ),
    ]);
  }

  Widget _bubble(BuildContext context, Map<String, dynamic> m, {bool typing = false}) {
    final me = m['role'] == 'user';
    final err = m['role'] == 'err';
    return Align(
      alignment: me ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.86),
        child: GestureDetector(
          onLongPress: () {
            Clipboard.setData(ClipboardData(text: '${m['text']}'));
            toast(context, tr('copied'));
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              gradient: me ? Grad.main : null,
              color: me ? null : (err ? badColor.withValues(alpha: 0.12) : context.card),
              borderRadius: BorderRadius.circular(18),
              border: me ? null : Border.all(color: context.soft),
            ),
            child: typing
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 10),
                    Text('${m['text']}', style: TextStyle(color: context.sub)),
                  ])
                : SelectableText('${m['text']}',
                    style: TextStyle(color: me ? Colors.white : (err ? badColor : null), height: 1.6, fontSize: 15)),
          ),
        ),
      ),
    );
  }
}
