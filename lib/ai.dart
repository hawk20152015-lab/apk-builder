import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'i18n.dart';
import 'state.dart';

class AiPart {
  final String? text;
  final String? mime;
  final String? b64;
  const AiPart.text(String this.text)
      : mime = null,
        b64 = null;
  const AiPart.data(String this.mime, String this.b64) : text = null;
}

class AiError implements Exception {
  final String message;
  AiError(this.message);
  @override
  String toString() => message;
}

class AiReply {
  final String text;
  final int tin;
  final int tout;
  AiReply(this.text, this.tin, this.tout);
}

String _m(String ar, String en) => isAr ? ar : en;

/// Thin client over Claude Messages API and Gemini generateContent.
class Ai {
  final String provider;
  final String key;
  final String model;
  final void Function(String model, int tin, int tout)? onUsage;

  Ai(this.provider, this.key, this.model, {this.onUsage});

  factory Ai.of(AppState st, {bool cheap = false}) =>
      Ai(st.provider, st.apiKey, cheap ? st.cheapModel : st.model, onUsage: st.addCost);

  Future<AiReply> call(List<AiPart> parts,
      {String? system, int maxTokens = 8000, bool json = false, int timeoutSec = 300}) async {
    if (key.trim().isEmpty) throw AiError(tr('need_key'));
    final reply = provider == 'gemini'
        ? await _gemini(parts, system, maxTokens, json, timeoutSec)
        : await _claude(parts, system, maxTokens, timeoutSec);
    onUsage?.call(model, reply.tin, reply.tout);
    return reply;
  }

  Future<http.Response> _post(Uri url, Map<String, String> headers, Object body, int timeoutSec) async {
    try {
      return await http
          .post(url, headers: headers, body: jsonEncode(body))
          .timeout(Duration(seconds: timeoutSec));
    } on TimeoutException {
      throw AiError(_m('انتهت مهلة الاتصال، حاول مرة أخرى', 'The request timed out, try again'));
    } catch (e) {
      if (e is AiError) rethrow;
      throw AiError(_m('لا يوجد اتصال بالإنترنت', 'No internet connection'));
    }
  }

  Future<AiReply> _claude(List<AiPart> parts, String? system, int maxTokens, int timeoutSec) async {
    final content = <Map<String, dynamic>>[];
    for (final p in parts) {
      if (p.text != null) {
        content.add({'type': 'text', 'text': p.text});
      } else if ((p.mime ?? '').startsWith('image/')) {
        content.add({
          'type': 'image',
          'source': {'type': 'base64', 'media_type': p.mime, 'data': p.b64}
        });
      } else {
        content.add({
          'type': 'document',
          'source': {'type': 'base64', 'media_type': p.mime, 'data': p.b64}
        });
      }
    }
    final body = <String, dynamic>{
      'model': model,
      'max_tokens': maxTokens,
      'messages': [
        {'role': 'user', 'content': content}
      ],
    };
    if (system != null) body['system'] = system;
    final r = await _post(
        Uri.parse('https://api.anthropic.com/v1/messages'),
        {'content-type': 'application/json', 'x-api-key': key.trim(), 'anthropic-version': '2023-06-01'},
        body,
        timeoutSec);
    final txt = utf8.decode(r.bodyBytes);
    if (r.statusCode != 200) {
      String msg = '';
      try {
        msg = '${asMap(asMap(jsonDecode(txt))['error'])['message'] ?? ''}';
      } catch (_) {}
      if (r.statusCode == 401) throw AiError(_m('مفتاح Claude غير صحيح', 'Invalid Claude API key'));
      if (r.statusCode == 429) throw AiError(_m('طلبات كثيرة، انتظر دقيقة', 'Too many requests, wait a minute'));
      if (r.statusCode == 413) throw AiError(_m('الملفات كبيرة جداً، قلل الصفحات', 'Files too large, reduce pages'));
      if (msg.toLowerCase().contains('credit')) throw AiError(_m('رصيد حساب API غير كافٍ', 'Insufficient API credit'));
      if (r.statusCode >= 500) throw AiError(_m('الخدمة مشغولة، حاول بعد قليل', 'Service busy, try later'));
      throw AiError('Claude ${r.statusCode}: $msg');
    }
    final j = asMap(jsonDecode(txt));
    final out = asMapList(j['content']).where((b) => b['type'] == 'text').map((b) => '${b['text']}').join();
    final u = asMap(j['usage']);
    return AiReply(out, (u['input_tokens'] ?? 0) as int, (u['output_tokens'] ?? 0) as int);
  }

