import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'buddy.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Stage { pick, focus, rest, done }

/// مؤقت التركيز: دائرة تصغر شوية شوية، وبعدها استراحة حركة قصيرة.
class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key});

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> with BuddySpeaker {
  static const restSeconds = 60;
  _Stage stage = _Stage.pick;
  int total = 0;
  int left = 0;
  bool paused = false;
  bool saidHalf = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => speak('focus_pick'));
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (stage == _Stage.focus && total - left >= 30) {
      // طلع قبل ما يخلص: ينحسب بس كمحاولة
      _log(completed: false);
    }
    super.dispose();
  }

  void _log({required bool completed}) {
    final mins = ((total - left) / 60).toStringAsFixed(1);
    logLater(
          'focus',
          completed: completed,
          detail: completed ? 'تركيز ${total ~/ 60} دقايق' : 'وقف بعد $mins دقيقة من ${total ~/ 60}',
        );
  }

  void start(int minutes) {
    setState(() {
      stage = _Stage.focus;
      total = minutes * 60;
      left = total;
      paused = false;
      saidHalf = false;
    });
    speak('focus_start', withMood: Mood.calm);
    _run();
  }

  void _run() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted || paused) return;
    setState(() => left--);
    if (stage == _Stage.focus) {
      if (!saidHalf && left <= total ~/ 2) {
        saidHalf = true;
        speak('focus_half', withMood: Mood.happy);
      }
      if (left <= 0) {
        _log(completed: true);
        setState(() {
          stage = _Stage.rest;
          left = restSeconds;
          total = restSeconds;
        });
        speak('focus_done', withMood: Mood.happy);
        Future<void>.delayed(const Duration(seconds: 4), () {
          if (mounted && stage == _Stage.rest) speak('move_break', withMood: Mood.happy);
        });
      }
    } else if (stage == _Stage.rest && left <= 0) {
      _timer?.cancel();
      setState(() => stage = _Stage.done);
      speak('break_done', withMood: Mood.happy);
    }
  }

  void stopEarly() {
    _timer?.cancel();
    if (stage == _Stage.focus && total - left >= 30) _log(completed: false);
    setState(() => stage = _Stage.pick);
    speak('nice_try', withMood: Mood.calm);
  }

  String _fmt(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return ActivityScaffold(
      title: 'مؤقت التركيز',
      bubble: bubble,
      mood: mood,
      child: switch (stage) {
        _Stage.pick => _picker(),
        _Stage.done => Center(
            child: FilledButton.icon(
              onPressed: () => setState(() => stage = _Stage.pick),
              icon: const Icon(Icons.replay_rounded),
              label: const Text('مرة ثانية'),
            ),
          ),
        _ => _timerView(),
      },
    );
  }

  Widget _picker() {
    const options = [(2, Calm.sage), (5, Calm.sky), (10, Calm.lavender)];
    return LayoutBuilder(builder: (context, box) {
      return GridView.count(
        crossAxisCount: box.maxWidth > 600 ? 3 : 1,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: box.maxWidth > 600 ? 1.2 : 3,
        children: [
          for (final (m, c) in options)
            BigTile(icon: '⏳', label: '$m دقايق', color: c, onTap: () => start(m)),
        ],
      );
    });
  }

  Widget _timerView() {
    final rest = stage == _Stage.rest;
    final frac = total == 0 ? 0.0 : left / total;
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final d = min(box.maxWidth, box.maxHeight) * 0.95;
            return Center(
              child: SizedBox(
                width: d,
                height: d,
                child: CustomPaint(
                  painter: _RingPainter(frac, rest ? Calm.peach : Calm.primary),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(rest ? '🤸' : '📚', style: TextStyle(fontSize: d * 0.16)),
                        Text(_fmt(left),
                            style: TextStyle(fontSize: d * 0.14, fontWeight: FontWeight.w700, color: Calm.text)),
                        Text(rest ? 'استراحة حركة' : 'وقت التركيز',
                            style: Theme.of(context).textTheme.titleMedium),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilledButton.tonalIcon(
              onPressed: () => setState(() => paused = !paused),
              icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
              label: Text(paused ? 'كمّل' : 'توقف شوية'),
            ),
            const SizedBox(width: 16),
            OutlinedButton.icon(
              onPressed: stopEarly,
              icon: const Icon(Icons.stop_rounded),
              label: const Text('إنهاء'),
            ),
          ],
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  final double frac;
  final Color color;
  _RingPainter(this.frac, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 14;
    canvas.drawCircle(c, r, Paint()..color = Calm.card);
    // قرص يصغر حسب الوقت الباقي (بصري للطفل اللي ما يقرأ الساعة)
    final sweep = 2 * pi * frac.clamp(0.0, 1.0);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -pi / 2, -sweep, true,
        Paint()..color = color.withValues(alpha: 0.35));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10,
    );
    canvas.drawCircle(c, r * 0.62, Paint()..color = Calm.card);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.frac != frac || old.color != color;
}
