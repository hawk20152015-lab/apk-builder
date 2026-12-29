import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'scope.dart';
import 'theme.dart';

enum Mood { happy, sad, scared, angry, calm, neutral }

/// "صديقي": شخصية روبوت بسيطة مرسومة بالكود (بدون صور خارجية).
/// نفس الوجه راح ينعرض لاحقاً على شاشة الروبوت الحقيقي.
class Buddy extends StatefulWidget {
  final double size;
  final Mood mood;

  /// إذا true يحرك الفم ويه الصوت.
  final bool listenToVoice;
  const Buddy({super.key, this.size = 160, this.mood = Mood.happy, this.listenToVoice = true});

  @override
  State<Buddy> createState() => _BuddyState();
}

class _BuddyState extends State<Buddy> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = AppScope.of(context).state.settings.reduceMotion;
    if (reduce) {
      _c.stop();
      _c.value = 0.3;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final reduce = scope.state.settings.reduceMotion;
    return ValueListenableBuilder<bool>(
      valueListenable: scope.voice.speaking,
      builder: (context, speaking, _) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final talking = widget.listenToVoice && speaking;
          final mouth = talking ? (0.35 + 0.65 * (sin(t * 2 * pi * 9)).abs()) : 0.0;
          final blink = (!reduce && t > 0.92 && t < 0.97) ? 0.1 : 1.0;
          final float = reduce ? 0.0 : sin(t * 2 * pi) * widget.size * 0.02;
          return Transform.translate(
            offset: Offset(0, float),
            child: SizedBox(
              width: widget.size,
              height: widget.size * 1.12,
              child: CustomPaint(painter: BuddyPainter(mood: widget.mood, mouthOpen: mouth, blink: blink)),
            ),
          );
        },
      ),
    );
  }
}

/// وجه ثابت بدون حركة (للعبة المشاعر).
class BuddyFace extends StatelessWidget {
  final double size;
  final Mood mood;
  const BuddyFace({super.key, required this.mood, this.size = 120});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size * 1.12,
        child: CustomPaint(painter: BuddyPainter(mood: mood)),
      );
}

class BuddyPainter extends CustomPainter {
  final Mood mood;
  final double mouthOpen;
  final double blink;
  BuddyPainter({required this.mood, this.mouthOpen = 0, this.blink = 1});

  static const body = Color(0xFF8FC1B5);
  static const bodyDark = Color(0xFF5E9488);
  static const screen = Color(0xFF26403F);
  static const glow = Color(0xFFE6F7F2);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final top = size.height - w; // مساحة الأنتين
    final stroke = Paint()
      ..color = bodyDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.03
      ..strokeCap = StrokeCap.round;

    // الأنتين
    canvas.drawLine(Offset(w / 2, top + w * 0.06), Offset(w / 2, top - w * 0.04), stroke);
    canvas.drawCircle(Offset(w / 2, top - w * 0.05), w * 0.045, Paint()..color = Calm.peach);

