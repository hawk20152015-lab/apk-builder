import 'package:material_ui/material_ui.dart';

import 'buddy.dart';
import 'theme.dart';
import 'widgets.dart';

/// ركن الهدوء: تنفس بطيء ويه دائرة تكبر وتصغر (4 ثواني شهيق، 4 ثواني زفير).
class CalmScreen extends StatefulWidget {
  const CalmScreen({super.key});

  @override
  State<CalmScreen> createState() => _CalmScreenState();
}

class _CalmScreenState extends State<CalmScreen> with BuddySpeaker, SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 8));
  int breaths = 0;
  bool inhale = true;
  bool logged = false;

  @override
  void initState() {
    super.initState();
    mood = Mood.calm;
    _c.addListener(_onTick);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      speak('calm_intro', withMood: Mood.calm);
      if (await wait(3000)) _c.repeat();
    });
  }

  void _onTick() {
    final nowInhale = _c.value < 0.5;
    if (nowInhale != inhale) {
      inhale = nowInhale;
      if (inhale) {
        breaths++;
        if (breaths == 5) {
          speak('calm_good', withMood: Mood.calm);
          _logOnce();
          setState(() {});
          return;
        }
      }
      speak(inhale ? 'calm_in' : 'calm_out', withMood: Mood.calm);
    }
  }

  void _logOnce() {
    if (logged) return;
    logged = true;
    logLater('calm', detail: '$breaths أنفاس');
  }

  @override
  void dispose() {
    if (!logged && breaths >= 1) {
      logged = true;
      logLater('calm', detail: '$breaths أنفاس');
    }
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ActivityScaffold(
      title: 'ركن الهدوء',
      bubble: bubble,
      mood: mood,
      background: const Color(0xFFEDE8F3),
      child: LayoutBuilder(builder: (context, box) {
        final maxD = (box.maxWidth < box.maxHeight ? box.maxWidth : box.maxHeight) * 0.9;
        return AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            // ناعم: يكبر بالنص الأول ويصغر بالنص الثاني
            final v = _c.value < 0.5 ? _c.value * 2 : (1 - _c.value) * 2;
            final eased = Curves.easeInOut.transform(v);
            final d = maxD * (0.45 + 0.55 * eased);
            return Column(
              children: [
                Expanded(
                  child: Center(
                    child: Container(
                      width: d,
                      height: d,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Calm.lavender.withValues(alpha: 0.7),
                        border: Border.all(color: Calm.primary.withValues(alpha: 0.4), width: 4),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _c.isAnimating ? (inhale ? 'شهيق' : 'زفير') : '',
                        style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w600, color: Calm.text),
                      ),
                    ),
                  ),
                ),
                Text('عدد الأنفاس: $breaths', style: Theme.of(context).textTheme.titleMedium),
              ],
            );
          },
        );
      }),
    );
  }
}
