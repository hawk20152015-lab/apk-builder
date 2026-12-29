import 'package:material_ui/material_ui.dart';

import 'act_calm.dart';
import 'act_emotions.dart';
import 'act_focus.dart';
import 'act_routine.dart';
import 'act_turns.dart';
import 'app_state.dart';
import 'buddy.dart';
import 'scope.dart';
import 'screen_adult.dart';
import 'theme.dart';
import 'widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with BuddySpeaker {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _greet());
  }

  void _greet() {
    final st = AppScope.read(context).state;
    final c = st.currentChild;
    if (c == null) {
      speak('pick_child', withMood: Mood.happy);
    } else {
      speak('hello', vars: {'name': c.nickname}, withMood: Mood.happy);
    }
  }

  void _choose(Child c) {
    AppScope.read(context).state.startSession(c);
    _greet();
  }

  Future<void> _open(Widget screen) async {
    AppScope.read(context).voice.stop();
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) _greet();
  }

  void _endSession() {
    speak('bye', withMood: Mood.happy);
    AppScope.read(context).state.endSession();
  }

  Future<void> _openAdult() async {
    AppScope.read(context).voice.stop();
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AdultScreen()));
    if (mounted) setState(() {});
  }

  Future<void> _addChild() async {
    final name = await askNickname(context);
    if (name != null && name.isNotEmpty && mounted) {
      final c = AppScope.read(context).state.addChild(name);
      _choose(c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context).state;
    final child = st.currentChild;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final compact = box.maxHeight < 600;
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text('صديقي', style: Theme.of(context).textTheme.displaySmall),
                    const Spacer(),
                    HoldButton(label: 'للكبار: اضغط مطوّل', onComplete: _openAdult),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Buddy(size: compact ? 110 : 170, mood: mood),
                    const SizedBox(width: 16),
                    Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: SpeechBubble(bubble))),
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(child: child == null ? _childPicker(st) : _activities()),
                if (child != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(
                      children: [
                        Text('الجلسة ويه: ${child.nickname}', style: Theme.of(context).textTheme.titleMedium),
                        const Spacer(),
                        OutlinedButton.icon(
                          onPressed: _endSession,
                          icon: const Icon(Icons.waving_hand_rounded),
                          label: const Text('إنهاء الجلسة'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _childPicker(AppState st) {
    const colors = [Calm.sky, Calm.sage, Calm.sand, Calm.peach, Calm.lavender, Calm.rose];
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth > 900 ? 4 : (box.maxWidth > 560 ? 3 : 2);
      return GridView.count(
        crossAxisCount: cols,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 1.4,
        children: [
          for (var i = 0; i < st.children.length; i++)
            BigTile(
              icon: '🧒',
              label: st.children[i].nickname,
              color: colors[i % colors.length],
              iconSize: 48,
              onTap: () => _choose(st.children[i]),
            ),
          BigTile(icon: '➕', label: 'طفل جديد', color: Calm.card, iconSize: 44, onTap: _addChild),
        ],
      );
    });
  }

  Widget _activities() {
    final items = [
      ('🗓️', 'الروتين', Calm.sky, const RoutineScreen()),
      ('🔁', 'دوري ودورك', Calm.sage, const TurnsScreen()),
      ('😊', 'المشاعر', Calm.sand, const EmotionsScreen()),
      ('⏳', 'التركيز', Calm.peach, const FocusScreen()),
      ('🫧', 'ركن الهدوء', Calm.lavender, const CalmScreen()),
    ];
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth > box.maxHeight * 1.4;
      final cols = wide ? 5 : (box.maxWidth > 560 ? 3 : 2);
      return GridView.count(
        crossAxisCount: cols,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: wide ? 0.85 : 1.1,
        children: [
          for (final (icon, label, color, screen) in items)
            BigTile(icon: icon, label: label, color: color, iconSize: 72, onTap: () => _open(screen)),
        ],
      );
    });
  }
}

/// نافذة إدخال اسم مستعار للطفل.
Future<String?> askNickname(BuildContext context, {String initial = ''}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('اسم الطفل'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: ctrl,
            autofocus: true,
            style: const TextStyle(fontSize: 22),
            decoration: const InputDecoration(hintText: 'اسم مستعار أو رقم'),
            onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
          ),
          const SizedBox(height: 8),
          const Text('نحفظ اسم مستعار بس، بدون أي معلومات طبية.', style: TextStyle(fontSize: 15, color: Calm.muted)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.of(context).pop(ctrl.text.trim()), child: const Text('حفظ')),
      ],
    ),
  );
}