  Future<AiReply> _gemini(List<AiPart> parts, String? system, int maxTokens, bool json, int timeoutSec) async {
    final gparts = <Map<String, dynamic>>[];
    for (final p in parts) {
      if (p.text != null) {
        gparts.add({'text': p.text});
      } else {
        gparts.add({
          'inline_data': {'mime_type': p.mime, 'data': p.b64}
        });
      }
    }
    final body = <String, dynamic>{
      'contents': [
        {'role': 'user', 'parts': gparts}
      ],
      'generationConfig': {
        'maxOutputTokens': maxTokens < 8192 ? 8192 : maxTokens * 2,
        if (json) 'responseMimeType': 'application/json',
      },
    };
    if (system != null) {
      body['systemInstruction'] = {
        'parts': [
          {'text': system}
        ]
      };
    }
    final m = model.trim().isEmpty ? 'gemini-3.5-flash-lite' : model.trim();
    final r = await _post(
        Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent'),
        {'content-type': 'application/json', 'x-goog-api-key': key.trim()},
        body,
        timeoutSec);
    final txt = utf8.decode(r.bodyBytes);
    if (r.statusCode != 200) {
      String msg = '';
      try {
        msg = '${asMap(asMap(jsonDecode(txt))['error'])['message'] ?? ''}';
      } catch (_) {}
      if ((r.statusCode == 400 || r.statusCode == 403) && (msg.contains('API key') || msg.contains('API_KEY'))) {
        throw AiError(_m('مفتاح Gemini غير صحيح', 'Invalid Gemini API key'));
      }
      if (r.statusCode == 404) throw AiError(_m('اسم نموذج Gemini غير صحيح: $m', 'Unknown Gemini model: $m'));
      if (r.statusCode == 429) {
        throw AiError(_m('انتهى الحد المجاني لـ Gemini مؤقتاً، انتظر قليلاً أو حتى الغد',
            'Gemini free limit reached, wait a bit or until tomorrow'));
      }
      if (r.statusCode >= 500) throw AiError(_m('خدمة Gemini مشغولة، حاول بعد قليل', 'Gemini is busy, try later'));
      throw AiError('Gemini ${r.statusCode}: $msg');
    }
    final j = asMap(jsonDecode(txt));
    final cands = asMapList(j['candidates']);
    if (cands.isEmpty) throw AiError(_m('لم يرجع Gemini أي رد', 'Gemini returned no answer'));
    final out = asMapList(asMap(cands.first['content'])['parts'])
        .where((p) => p['thought'] != true)
        .map((p) => '${p['text'] ?? ''}')
        .join();
    final u = asMap(j['usageMetadata']);
    return AiReply(out, ((u['promptTokenCount'] ?? 0) as num).toInt(), ((u['candidatesTokenCount'] ?? 0) as num).toInt());
  }

  // ---------------------------------------------------------------- helpers
  Future<Map<String, dynamic>> json(List<AiPart> parts, {String? system, int maxTokens = 8000}) async {
    final r = await call(parts, system: system, maxTokens: maxTokens, json: true);
    return parseJson(r.text);
  }

  Future<String> test() async {
    final r = await call([const AiPart.text('Reply with the single word: OK')], maxTokens: 20, timeoutSec: 40);
    return r.text.trim();
  }
}

