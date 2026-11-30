import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'i18n.dart';
import 'sources.dart';
import 'state.dart';
import 'ui.dart';

const _depthColors = [Color(0xFF6C5CE7), Color(0xFF14B8A6), Color(0xFFF97316), Color(0xFFEC4899), Color(0xFF3B82F6)];

/// Mind map rendered as a colored, collapsible branching tree (readable on phones).
class MindMapView extends StatelessWidget {
  final Map<String, dynamic> root;
  const MindMapView({super.key, required this.root});

  @override
  Widget build(BuildContext context) {
    final children = asMapList(root['c']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          decoration: BoxDecoration(gradient: Grad.main, borderRadius: BorderRadius.circular(22), boxShadow: [
            BoxShadow(color: const Color(0xFF6C5CE7).withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 6))
          ]),
          child: Text('${root['t'] ?? ''}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
        ),
      ),
      const SizedBox(height: 14),
      for (var i = 0; i < children.length; i++)
        FadeIn(index: i, child: _Branch(node: children[i], color: _depthColors[i % _depthColors.length], depth: 1)),
    ]);
  }
}

class _Branch extends StatefulWidget {
  final Map<String, dynamic> node;
  final Color color;
  final int depth;
  const _Branch({required this.node, required this.color, required this.depth});

  @override
  State<_Branch> createState() => _BranchState();
}

class _BranchState extends State<_Branch> {
  bool open = true;

  @override
  Widget build(BuildContext context) {
    final kids = asMapList(widget.node['c']);
    final c = widget.color;
    final title = '${widget.node['t'] ?? ''}';
    final chip = GestureDetector(
      onTap: kids.isEmpty ? null : () => setState(() => open = !open),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: widget.depth == 1 ? 12 : 9),
        decoration: BoxDecoration(
          color: widget.depth == 1 ? null : c.withValues(alpha: context.dark ? 0.18 : 0.10),
          gradient: widget.depth == 1 ? gradOf(c) : null,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          Expanded(
            child: Text(title,
                style: TextStyle(
                    color: widget.depth == 1 ? Colors.white : null,
                    fontWeight: widget.depth <= 2 ? FontWeight.w700 : FontWeight.w500,
                    fontSize: widget.depth == 1 ? 15.5 : 14)),
          ),
          if (kids.isNotEmpty)
            AnimatedRotation(
              turns: open ? 0.5 : 0,
              duration: const Duration(milliseconds: 200),
              child: Icon(Icons.expand_more, size: 20, color: widget.depth == 1 ? Colors.white : c),
            ),
        ]),
      ),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      chip,
      AnimatedSize(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        child: !open || kids.isEmpty
            ? const SizedBox(width: double.infinity)
            : Container(
                margin: const EdgeInsetsDirectional.only(start: 14, bottom: 6),
                padding: const EdgeInsetsDirectional.only(start: 12),
                decoration: BoxDecoration(
                  border: BorderDirectional(start: BorderSide(color: c.withValues(alpha: 0.5), width: 2.5)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final k in kids) _Branch(node: k, color: c, depth: widget.depth + 1),
                ]),
              ),
      ),
    ]);
  }
}

/// Step-by-step flow chart.
class FlowView extends StatelessWidget {
  final Map<String, dynamic> flow;
  final Color color;
  const FlowView({super.key, required this.flow, this.color = const Color(0xFF14B8A6)});

  @override
  Widget build(BuildContext context) {
    final steps = asStrList(flow['steps']);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${flow['title'] ?? ''}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        for (var i = 0; i < steps.length; i++) ...[
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(gradient: gradOf(color), shape: BoxShape.circle),
              child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(14)),
                child: Text(steps[i], style: const TextStyle(fontSize: 14.5, height: 1.45)),
              ),
            ),
          ]),
          if (i < steps.length - 1)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Icon(Icons.arrow_downward_rounded, color: color.withValues(alpha: 0.7), size: 22),
              ),
            ),
        ],
      ]),
    );
  }
}

/// Comparison table with horizontal scroll.
class TableView extends StatelessWidget {
  final Map<String, dynamic> table;
  const TableView({super.key, required this.table});

