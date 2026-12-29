import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'buddy.dart';
import 'content.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

Mood moodFor(String id) => switch (id) {
      'happy' => Mood.happy,
      'sad' => Mood.sad,
      'scared' => Mood.scared,
      'angry' => Mood.angry,
      _ => Mood.neutral,
    };

/// التعرف على المشاعر: الشخصية تگول شعور والطفل يدور على الوجه، وبعدها يقلده.
class EmotionsScreen extends StatefulWidget {
  const EmotionsScreen({super.key});

  @override
  State<EmotionsScreen> createState() => _EmotionsScreenState();
}

class _EmotionsScreenState extends State<EmotionsScreen> with BuddySpeaker {
  static const rounds = 6;
  final _rnd = Random();
  bool hard = false; // سهل = وجهين، أصعب = أربعة
  int round = 0;
  int firstTry = 0;
  bool missed = false;
  bool locked = false;
  bool finished = false;
  Emotion? target;
  List<Emotion> options = [];
  final Set<String> wrong = {};
  String? right;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      speak('emotion_intro', withMood: Mood.happy);
      if (await wait(3800)) _next();
    });
  }

  void _next() {
    final all = AppScope.read(context).content.emotions;
    final t = all[_rnd.nextInt(all.length)];
    final others = all.where((e) => e.id != t.id).toList()..shuffle(_rnd);
    final opts = [t, ...others.take(hard ? 3 : 1)]..shuffle(_rnd);
    setState(() {
      target = t;
      options = opts;
      wrong.clear();
      right = null;
      missed = false;
      locked = false;
    });
    speak('emotion_ask', vars: {'emotion': t.adj}, audioKey: 'emotion_ask_${t.id}', withMood: Mood.neutral);
  }

  Future<void> pick(Emotion e) async {
    if (locked || target == null) return;
    if (e.id != target!.id) {
      setState(() {
        wrong.add(e.id);
        missed = true;
      });
      speak('try_again', withMood: Mood.calm);
      return;
    }
    setState(() {
      right = e.id;
      locked = true;
      round++;
      if (!missed) firstTry++;
    });
    speak('emotion_right', vars: {'emotion': e.name}, audioKey: 'emotion_right_${e.id}', withMood: moodFor(e.id));
    if (!await wait(4200)) return;
    if (round >= rounds) {
      setState(() => finished = true);
      speak('emotion_done', withMood: Mood.happy);
      appState.logActivity('emotions', detail: 'صح من أول محاولة $firstTry من $rounds (${hard ? '4 وجوه' : 'وجهين'})');
    } else {
      _next();
    }
  }

  void restart() {
    setState(() {
      round = 0;
      firstTry = 0;
      finished = false;
    });
    _next();
  }

  @override
  Widget build(BuildContext context) {
    return ActivityScaffold(
      title: 'المشاعر',
      bubble: bubble,
      mood: mood,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('سهل')),
                  ButtonSegment(value: true, label: Text('أصعب')),
                ],
                selected: {hard},
                onSelectionChanged: (s) {
                  setState(() => hard = s.first);
                  if (!finished && !locked && target != null) _next();
                },
              ),
              const Spacer(),
              for (var i = 0; i < rounds; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Icon(i < round ? Icons.star_rounded : Icons.star_border_rounded, color: Calm.primary, size: 26),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: finished
                ? Center(
                    child: FilledButton.icon(
                      onPressed: restart,
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('نلعب مرة ثانية'),
                    ),
                  )
                : LayoutBuilder(builder: (context, box) {
                    final n = options.length;
                    final cols = n == 2 ? 2 : (box.maxWidth > box.maxHeight ? 4 : 2);
                    return GridView.count(
                      crossAxisCount: cols,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      // البطاقة تتعدل حسب الشاشة حتى الفم والاسم يبينون كلهم (تابلت بالعرض، مستوى سهل)
                      childAspectRatio: fitAspect(box, n, cols, spacing: 16, min: 0.9, max: 6),
                      physics: const NeverScrollableScrollPhysics(),
                      children: [for (final e in options) _faceCard(e)],
                    );
                  }),
          ),
        ],
      ),
    );
  }

  Widget _faceCard(Emotion e) {
    final isWrong = wrong.contains(e.id);
    final isRight = right == e.id;
    return Semantics(
      button: true,
      label: e.name,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: isWrong ? 0.4 : 1,
        child: Material(
          color: isRight ? Calm.sage : Calm.card,
          borderRadius: BorderRadius.circular(28),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () => pick(e),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Expanded(child: FittedBox(child: BuddyFace(mood: moodFor(e.id), size: 160))),
                  const SizedBox(height: 6),
                  Text(e.name, style: Theme.of(context).textTheme.titleLarge),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