Map<String, dynamic> parseJson(String raw) {
  var s = raw.trim();
  s = s.replaceAll(RegExp(r'^```(?:json)?\s*'), '').replaceAll(RegExp(r'\s*```$'), '');
  final a = s.indexOf('{');
  final b = s.lastIndexOf('}');
  if (a < 0 || b < a) throw AiError(_m('رد غير مفهوم من الخدمة، حاول مرة أخرى', 'Unreadable reply, try again'));
  final body = s.substring(a, b + 1);
  try {
    return asMap(jsonDecode(body));
  } catch (_) {
    try {
      return asMap(jsonDecode(body.replaceAllMapped(RegExp(r',\s*([\]}])'), (m) => m[1]!)));
    } catch (_) {
      throw AiError(_m('رد غير مكتمل من الخدمة، حاول مرة أخرى', 'Incomplete reply, try again'));
    }
  }
}

// ------------------------------------------------------------------ prompts
const _system = 'أنت أستاذ جامعي خبير ومصمم مناهج. تكتب بدقة ووضوح، وكل ما تكتبه مستند إلى المحتوى المرفق. '
    'ترد دائماً بكائن JSON واحد صالح فقط بدون أي نص خارجه.';

String langRule(String lang) {
  switch (lang) {
    case 'ar':
      return 'اكتب باللغة العربية الفصحى المبسطة، وأبقِ المصطلحات العلمية بالإنجليزية بين قوسين.';
    case 'en':
      return 'Write in clear English.';
    default:
      return 'اكتب بنفس لغة المحاضرة (إذا كانت إنجليزية فاكتب بالإنجليزية، وإذا كانت عربية فبالعربية).';
  }
}

Future<Map<String, dynamic>> analyzeLecture(Ai ai, List<AiPart> parts, String lang) async {
  final prompt = '''حلّل المحاضرة المرفقة وقسّمها إلى فصول/مواضيع منطقية حسب محتواها (بين 2 و 12 فصلاً).
${langRule(lang)}
لكل فصل اكتب ملخصاً ذكياً ومفيداً للطالب وليس مجرد اختصار:
- overview: فقرة من 2-4 جمل تشرح الفكرة الأساسية ولماذا هي مهمة.
- points: أهم 4-8 نقاط يجب أن يعرفها الطالب، كل نقطة جملة كاملة واضحة.
- definitions: التعريفات المهمة (term, def).
- formulas: القوانين أو المعادلات أو الخطوات الرقمية إن وجدت (نص قصير لكل واحدة)، وإلا قائمة فارغة.
- tips: 1-3 نصائح ذكية للحفظ أو الربط أو الأخطاء الشائعة.
وأضف:
- title: عنوان قصير للمحاضرة.
- summary: ملخص عام للمحاضرة كلها في 4-6 جمل.
- glossary: 8-20 مصطلحاً مهماً: term بلغة المحاضرة، tr ترجمته (للعربية إذا كان إنجليزياً وللإنجليزية إذا كان عربياً)، def تعريف قصير.

أعد JSON بهذا الشكل فقط:
{"title":"...","summary":"...","chapters":[{"title":"...","overview":"...","points":["..."],"definitions":[{"term":"...","def":"..."}],"formulas":["..."],"tips":["..."]}],"glossary":[{"term":"...","tr":"...","def":"..."}]}''';
  final j = await ai.json([...parts, AiPart.text(prompt)], system: _system, maxTokens: 12000);
  if (asMapList(j['chapters']).isEmpty) throw AiError(_m('لم يتم استخراج فصول، حاول مرة أخرى', 'No chapters extracted, try again'));
  return j;
}

