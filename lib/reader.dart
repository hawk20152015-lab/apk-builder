import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'ai.dart';
import 'i18n.dart';
import 'sources.dart';
import 'state.dart';
import 'ui.dart';

class _Page {
  final SourceFile src;
  final int n; // page number (pdf) or chunk index (text)
  final String text;
  _Page(this.src, this.n, [this.text = '']);
}

List<_Page> _pages(Lecture l) {
  final out = <_Page>[];
  for (final s in l.sources) {
    if (s.kind == 'pdf') {
      for (var p = s.start; p <= s.end; p++) {
        out.add(_Page(s, p));
      }
    } else if (s.kind == 'image') {
      out.add(_Page(s, 1));
    } else {
      final t = s.text;
      const size = 2500;
      for (var i = 0, k = 1; i < t.length; i += size, k++) {
        out.add(_Page(s, k, t.substring(i, i + size > t.length ? t.length : i + size)));
      }
    }
  }
  return out;
}

class ReaderPage extends StatefulWidget {
  final Lecture lecture;
  const ReaderPage({super.key, required this.lecture});
  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  late final List<_Page> pages = _pages(widget.lecture);
  late final PageController ctrl = PageController();
  int index = 0;
  final showTr = <int, bool>{};

  String _target(String sample) {
    final st = AppScope.read(context);
    final t = st.s('trLang');
    final ar = RegExp('[؀-ۿ]').hasMatch(sample);
    if (sample.isEmpty) return t;
    if (t == 'ar' && ar) return 'en';
    if (t == 'en' && !ar) return 'ar';
    return t;
  }

  String _key(_Page p) => 'page:${widget.lecture.id}:${p.src.name}:${p.n}:${_target(p.text)}';

  Future<void> _translate(int i) async {
    final st = AppScope.read(context);
    final p = pages[i];
    if (showTr[i] == true) {
      setState(() => showTr[i] = false);
      return;
    }
    if (st.trCache[_key(p)] == null) {
      if (st.apiKey.trim().isEmpty) {
        showMessage(context, tr('error'), tr('need_key'));
        return;
      }
      final r = await runBusy<String>(context, tr('translating'), (_) async {
        final parts = p.src.kind == 'text' ? [AiPart.text(p.text)] : await pageParts(p.src, p.n);
        if (parts.isEmpty) throw AiError(tr('read_error'));
        return translateText(Ai.of(st, cheap: true), parts, _target(p.text));
      });
      if (r == null) return;
      st.trCache[_key(p)] = r;
      st.save();
    }
    if (mounted) setState(() => showTr[i] = true);
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('read_lecture')),
        actions: [
          if (pages.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Center(child: Tag(tr('page_n', {'n': '${index + 1}/${pages.length}'}), color: context.cs.primary)),
            ),
        ],
      ),
      body: pages.isEmpty
          ? EmptyState(icon: Icons.menu_book_outlined, text: tr('no_sources'))
          : PageView.builder(
              controller: ctrl,
              itemCount: pages.length,
              onPageChanged: (i) => setState(() => index = i),
              itemBuilder: (c, i) {
                final p = pages[i];
                final translated = showTr[i] == true ? '${st.trCache[_key(p)] ?? ''}' : '';
                return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                  Text('${p.src.name} • ${tr('page_n', {'n': p.n})}', style: TextStyle(color: context.sub, fontSize: 12.5)),
                  const SizedBox(height: 10),
                  if (p.src.kind == 'pdf')
                    FutureBuilder<Uint8List?>(
                      future: renderPdfPage(p.src.path, p.n, width: 1100),
                      builder: (c, snap) => snap.connectionState != ConnectionState.done
                          ? const SizedBox(height: 300, child: Center(child: CircularProgressIndicator()))
                          : (snap.data == null
                              ? const SizedBox.shrink()
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: InteractiveViewer(maxScale: 4, child: Image.memory(snap.data!)))),
                    )
                  else if (p.src.kind == 'image')
                    ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: InteractiveViewer(maxScale: 4, child: Image.file(File(p.src.path))))
                  else if (translated.isEmpty)
                    SoftCard(child: SelectableText(p.text, style: const TextStyle(fontSize: 16, height: 1.7))),
                  if (translated.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SoftCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Icon(Icons.translate_rounded, color: context.cs.primary, size: 18),
                          const SizedBox(width: 6),
                          Text(tr('translate'), style: TextStyle(color: context.cs.primary, fontWeight: FontWeight.w800)),
                        ]),
                        const SizedBox(height: 8),
                        SelectableText(translated, style: const TextStyle(fontSize: 16, height: 1.7)),
                      ]),
                    ),
                  ],
                ]);
              },
            ),
      floatingActionButton: pages.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _translate(index),
              icon: const Icon(Icons.translate_rounded),
              label: Text(showTr[index] == true ? tr('original') : tr('translate')),
            ),
    );
  }
}
