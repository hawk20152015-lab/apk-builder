import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'buddy.dart';
import 'scope.dart';
import 'theme.dart';
import 'voice.dart';

/// فقاعة كلام الشخصية.
class SpeechBubble extends StatelessWidget {
  final String text;
  const SpeechBubble(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: text.isEmpty
          ? const SizedBox.shrink()
          : Container(
              key: ValueKey(text),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              decoration: BoxDecoration(
                color: Calm.card,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: Calm.primary.withValues(alpha: 0.35), width: 2),
              ),
              child: Text(text, style: Theme.of(context).textTheme.titleLarge),
            ),
    );
  }
}

/// زر كبير بصورة ونص.
class BigTile extends StatelessWidget {
  final String icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final double iconSize;
  final bool done;
  final bool highlighted;
  const BigTile({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
    this.iconSize = 64,
    this.done = false,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: highlighted ? Calm.primaryDark : Colors.transparent,
                width: 5,
              ),
            ),
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(icon, style: TextStyle(fontSize: iconSize)),
                      const SizedBox(height: 8),
                      Text(label,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                if (done)
                  const Positioned(
                    top: 0,
                    left: 0,
                    child: CircleAvatar(
                      radius: 22,
                      backgroundColor: Calm.good,
                      child: Icon(Icons.check_rounded, color: Colors.white, size: 30),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// كل تمرين يستخدم هذا: يحفظ جملة الشخصية ومزاجها ويشغل الصوت.
mixin BuddySpeaker<T extends StatefulWidget> on State<T> {
  String bubble = '';
  Mood mood = Mood.happy;

  void speak(String key, {Map<String, String> vars = const {}, String? audioKey, Mood? withMood}) {
    if (!mounted) return;
    final scope = AppScope.read(context);
    final text = scope.content.line(key, vars);
    setState(() {
      bubble = text;
      if (withMood != null) mood = withMood;
    });
    scope.voice.say(text, audioKey: audioKey ?? key);
  }

  int _praiseIdx = 0;
  void praise() {
    const keys = ['well_done', 'great', 'nice_try'];
    speak(keys[_praiseIdx++ % 2], withMood: Mood.happy);
  }

  VoiceService? _voice;
  AppState? _appState;

  /// الحالة محفوظة هنا حتى نگدر نسجل حتى بعد ما الشاشة تنسد.
  AppState get appState => _appState!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    _voice = scope.voice;
    _appState = scope.state;
  }

  /// تسجيل آمن من داخل dispose.
  void logLater(String activity, {bool completed = true, String detail = ''}) {
    final st = _appState;
    if (st == null) return;
    Future<void>.microtask(() => st.logActivity(activity, completed: completed, detail: detail));
  }

  @override
  void dispose() {
    _voice?.stop();
    super.dispose();
  }

  /// تأخير آمن (ما يشتغل إذا الطفل طلع من الشاشة).
  Future<bool> wait(int ms) async {
    await Future<void>.delayed(Duration(milliseconds: ms));
    return mounted;
  }
}

/// هيكل شاشة التمرين: زر رجوع كبير، الشخصية والفقاعة، وتحتها التمرين.
class ActivityScaffold extends StatelessWidget {
  final String title;
  final String bubble;
  final Mood mood;
  final Widget child;
  final Color background;
  const ActivityScaffold({
    super.key,
    required this.title,
    required this.bubble,
    required this.mood,
    required this.child,
    this.background = Calm.bg,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final compact = box.maxHeight < 560;
          final buddySize = compact ? 90.0 : 130.0;
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton.filledTonal(
                      iconSize: 34,
                      tooltip: 'رجوع',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.home_rounded),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(title, style: Theme.of(context).textTheme.headlineMedium)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Buddy(size: buddySize, mood: mood),
                    const SizedBox(width: 12),
                    Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: SpeechBubble(bubble))),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(child: child),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// زر للكبار: لازم ينضغط مطوّل حتى ما يفتحه الطفل بالغلط.
class HoldButton extends StatefulWidget {
  final String label;
  final VoidCallback onComplete;
  final Duration duration;
  const HoldButton({super.key, required this.label, required this.onComplete, this.duration = const Duration(seconds: 3)});

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        _c.reset();
        widget.onComplete();
      }
    });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _c.forward(),
      onTapUp: (_) => _c.reverse(),
      onTapCancel: () => _c.reverse(),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Calm.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Calm.muted.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  value: _c.value,
                  strokeWidth: 4,
                  backgroundColor: Calm.muted.withValues(alpha: 0.2),
                ),
              ),
              const SizedBox(width: 10),
              Text(widget.label, style: const TextStyle(fontSize: 16, color: Calm.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// نسبة الخلايا حتى كل الصور تبين بدون تمرير.
double fitAspect(BoxConstraints box, int count, int cols, {double spacing = 14, double min = 0.7, double max = 2.2}) {
  final rows = (count / cols).ceil();
  final w = (box.maxWidth - spacing * (cols - 1)) / cols;
  final h = (box.maxHeight - spacing * (rows - 1)) / rows;
  if (h <= 0) return 1;
  return (w / h).clamp(min, max);
}