Future<Map<String, dynamic>> extractVisuals(Ai ai, List<AiPart> parts, String lang,
    {bool chem = true, bool figures = true, bool hasPdf = false}) async {
  final prompt = '''من المحاضرة المرفقة استخرج رسوماً تعليمية منظمة تساعد الطالب على الفهم والحفظ.
${langRule(lang)}
- mindmap: خريطة ذهنية للمحاضرة كلها: عقدة جذر t مع فروع c (عمق حتى 3 مستويات، كل عقدة نص قصير 1-5 كلمات).
- flows: 0-4 مخططات انسيابية للعمليات أو المراحل أو الخطوات المتسلسلة في المحاضرة، لكل واحد title و steps (2-8 خطوات قصيرة).
- tables: 0-3 جداول مقارنة أو تصنيف مفيدة، لكل جدول title و headers و rows (كل صف بنفس عدد الأعمدة، نصوص قصيرة).
${chem ? '- chemicals: إذا احتوت المحاضرة مركبات أو صيغاً كيميائية فاذكر حتى 10 منها: name (الاسم بالإنجليزية)، smiles (صيغة SMILES صحيحة)، note (ملاحظة قصيرة عن أهميته). إذا لم توجد كيمياء فأعد قائمة فارغة.' : '- chemicals: قائمة فارغة.'}
${figures && hasPdf ? '- figures: الصور والرسوم والمخططات الموجودة فعلاً داخل صفحات المحاضرة المهمة للفهم (حتى 10): page (رقم الصفحة في الملف بدءاً من 1)، title، explain (شرح من 1-3 جمل لما يوضحه الرسم).' : '- figures: قائمة فارغة.'}
لا تخترع محتوى غير موجود في المحاضرة.
أعد JSON فقط:
{"mindmap":{"t":"...","c":[{"t":"...","c":[{"t":"..."}]}]},"flows":[{"title":"...","steps":["..."]}],"tables":[{"title":"...","headers":["..."],"rows":[["..."]]}],"chemicals":[{"name":"...","smiles":"...","note":"..."}],"figures":[{"page":1,"title":"...","explain":"..."}]}''';
  return ai.json([...parts, AiPart.text(prompt)], system: _system, maxTokens: 8000);
}

const typeNames = {
  'mcq': 'اختيار من متعدد (4 خيارات)',
  'tf': 'صح أو خطأ',
  'fill': 'إكمال الفراغ',
  'short': 'سؤال مقالي قصير',
};
const levelNames = {
  'easy': 'سهل',
  'medium': 'متوسط',
  'hard': 'صعب (يحتاج فهماً وتطبيقاً وليس حفظاً)',
  'mixed': 'متدرج: ثلث سهل وثلث متوسط وثلث صعب',
};

Map<String, int> splitCounts(int total, List<String> types) {
  final t = types.isEmpty ? ['mcq'] : types;
  final base = total ~/ t.length;
  final extra = total % t.length;
  final out = <String, int>{};
  for (var i = 0; i < t.length; i++) {
    out[t[i]] = base + (i < extra ? 1 : 0);
  }
  return out;
}

const _questionRules = '''القواعد:
- في الاختيار من متعدد: 4 خيارات بالضبط وخيار واحد صحيح، والخيارات الخاطئة معقولة ومن نفس الموضوع، ولا تستخدم "كل ما سبق".
- في صح أو خطأ: نصف العبارات تقريباً خاطئة.
- في إكمال الفراغ: ضع ____ مكان الكلمة المحذوفة، والإجابة كلمة أو كلمتان.
- في المقالي: إجابة نموذجية من 1-3 جمل.
- لكل سؤال explain: شرح قصير لسبب صحة الإجابة.
- لكل سؤال ch: رقم الفصل الذي ينتمي له السؤال من قائمة الفصول (بدءاً من 0)، أو -1 إن لم يُعرف.
- لا تكرر نفس الفكرة.
الشكل:
{"title":"...","questions":[{"type":"mcq","q":"...","options":["...","...","...","..."],"answer":0,"explain":"...","ch":0},{"type":"tf","q":"...","answer":true,"explain":"...","ch":0},{"type":"fill","q":"... ____ ...","answer":"...","explain":"...","ch":0},{"type":"short","q":"...","answer":"...","explain":"...","ch":0}]}
حقل answer في mcq هو رقم الخيار الصحيح بدءاً من 0.''';