  @override
  Widget build(BuildContext context) {
    final headers = asStrList(table['headers']);
    final rows = (table['rows'] is List ? table['rows'] as List : const [])
        .whereType<List>()
        .map((r) => r.map((c) => '$c').toList())
        .toList();
    if (headers.isEmpty) return const SizedBox.shrink();
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('${table['title'] ?? ''}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: DataTable(
            headingRowColor: WidgetStatePropertyAll(context.cs.primary.withValues(alpha: 0.10)),
            dataRowMaxHeight: double.infinity,
            dataRowMinHeight: 44,
            columnSpacing: 22,
            columns: [
              for (final h in headers)
                DataColumn(label: Text(h, style: const TextStyle(fontWeight: FontWeight.w800))),
            ],
            rows: [
              for (final r in rows)
                DataRow(cells: [
                  for (var i = 0; i < headers.length; i++)
                    DataCell(ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(i < r.length ? r[i] : ''),
                      ),
                    )),
                ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Chemical structure drawn from SMILES (CDK Depict), falling back to PubChem by name.
class ChemCard extends StatelessWidget {
  final Map<String, dynamic> chem;
  const ChemCard({super.key, required this.chem});

  @override
  Widget build(BuildContext context) {
    final smiles = '${chem['smiles'] ?? ''}';
    final name = '${chem['name'] ?? ''}';
    final cdk = 'https://www.simolecule.com/cdkdepict/depict/bot/png?smi=${Uri.encodeQueryComponent(smiles)}&zoom=2.0';
    final pubchem = 'https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound/name/${Uri.encodeComponent(name)}/PNG';
    Widget fallback = Container(
      height: 120,
      alignment: Alignment.center,
      child: SelectableText(smiles, style: const TextStyle(fontFamily: 'monospace')),
    );
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.science_outlined, color: Color(0xFFEC4899)),
          const SizedBox(width: 8),
          Expanded(child: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 10),
        Container(
          height: 180,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.all(8),
          child: Image.network(
            cdk,
            fit: BoxFit.contain,
            errorBuilder: (c, e, s) => name.isEmpty
                ? fallback
                : Image.network(pubchem, fit: BoxFit.contain, errorBuilder: (c2, e2, s2) => fallback),
            loadingBuilder: (c, child, p) =>
                p == null ? child : const Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
          ),
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: SelectableText(smiles, style: TextStyle(fontFamily: 'monospace', color: context.sub, fontSize: 12)),
        ),
        if ('${chem['note'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('${chem['note']}', style: const TextStyle(height: 1.5)),
        ],
      ]),
    );
  }
}

/// A figure (page image) from the lecture PDF with an explanation.
class FigureCard extends StatelessWidget {
  final Lecture lecture;
  final Map<String, dynamic> fig;
  const FigureCard({super.key, required this.lecture, required this.fig});

  SourceFile? get _pdf {
    for (final s in lecture.sources) {
      if (s.kind == 'pdf') return s;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final page = fig['page'] is num ? (fig['page'] as num).toInt() : 1;
    final pdf = _pdf;
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Tag(tr('page_n', {'n': page}), color: const Color(0xFFF97316), icon: Icons.image_outlined),
          const SizedBox(width: 8),
          Expanded(child: Text('${fig['title'] ?? ''}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 10),
        if (pdf != null)
          FutureBuilder<Uint8List?>(
            future: renderPdfPage(pdf.path, page, width: 1000),
            builder: (c, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)));
              }
              final b = snap.data;
              if (b == null) return const SizedBox.shrink();
              return GestureDetector(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => Scaffold(
                          backgroundColor: Colors.black,
                          appBar: AppBar(foregroundColor: Colors.white),
                          body: InteractiveViewer(maxScale: 5, child: Center(child: Image.memory(b))),
                        ))),
                child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(b, fit: BoxFit.contain)),
              );
            },
          ),
        const SizedBox(height: 10),
        Text('${fig['explain'] ?? ''}', style: const TextStyle(height: 1.55)),
      ]),
    );
  }
}
