import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'grading.dart';

String _e(Object? s) => const HtmlEscape().convert('${s ?? ''}');

String buildPaper(String title, List<Map<String, dynamic>> questions,
    {String school = '', String teacher = '', String subject = '', String version = '', List<Map<String, dynamic>> glossary = const []}) {
  final sample = questions.take(5).map((q) => q['q']).join(' ');
  final rtl = hasArabic(sample);
  final letters = rtl ? arLetters : enLetters;
  final sec = rtl
      ? {'mcq': 'أولاً: اختر الإجابة الصحيحة', 'tf': 'ثانياً: ضع (صح) أو (خطأ)', 'fill': 'ثالثاً: أكمل الفراغات', 'short': 'رابعاً: أجب باختصار'}
      : {'mcq': 'Q1: Choose the correct answer', 'tf': 'Q2: True or False', 'fill': 'Q3: Fill in the blanks', 'short': 'Q4: Answer briefly'};
  final body = StringBuffer();
  final key = StringBuffer();
  var n = 0;
  for (final t in ['mcq', 'tf', 'fill', 'short']) {
    final group = questions.where((q) => q['type'] == t).toList();
    if (group.isEmpty) continue;
    body.write('<h3>${sec[t]}</h3><ol start="${n + 1}">');
    key.write('<h4>${sec[t]}</h4><ol start="${n + 1}">');
    for (final q in group) {
      n++;
      String k;
      if (t == 'mcq') {
        final opts = (q['options'] as List);
        final o = StringBuffer();
        for (var i = 0; i < opts.length; i++) {
          o.write('<span class="opt">${letters[i]}) ${_e(opts[i])}</span>');
        }
        body.write('<li><p>${_e(q['q'])}</p><div class="opts">$o</div></li>');
        k = '${letters[q['answer'] as int]}) ${_e(opts[q['answer'] as int])}';
      } else if (t == 'tf') {
        body.write('<li><p>${_e(q['q'])} <span>(&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;)</span></p></li>');
        k = q['answer'] == true ? (rtl ? 'صح' : 'True') : (rtl ? 'خطأ' : 'False');
      } else if (t == 'fill') {
        body.write('<li><p>${_e(q['q']).replaceAll('____', '<span class="blank"></span>')}</p></li>');
        k = _e(q['answer']);
      } else {
        body.write('<li><p>${_e(q['q'])}</p><div class="lines"></div></li>');
        k = _e(q['answer']);
      }
      final ex = '${q['explain'] ?? ''}'.isEmpty ? '' : ' <small>— ${_e(q['explain'])}</small>';
      key.write('<li><b>$k</b>$ex</li>');
    }
    body.write('</ol>');
    key.write('</ol>');
  }
  final gl = StringBuffer();
  if (glossary.isNotEmpty) {
    gl.write('<div class="key"><h1>${rtl ? 'قاموس المصطلحات' : 'Glossary'}</h1><table class="gl">');
    for (final g in glossary) {
      gl.write('<tr><td><b>${_e(g['term'])}</b></td><td>${_e(g['tr'])}</td><td>${_e(g['def'])}</td></tr>');
    }
    gl.write('</table></div>');
  }
  final now = DateTime.now();
  final date = '${now.year}/${now.month}/${now.day}';
  final info = [
    if (subject.isNotEmpty) '<div><b>${rtl ? 'المادة' : 'Subject'}:</b> ${_e(subject)}</div>',
    if (teacher.isNotEmpty) '<div><b>${rtl ? 'المدرّس' : 'Teacher'}:</b> ${_e(teacher)}</div>',
    if (version.isNotEmpty) '<div><b>${rtl ? 'نموذج' : 'Version'}:</b> $version</div>',
    '<div><b>${rtl ? 'التاريخ' : 'Date'}:</b> $date</div>',
  ].join();
  return '''<!DOCTYPE html><html lang="${rtl ? 'ar' : 'en'}" dir="${rtl ? 'rtl' : 'ltr'}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>${_e(title)}</title>
<style>
body{font-family:'Traditional Arabic','Amiri','Noto Naskh Arabic',Tahoma,Arial,sans-serif;max-width:800px;margin:auto;padding:24px;font-size:16px;line-height:1.7;color:#111}
.top{text-align:center;border-bottom:2px solid #000;padding-bottom:8px;margin-bottom:12px}.top h1{font-size:22px;margin:4px 0}
.info{display:flex;flex-wrap:wrap;gap:6px 24px;justify-content:space-between;margin:8px 0}
.student{display:grid;grid-template-columns:1fr 1fr;gap:6px 24px;border:1px solid #000;padding:8px;margin-bottom:16px}
h3{background:#eee;padding:4px 8px;font-size:17px;margin-top:20px} li{margin-bottom:10px} li p{margin:0}
.opts{display:grid;grid-template-columns:1fr 1fr;gap:2px 20px;margin-top:4px}
.blank{display:inline-block;min-width:120px;border-bottom:1px dotted #000}
.lines{height:60px;background:repeating-linear-gradient(transparent,transparent 27px,#999 28px)}
.key{page-break-before:always} .key small{color:#555}
.gl{width:100%;border-collapse:collapse}.gl td{border:1px solid #bbb;padding:6px 8px;vertical-align:top}
.noprint{text-align:center;margin:12px}.noprint button{font-size:18px;padding:8px 24px}
@media print{.noprint{display:none}body{padding:0}}
</style></head><body>
<div class="noprint"><button onclick="window.print()">${rtl ? 'طباعة / حفظ PDF' : 'Print / Save PDF'}</button></div>
<div class="top">${school.isEmpty ? '' : '<div>${_e(school)}</div>'}<h1>${_e(title)}</h1></div>
<div class="info">$info</div>
<div class="student"><div>${rtl ? 'الاسم' : 'Name'}: ....................</div><div>${rtl ? 'الشعبة' : 'Class'}: ..........</div>
<div>${rtl ? 'الدرجة' : 'Score'}: ...... / ${questions.length}</div><div></div></div>
$body
<div class="key"><div class="top"><h1>${rtl ? 'مفتاح الإجابة' : 'Answer key'} — ${_e(title)}</h1></div>$key</div>
$gl
</body></html>''';
}

Future<void> sharePaper(String fileName, String html) async {
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/$fileName');
  await f.writeAsString(html);
  await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'text/html')], text: fileName));
}