Future<Map<String, dynamic>> generateQuestions(Ai ai, List<AiPart> parts,
    {required int count,
    required List<String> types,
    required String level,
    required String lang,
    List<String> chapterTitles = const [],
    int? focusChapter}) async {
  final counts = splitCounts(count, types);
  final wanted = counts.entries.where((e) => e.value > 0).map((e) => '- ${typeNames[e.key]}: ${e.value}').join('\n');
  final chapters = chapterTitles.isEmpty
      ? ''
      : 'فصول المحاضرة:\n${List.generate(chapterTitles.length, (i) => '$i. ${chapterTitles[i]}').join('\n')}\n';
  final focus = focusChapter == null ? '' : 'اجعل كل الأسئلة عن الفصل رقم $focusChapter فقط: ${chapterTitles[focusChapter]}\n';
  final prompt = '''اكتب اختباراً من المحاضرة المرفقة.
$chapters$focus$wanted
مستوى الصعوبة: ${levelNames[level] ?? 'متوسط'}
${langRule(lang)}
$_questionRules''';
  final j = await ai.json([...parts, AiPart.text(prompt)], system: _system, maxTokens: 1500 + count * 400);
  final qs = validateQuestions(j['questions']);
  if (qs.isEmpty) throw AiError(_m('لم يتم توليد أسئلة صالحة، حاول مرة أخرى', 'No valid questions, try again'));
  return {'title': '${j['title'] ?? ''}', 'questions': qs};
}

List<Map<String, dynamic>> validateQuestions(dynamic raw) {
  final out = <Map<String, dynamic>>[];
  for (final q in asMapList(raw)) {
    final t = '${q['type']}';
    final text = '${q['q'] ?? ''}'.trim();
    if (text.isEmpty || !typeNames.containsKey(t)) continue;
    final item = <String, dynamic>{
      'type': t,
      'q': text,
      'explain': '${q['explain'] ?? ''}'.trim(),
      'ch': (q['ch'] is num) ? (q['ch'] as num).toInt() : -1,
    };
    if (t == 'mcq') {
      final opts = asStrList(q['options']);
      final ans = q['answer'] is num ? (q['answer'] as num).toInt() : int.tryParse('${q['answer']}');
      if (opts.length < 2 || ans == null || ans < 0 || ans >= opts.length) continue;
      item['options'] = opts.take(6).toList();
      item['answer'] = ans;
    } else if (t == 'tf') {
      final a = q['answer'];
      item['answer'] = a is bool ? a : ['true', 'صح', 'صحيح', '1', 'yes'].contains('$a'.trim().toLowerCase());
    } else {
      final a = '${q['answer'] ?? ''}'.trim();
      if (a.isEmpty) continue;
      item['answer'] = a;
    }
    out.add(item);
  }
  return out;
}

Future<Map<String, dynamic>> analyzePastPapers(Ai ai, List<AiPart> pastParts, String lectureContext,
    {required int count, required String lang}) async {
  final prompt = '''المرفقات هي أسئلة امتحانات سابقة لهذه المادة.
${lectureContext.isEmpty ? '' : 'وهذه ملخصات محاضرات المادة للاستعانة بها:\n$lectureContext\n'}
1) ادرسها بعمق واستخرج analysis:
- topics: المواضيع التي تكررت مع weight (نسبة تقريبية من 0 إلى 100 تمثل تكرارها) و note قصيرة.
- styles: 3-6 ملاحظات عن أسلوب الأسئلة (نوعها، صياغتها، ما يركز عليه الأستاذ).
- difficulty: وصف قصير لمستوى الصعوبة.
- predicted: 3-8 مواضيع متوقع ظهورها هذه السنة مع سبب مختصر لكل واحد.
- tips: 3-6 نصائح عملية للتعامل مع هذا الامتحان.
2) اكتب $count سؤالاً جديداً غير مكرر بنفس نمط وأسلوب ومستوى الأسئلة السابقة ويغطي المواضيع الأكثر أهمية.
${langRule(lang)}
$_questionRules
أضف إلى نفس كائن JSON المفتاح analysis بالشكل:
"analysis":{"topics":[{"topic":"...","weight":40,"note":"..."}],"styles":["..."],"difficulty":"...","predicted":["..."],"tips":["..."]}''';
  final j = await ai.json([...pastParts, AiPart.text(prompt)], system: _system, maxTokens: 3000 + count * 400);
  return {
    'title': '${j['title'] ?? ''}',
    'analysis': asMap(j['analysis']),
    'questions': validateQuestions(j['questions']),
  };
}

