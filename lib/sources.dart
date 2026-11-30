import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:pdfx/pdfx.dart';

import 'ai.dart';
import 'state.dart';

const supportedExt = ['pdf', 'docx', 'pptx', 'txt', 'jpg', 'jpeg', 'png', 'webp'];
const maxTextChars = 60000;
const maxRenderPages = 40;

String _ext(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1).toLowerCase();
}

Future<Directory> _srcDir(AppState st) async {
  final d = Directory('${st.dir.path}/sources');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

/// Pick one or more lecture files and turn them into SourceFiles (copied into app storage).
Future<List<SourceFile>> pickSources(AppState st, {List<String>? onlyExt}) async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: onlyExt ?? supportedExt,
  );
  final out = <SourceFile>[];
  final dir = await _srcDir(st);
  for (final f in files) {
    final dest = '${dir.path}/${newId()}_${f.name.replaceAll(RegExp(r'[^\w.\-]'), '_')}';
    await File(dest).writeAsBytes(await f.readAsBytes());
    out.add(await loadSource(dest, f.name));
  }
  return out;
}

Future<SourceFile?> takePhoto(AppState st) async {
  final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1800, imageQuality: 82);
  if (x == null) return null;
  final dir = await _srcDir(st);
  final dest = '${dir.path}/${newId()}_photo.jpg';
  await File(x.path).copy(dest);
  return SourceFile(name: 'photo.jpg', kind: 'image', path: dest);
}

