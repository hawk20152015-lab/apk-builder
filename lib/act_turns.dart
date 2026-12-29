import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'buddy.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Phase { intro, buddy, child, done }

/// دوري ودورك: الشخصية تلعب وتنتظر الطفل، وتمدحه لما يلتزم بدوره.
class TurnsScreen extends StatefulWidget {
  const TurnsScreen({super.key});

  @override
  State<TurnsScreen> createState() => _TurnsScreenState();
}

class _TurnsScreenState extends State<TurnsScreen> with BuddySpeaker {
  static const rounds = 5;
  static const pads = [
    ('⭐', Calm.sand, 'نجمة'),
    ('🌙', Calm.lavender, 'گمر'),
    ('🌸', Calm.rose, 'وردة'),
    ('🍀', Calm.sage, 'ورقة'),
  ];

  final _rnd = Random();
  _Phase phase = _Phase.intro;
  int round = 0;
  int waitedRounds = 0;
  bool interruptedThisRound = false;
  int? lit;
  int? childPick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      speak('turn_intro');
      if (await wait(3500)) _buddyTurn();
    });
  }

  Future<void> _buddyTurn() async {
    setState(() {
      phase = _Phase.buddy;
      interruptedThisRound = false;
      childPick = null;
      lit = null;
    });
    speak('turn_mine', withMood: Mood.happy);
    if (!await wait(1800)) return;
    setState(() => lit = _rnd.nextInt(pads.length));
    if (!await wait(1400)) return;
    setState(() {
      lit = null;
      phase = _Phase.child;
    });
    speak('turn_yours', withMood: Mood.happy);
  }

  Future<void> tapPad(int i) async {
    if (phase == _Phase.buddy) {
      if (!interruptedThisRound) {
        interruptedThisRound = true;
        speak('turn_wait', withMood: Mood.neutral);
      }
      return;
    }
    if (phase != _Phase.child) return;
    setState(() {
      childPick = i;
      phase = _Phase.intro; // نوقف اللمس لحظة
      round++;
      if (!interruptedThisRound) waitedRounds++;
    });
    if (!interruptedThisRound) {
      speak('turn_thanks_wait', withMood: Mood.happy);
    } else {
      praise();
    }
    if (!await wait(2200)) return;
    if (round >= rounds) {
      setState(() {
        phase = _Phase.done;
        childPick = null;
      });
      speak('turn_done', withMood: Mood.happy);
      appState.logActivity('turns', detail: 'انتظر دوره $waitedRounds من $rounds');
    } else {
      _buddyTurn();
    }
  }

  void restart() {
    setState(() {
      round = 0;
      waitedRounds = 0;
    });
    _buddyTurn();
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (phase) {
      _Phase.buddy => 'دور صديقي 🤖',
      _Phase.child => 'دورك أنت ⭐',
      _Phase.done => 'خلصنا 🎉',
      _Phase.intro => ' ',
    };
    return ActivityScaffold(
      title: 'دوري ودورك',
      bubble: bubble,
      mood: mood,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: phase == _Phase.child ? Calm.sage : Calm.card,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                ),
              ),
              const SizedBox(width: 12),
              for (var i = 0; i < rounds; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Icon(
                    i < round ? Icons.circle : Icons.circle_outlined,
                    color: Calm.primary,
                    size: 22,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: phase == _Phase.done
                ? Center(
                    child: FilledButton.icon(
                      onPressed: restart,
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('نلعب مرة ثانية'),
                    ),
                  )
                : LayoutBuilder(builder: (context, box) {
                    final wide = box.maxWidth > box.maxHeight;
                    return GridView.count(
                      crossAxisCount: wide ? 4 : 2,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        for (var i = 0; i < pads.length; i++) _pad(i),
                      ],
                    );
                  }),
          ),
        ],
      ),
    );
  }

  Widget _pad(int i) {
    final (icon, color, name) = pads[i];
    final active = lit == i || childPick == i;
    return Semantics(
      button: true,
      label: name,
      child: GestureDetector(
        onTap: () => tapPad(i),
        child: AnimatedScale(
          scale: active ? 1.08 : 1,
          duration: const Duration(milliseconds: 300),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            decoration: BoxDecoration(
              color: active ? color : color.withValues(alpha: 0.55),
              shape: BoxShape.circle,
              border: Border.all(color: active ? Calm.primaryDark : Colors.transparent, width: 6),
            ),
            alignment: Alignment.center,
            child: Text(icon, style: const TextStyle(fontSize: 64)),
          ),
        ),
      ),
    );
  }
}