Future<Map<String, dynamic>> evaluateStudent(Ai ai, Map<String, dynamic> stats) async {
  final prompt = '''أنت مرشد أكاديمي صريح جداً ولا تجامل. هذه إحصائيات طالب في مادة:
${jsonEncode(stats)}
اكتب تقييماً صريحاً وواقعياً بناءً على الأرقام فقط (إذا كان المستوى ضعيفاً قلها بوضوح وبدون تلطيف، وإذا كان جيداً فقل ذلك بدون مبالغة).
${langRule(isAr ? 'ar' : 'en')}
أعد JSON:
{"readiness":0-100,"level":"كلمة أو كلمتان","verdict":"فقرة صريحة من 3-5 جمل","strengths":["..."],"weaknesses":["..."],"plan":["خطوات عملية محددة مرتبة حسب الأولوية مع وقت تقريبي"],"warning":"تحذير مهم إن وجد أو نص فارغ"}''';
  return ai.json([AiPart.text(prompt)], system: _system, maxTokens: 3000);
}

Future<Map<String, dynamic>> nightReview(Ai ai, String context, List<String> weak, int daysLeft) async {
  final prompt = '''الامتحان بعد $daysLeft يوم. هذه ملخصات المادة كلها:
$context
${weak.isEmpty ? '' : 'نقاط ضعف الطالب حسب محاولاته: ${weak.join('، ')}\n'}
جهّز مراجعة ليلة الامتحان: خلاصة مركزة جداً يقرأها الطالب في 20-30 دقيقة، مع تركيز إضافي على نقاط ضعفه.
${langRule(isAr ? 'ar' : 'en')}
أعد JSON:
{"must_know":["أهم 10-15 معلومة يجب معرفتها"],"formulas":["القوانين والمعادلات والأرقام المهمة"],"traps":["أخطاء وفخاخ شائعة في الأسئلة"],"mnemonics":["طرق حفظ سريعة وربط ذكي"],"final_tips":["نصائح لليلة ويوم الامتحان"]}''';
  return ai.json([AiPart.text(prompt)], system: _system, maxTokens: 5000);
}

Future<List<Map<String, dynamic>?>> translateQuestions(Ai ai, List<Map<String, dynamic>> qs, String target) async {
  final items = <Map<String, dynamic>>[];
  for (var i = 0; i < qs.length; i++) {
    final q = qs[i];
    final it = <String, dynamic>{'i': i, 'q': q['q'], 'explain': q['explain'] ?? ''};
    if (q['type'] == 'mcq') it['options'] = q['options'];
    if (q['type'] == 'fill' || q['type'] == 'short') it['answer'] = q['answer'];
    items.add(it);
  }
  final lang = target == 'ar' ? 'العربية' : 'الإنجليزية';
  final prompt = 'ترجم إلى $lang ترجمة دقيقة وواضحة لطالب جامعي. حافظ على نفس عدد العناصر وترتيبها والمفاتيح، '
      'ولا تغيّر ترتيب الخيارات، وأبقِ ____ كما هي، وضع المصطلح الأصلي بين قوسين عند الحاجة. '
      'أعد JSON فقط بالشكل {"items":[...]}.\n\n${jsonEncode({'items': items})}';
  final j = await ai.json([AiPart.text(prompt)], maxTokens: 600 + qs.length * 300);
  final out = List<Map<String, dynamic>?>.filled(qs.length, null);
  for (final it in asMapList(j['items'])) {
    final k = it['i'] is num ? (it['i'] as num).toInt() : -1;
    if (k >= 0 && k < out.length) out[k] = it;
  }
  return out;
}

Future<String> translateText(Ai ai, List<AiPart> parts, String target) async {
  final lang = target == 'ar' ? 'العربية' : 'الإنجليزية (English)';
  final prompt = 'ترجم المحتوى المرفق إلى $lang. إذا كان صورة أو صفحة فاستخرج النص أولاً. '
      'حافظ على الفقرات والعناوين والترقيم، وضع المصطلح العلمي الأصلي بين قوسين بعد ترجمته. اكتب الترجمة فقط.';
  final r = await ai.call([...parts, AiPart.text(prompt)], maxTokens: 6000);
  final t = r.text.trim();
  if (t.isEmpty) throw AiError(_m('تعذرت الترجمة', 'Translation failed'));
  return t;
}