    // الآذان
    final ear = Paint()..color = bodyDark;
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, top + w * 0.38, w * 0.08, w * 0.24), Radius.circular(w * 0.04)), ear);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.92, top + w * 0.38, w * 0.08, w * 0.24), Radius.circular(w * 0.04)),
        ear);

    // الرأس
    final head = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.06, top + w * 0.06, w * 0.88, w * 0.88), Radius.circular(w * 0.26));
    canvas.drawRRect(head, Paint()..color = body);
    canvas.drawRRect(head, stroke);

    // شاشة الوجه
    final scr = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, top + w * 0.2, w * 0.68, w * 0.6), Radius.circular(w * 0.18));
    canvas.drawRRect(scr, Paint()..color = screen);

    final eyePaint = Paint()..color = glow;
    final line = Paint()
      ..color = glow
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round;

    final ly = top + w * 0.42;
    final lx = w * 0.36;
    final rx = w * 0.64;
    final er = w * 0.065;

    // العيون
    void eye(double x) {
      switch (mood) {
        case Mood.calm:
          final p = Path()
            ..moveTo(x - er, ly)
            ..quadraticBezierTo(x, ly + er * 0.9, x + er, ly);
          canvas.drawPath(p, line);
        case Mood.scared:
          canvas.drawOval(Rect.fromCenter(center: Offset(x, ly), width: er * 2.3, height: er * 2.6 * blink), eyePaint);
          canvas.drawCircle(Offset(x, ly + er * 0.2), er * 0.45 * blink, Paint()..color = screen);
        case Mood.happy:
          canvas.drawOval(Rect.fromCenter(center: Offset(x, ly), width: er * 2, height: er * 2.2 * blink), eyePaint);
          canvas.drawCircle(Offset(x + er * 0.35, ly - er * 0.4 * blink), er * 0.3, Paint()..color = screen);
        default:
          canvas.drawOval(Rect.fromCenter(center: Offset(x, ly), width: er * 2, height: er * 2 * blink), eyePaint);
      }
    }

    eye(lx);
    eye(rx);

    // الحواجب
    final by = ly - er * 1.9;
    void brow(double x, bool left) {
      final dir = left ? 1.0 : -1.0;
      switch (mood) {
        case Mood.sad:
          canvas.drawLine(Offset(x - er * dir, by + er * 0.5), Offset(x + er * dir, by - er * 0.2), line);
        case Mood.angry:
          canvas.drawLine(Offset(x - er * dir, by - er * 0.3), Offset(x + er * dir, by + er * 0.6), line);
        case Mood.scared:
          final p = Path()
            ..moveTo(x - er, by - er * 0.1)
            ..quadraticBezierTo(x, by - er * 0.9, x + er, by - er * 0.1);
          canvas.drawPath(p, line);
        default:
          break;
      }
    }

    brow(lx, true);
    brow(rx, false);

    // الخدود
    final cheek = Paint()..color = Calm.rose.withValues(alpha: 0.55);
    if (mood == Mood.happy || mood == Mood.calm || mood == Mood.neutral) {
      canvas.drawCircle(Offset(w * 0.25, top + w * 0.62), w * 0.045, cheek);
      canvas.drawCircle(Offset(w * 0.75, top + w * 0.62), w * 0.045, cheek);
    }

    // الفم
    final my = top + w * 0.64;
    final mw = w * 0.14;
    if (mouthOpen > 0) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(w / 2, my), width: mw * 1.4, height: w * 0.02 + w * 0.09 * mouthOpen),
        eyePaint,
      );
      return;
    }
    switch (mood) {
      case Mood.happy:
        final p = Path()
          ..moveTo(w / 2 - mw, my - w * 0.02)
          ..quadraticBezierTo(w / 2, my + w * 0.09, w / 2 + mw, my - w * 0.02);
        canvas.drawPath(p, line);
      case Mood.calm:
      case Mood.neutral:
        final p = Path()
          ..moveTo(w / 2 - mw * 0.8, my)
          ..quadraticBezierTo(w / 2, my + w * 0.04, w / 2 + mw * 0.8, my);
        canvas.drawPath(p, line);
      case Mood.sad:
        final p = Path()
          ..moveTo(w / 2 - mw, my + w * 0.04)
          ..quadraticBezierTo(w / 2, my - w * 0.05, w / 2 + mw, my + w * 0.04);
        canvas.drawPath(p, line);
      case Mood.scared:
        canvas.drawOval(Rect.fromCenter(center: Offset(w / 2, my + w * 0.01), width: mw * 0.9, height: mw * 1.1), line);
      case Mood.angry:
        canvas.drawLine(Offset(w / 2 - mw, my + w * 0.02), Offset(w / 2 + mw, my + w * 0.02), line);
    }
  }

  @override
  bool shouldRepaint(BuddyPainter old) => old.mood != mood || old.mouthOpen != mouthOpen || old.blink != blink;
}