Future<SourceFile> loadSource(String path, String name) async {
  final ext = _ext(name);
  if (['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
    return SourceFile(name: name, kind: 'image', path: path);
  }
  if (ext == 'pdf') {
    var pages = 1;
    try {
      final doc = await PdfDocument.openFile(path);
      pages = doc.pagesCount;
      await doc.close();
    } catch (_) {}
    return SourceFile(name: name, kind: 'pdf', path: path, pages: pages);
  }
  final bytes = await File(path).readAsBytes();
  String text;
  if (ext == 'docx') {
    text = _docx(bytes);
  } else if (ext == 'pptx') {
    text = _pptx(bytes);
  } else {
    try {
      text = utf8.decode(bytes);
    } catch (_) {
      text = latin1.decode(bytes);
    }
  }
  return SourceFile(name: name, kind: 'text', path: path, text: text.trim());
}

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

List<int> _entry(Archive a, String name) {
  for (final f in a.files) {
    if (f.name == name) return List<int>.from(f.content as List);
  }
  return [];
}

String _docx(Uint8List bytes) {
  final a = ZipDecoder().decodeBytes(bytes);
  final xml = utf8.decode(_entry(a, 'word/document.xml'), allowMalformed: true);
  final paras = RegExp(r'<w:p[ >].*?</w:p>', dotAll: true).allMatches(xml);
  final out = StringBuffer();
  for (final p in paras) {
    final t = RegExp(r'<w:t[^>]*>(.*?)</w:t>', dotAll: true).allMatches(p.group(0)!).map((m) => m.group(1)!).join();
    if (t.trim().isNotEmpty) out.writeln(_unescape(t));
  }
  return out.toString();
}

String _pptx(Uint8List bytes) {
  final a = ZipDecoder().decodeBytes(bytes);
  final slides = a.files.where((f) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(f.name)).toList()
    ..sort((x, y) => int.parse(RegExp(r'\d+').allMatches(x.name).last.group(0)!)
        .compareTo(int.parse(RegExp(r'\d+').allMatches(y.name).last.group(0)!)));
  final out = StringBuffer();
  var n = 1;
  for (final s in slides) {
    final xml = utf8.decode(List<int>.from(s.content as List), allowMalformed: true);
    final lines = RegExp(r'<a:p>.*?</a:p>', dotAll: true).allMatches(xml).map((p) =>
        RegExp(r'<a:t>(.*?)</a:t>', dotAll: true).allMatches(p.group(0)!).map((m) => m.group(1)!).join());
    final body = lines.where((l) => l.trim().isNotEmpty).map(_unescape).join('\n');
    if (body.isNotEmpty) out.writeln('--- Slide $n ---\n$body');
    n++;
  }
  return out.toString();
}

Future<String> imageB64(String path, {int maxSide = 1600}) async {
  final bytes = await File(path).readAsBytes();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return base64Encode(bytes);
  var im = img.bakeOrientation(decoded);
  if (im.width > maxSide || im.height > maxSide) {
    im = im.width >= im.height ? img.copyResize(im, width: maxSide) : img.copyResize(im, height: maxSide);
  }
  return base64Encode(img.encodeJpg(im, quality: 80));
}

Future<Uint8List?> renderPdfPage(String path, int pageNumber, {double width = 1200}) async {
  try {
    final doc = await PdfDocument.openFile(path);
    if (pageNumber < 1 || pageNumber > doc.pagesCount) {
      await doc.close();
      return null;
    }
    final page = await doc.getPage(pageNumber);
    final scale = width / page.width;
    final image = await page.render(
      width: page.width * scale,
      height: page.height * scale,
      format: PdfPageImageFormat.jpeg,
      quality: 80,
    );
    await page.close();
    await doc.close();
    return image?.bytes;
  } catch (_) {
    return null;
  }
}

/// Build model input parts for a set of sources.
Future<List<AiPart>> buildParts(List<SourceFile> sources) async {
  final parts = <AiPart>[];
  var budget = maxTextChars;
  var rendered = 0;
  for (final s in sources) {
    if (s.kind == 'text') {
      if (budget <= 0) continue;
      final t = s.text.length > budget ? s.text.substring(0, budget) : s.text;
      budget -= t.length;
      parts.add(AiPart.text('### ${s.name}\n$t'));
    } else if (s.kind == 'image') {
      parts.add(AiPart.data('image/jpeg', await imageB64(s.path)));
    } else if (s.kind == 'pdf') {
      final file = File(s.path);
      final size = await file.length();
      final whole = s.start <= 1 && s.end >= s.pages;
      if (whole && size < 20 * 1024 * 1024 && s.pages <= 90) {
        parts.add(AiPart.data('application/pdf', base64Encode(await file.readAsBytes())));
      } else {
        for (var p = s.start; p <= s.end && rendered < maxRenderPages; p++, rendered++) {
          final bytes = await renderPdfPage(s.path, p, width: 1100);
          if (bytes != null) {
            parts.add(AiPart.text('[${s.name} — page $p]'));
            parts.add(AiPart.data('image/jpeg', base64Encode(bytes)));
          }
        }
      }
    }
  }
  return parts;
}

/// Parts for one page in the reader (for translation).
Future<List<AiPart>> pageParts(SourceFile s, int page) async {
  if (s.kind == 'text') return [AiPart.text(s.text.length > 12000 ? s.text.substring(0, 12000) : s.text)];
  if (s.kind == 'image') return [AiPart.data('image/jpeg', await imageB64(s.path))];
  final bytes = await renderPdfPage(s.path, page);
  if (bytes == null) return [];
  return [AiPart.data('image/jpeg', base64Encode(bytes))];
}

String lectureContext(List<Lecture> lectures, {int maxChars = 30000}) {
  final b = StringBuffer();
  for (final l in lectures) {
    if (!l.analyzed) continue;
    b.writeln('## ${l.analysis['title'] ?? l.title}');
    for (final c in l.chapters) {
      b.writeln('### ${c['title']}');
      b.writeln('${c['overview'] ?? ''}');
      for (final p in asStrList(c['points'])) {
        b.writeln('- $p');
      }
      for (final f in asStrList(c['formulas'])) {
        b.writeln('* $f');
      }
    }
    if (b.length > maxChars) break;
  }
  final s = b.toString();
  return s.length > maxChars ? s.substring(0, maxChars) : s;
}