const lengthNames = {
  'short': 'مختصر جداً (نقاط سريعة للمراجعة)',
  'medium': 'متوسط (شرح واضح مع أهم النقاط)',
  'long': 'مفصّل (شرح كامل مع الأمثلة)',
};

/// Summary of a chosen part: selected chapters, a page range, or a free topic.
Future<Map<String, dynamic>> summarizeScope(Ai ai, List<AiPart> parts,
    {required String scope, required String length, required String lang}) async {
  final prompt = '''لخّص من المحتوى المرفق هذا الجزء فقط: $scope
طول الملخص: ${lengthNames[length] ?? lengthNames['medium']}
${langRule(lang)}
اكتب ملخصاً ذكياً يساعد الطالب على الفهم والحفظ، وليس مجرد اختصار. إذا لم يوجد المطلوب في المحتوى فقل ذلك في summary.
أعد JSON فقط:
{"title":"عنوان قصير","summary":"فقرة أو فقرتان","points":["أهم النقاط"],"definitions":[{"term":"...","def":"..."}],"formulas":["..."],"tips":["نصائح للحفظ"]}''';
  final j = await ai.json([...parts, AiPart.text(prompt)], system: _system, maxTokens: length == 'long' ? 9000 : 5000);
  if ('${j['summary'] ?? ''}'.trim().isEmpty && asStrList(j['points']).isEmpty) {
    throw AiError(isAr ? 'لم يتم إنشاء ملخص، حاول مرة أخرى' : 'No summary produced, try again');
  }
  return j;
}

// ------------------------------------------------------------------ flashcards & ask
Future<List<(String, String)>> makeFlashcards(Ai ai, String context, String lang, int count) async {
  final prompt = '''حوّل محتوى المحاضرة التالي إلى $count بطاقة حفظ للمراجعة بالتكرار المتباعد.
- الوجه الأمامي: سؤال قصير ومباشر أو مصطلح أو "ما هو/عرّف/علّل/ما الفرق بين".
- الوجه الخلفي: إجابة مختصرة دقيقة (سطر إلى ثلاثة أسطر) مأخوذة من المحتوى فقط.
- غطِّ أهم الأفكار والتعاريف والقوانين، ولا تكرر.
${langRule(lang)}
الشكل: {"cards":[{"front":"...","back":"..."}]}
المحتوى:
$context''';
  final j = await ai.json([AiPart.text(prompt)], system: _system, maxTokens: 800 + count * 160);
  return asMapList(j['cards'])
      .map((c) => ('${c['front'] ?? ''}'.trim(), '${c['back'] ?? ''}'.trim()))
      .where((c) => c.$1.isNotEmpty && c.$2.isNotEmpty)
      .toList();
}

/// Answers a student question using only the lecture content (tutor style).
Future<String> askLecture(Ai ai, List<AiPart> parts, List<Map<String, dynamic>> history, String question) async {
  final h = StringBuffer();
  final recent = history.length > 8 ? history.sublist(history.length - 8) : history;
  for (final m in recent) {
    h.writeln(m['role'] == 'user' ? 'الطالب: ${m['text']}' : 'المدرّس: ${m['text']}');
  }
  const system = 'أنت مدرّس خصوصي صبور يشرح للطالب من محتوى المحاضرة المرفقة فقط. '
      'اشرح بوضوح وبخطوات وأمثلة قصيرة عند الحاجة، واستخدم نفس لغة سؤال الطالب. '
      'إذا كان السؤال غير موجود في المحاضرة فقل ذلك بصراحة ثم أعطِ توضيحاً عاماً مختصراً مع التنبيه أنه من خارج المحاضرة. '
      'لا تستخدم JSON. اكتب نصاً عادياً منسقاً بسطور قصيرة ونقاط.';
  final prompt = '''${h.isEmpty ? '' : 'المحادثة السابقة:\n$h\n'}سؤال الطالب الآن: $question''';
  final r = await ai.call([...parts, AiPart.text(prompt)], system: system, maxTokens: 1800, timeoutSec: 180);
  final t = r.text.trim();
  if (t.isEmpty) throw AiError(_m('لم يصل رد، حاول مرة أخرى', 'No answer, try again'));
  return t;
}
