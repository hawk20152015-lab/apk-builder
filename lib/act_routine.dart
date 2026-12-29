import 'package:material_ui/material_ui.dart';

import 'buddy.dart';
import 'content.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

const _tileColors = [Calm.sky, Calm.sage, Calm.sand, Calm.peach, Calm.lavender, Calm.rose];

/// الروتين المصوّر: خطوات اليوم بالصور والصوت، وعلامة صح لكل خطوة.
class RoutineScreen extends StatefulWidget {
  const RoutineScreen({super.key});

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> with BuddySpeaker {
  Routine? routine;
  final Set<int> done = {};
  bool finished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => speak('routine_pick'));
  }

  int get current {
    for (var i = 0; i < (routine?.steps.length ?? 0); i++) {
      if (!done.contains(i)) return i;
    }
    return -1;
  }

  void pick(Routine r) {
    setState(() {
      routine = r;
      done.clear();
      finished = false;
    });
    speak('routine_intro', vars: {'routine': r.title}, audioKey: 'routine_intro_${r.id}');
    Future<void>.delayed(const Duration(milliseconds: 2600), () {
      if (mounted && routine == r && done.isEmpty) _sayStep();
    });
  }

  void _sayStep() {
    final r = routine;
    final i = current;
    if (r == null || i < 0) return;
    speak('routine_step', vars: {'step': r.steps[i].text}, audioKey: 'routine_${r.id}_${i + 1}', withMood: Mood.happy);
  }

  Future<void> tapStep(int i) async {
    final r = routine!;
    if (finished) return;
    if (done.contains(i)) {
      speak('routine_step', vars: {'step': r.steps[i].text}, audioKey: 'routine_${r.id}_${i + 1}');
      return;
    }
    // الخطوات بالترتيب: نفس الترتيب كل مرة يريّح الطفل
    if (i != current) {
      _sayStep();
      return;
    }
    setState(() => done.add(i));
    if (done.length == r.steps.length) {
      setState(() => finished = true);
      speak('routine_done', withMood: Mood.happy);
      appState.logActivity('routine', detail: '${r.title}: ${r.steps.length} خطوات');
      return;
    }
    praise();
    if (await wait(1600)) _sayStep();
  }

  @override
  Widget build(BuildContext context) {
    final content = AppScope.of(context).content;
    final r = routine;
    return PopScope(
      canPop: r == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => routine = null);
      },
      child: ActivityScaffold(
        title: r?.title ?? 'الروتين المصوّر',
        bubble: bubble,
        mood: mood,
        child: r == null ? _pickList(content.routines) : _steps(r),
      ),
    );
  }

  Widget _pickList(List<Routine> routines) {
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth > 700 ? 3 : 2;
      return GridView.count(
        crossAxisCount: cols,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 1.3,
        children: [
          for (var i = 0; i < routines.length; i++)
            BigTile(
              icon: routines[i].icon,
              label: routines[i].title,
              color: _tileColors[i % _tileColors.length],
              onTap: () => pick(routines[i]),
            ),
        ],
      );
    });
  }

  Widget _steps(Routine r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: done.length / r.steps.length,
          minHeight: 14,
          borderRadius: BorderRadius.circular(8),
          backgroundColor: Calm.card,
          color: Calm.good,
        ),
        const SizedBox(height: 14),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final n = r.steps.length;
            final wide = box.maxWidth > box.maxHeight;
            final cols = wide ? (n <= 4 ? n : (n <= 6 ? 3 : 4)) : 2;
            return GridView.count(
              crossAxisCount: cols,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: fitAspect(box, n, cols),
              children: [
                for (var i = 0; i < r.steps.length; i++)
                  Opacity(
                    opacity: (done.contains(i) || i == current) ? 1 : 0.55,
                    child: BigTile(
                      icon: r.steps[i].icon,
                      label: '${i + 1}. ${r.steps[i].text}',
                      color: _tileColors[i % _tileColors.length],
                      done: done.contains(i),
                      highlighted: i == current,
                      onTap: () => tapStep(i),
                    ),
                  ),
              ],
            );
          }),
        ),
        if (finished)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.icon(
              onPressed: () => setState(() => routine = null),
              icon: const Icon(Icons.replay_rounded),
              label: const Text('روتين ثاني'),
            ),
          ),
      ],
    );
  }
}
