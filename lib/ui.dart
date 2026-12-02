import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'i18n.dart';

// ------------------------------------------------------------------ colors
class Grad {
  static const main = LinearGradient(
      colors: [Color(0xFF6C5CE7), Color(0xFF3FA9F5)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const warm = LinearGradient(
      colors: [Color(0xFFFF5F9E), Color(0xFFFF9F59)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const fresh = LinearGradient(
      colors: [Color(0xFF10B9A0), Color(0xFF38D1E0)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const night = LinearGradient(
      colors: [Color(0xFF241E5C), Color(0xFF5B3FD6)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const gold = LinearGradient(
      colors: [Color(0xFFF59E0B), Color(0xFFF97316)], begin: Alignment.topLeft, end: Alignment.bottomRight);
}

const subjectColors = [
  Color(0xFF7C6CF0),
  Color(0xFF14B8A6),
  Color(0xFFF97316),
  Color(0xFFEC4899),
  Color(0xFF3B82F6),
  Color(0xFF22C55E),
  Color(0xFFEAB308),
  Color(0xFF8B5CF6),
];

Color subjectColor(int i) => subjectColors[i % subjectColors.length];

LinearGradient gradOf(Color c) => LinearGradient(
    colors: [c, Color.lerp(c, const Color(0xFF3FA9F5), 0.45)!],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight);

const okColor = Color(0xFF16A34A);
const badColor = Color(0xFFDC2626);
const warnColor = Color(0xFFD97706);

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF6C5CE7), brightness: b).copyWith(
    surface: dark ? const Color(0xFF161A2E) : Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    fontFamily: 'Tajawal',
    scaffoldBackgroundColor: dark ? const Color(0xFF0D1020) : const Color(0xFFF4F5FB),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: scheme.onSurface,
      titleTextStyle: TextStyle(
          fontFamily: 'Tajawal', fontSize: 20, fontWeight: FontWeight.w700, color: scheme.onSurface),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1F2440) : const Color(0xFFF0F1F8),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF131729) : Colors.white,
      indicatorColor: scheme.primary.withValues(alpha: 0.16),
      elevation: 0,
      height: 68,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
    }),
    dividerColor: dark ? const Color(0xFF2A3050) : const Color(0xFFE6E8F2),
  );
}

extension Ctx on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get sub => dark ? const Color(0xFF9AA1C4) : const Color(0xFF6B708A);
  Color get card => dark ? const Color(0xFF181D33) : Colors.white;
  Color get soft => dark ? const Color(0xFF222844) : const Color(0xFFF0F1F8);
}

// ------------------------------------------------------------------ building blocks
class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Gradient? gradient;
  final double radius;
  final EdgeInsetsGeometry margin;

  const SoftCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(16),
      this.onTap,
      this.color,
      this.gradient,
      this.radius = 22,
      this.margin = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: gradient == null ? (color ?? context.card) : null,
          gradient: gradient,
          borderRadius: r,
          border: context.dark && gradient == null ? Border.all(color: const Color(0xFF262C4B)) : null,
          boxShadow: context.dark
              ? null
              : [
                  BoxShadow(
                      color: (gradient != null ? const Color(0xFF6C5CE7) : const Color(0xFF1D2035))
                          .withValues(alpha: gradient != null ? 0.25 : 0.06),
                      blurRadius: 24,
                      offset: const Offset(0, 8)),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: r,
          child: InkWell(
            borderRadius: r,
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

class GradButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final Gradient gradient;
  final double height;
  final bool expand;

  const GradButton(
      {super.key,
      required this.label,
      this.icon,
      this.onTap,
      this.gradient = Grad.main,
      this.height = 54,
      this.expand = true});

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, color: Colors.white, size: 20), const SizedBox(width: 8)],
        Flexible(
          child: Text(label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15.5)),
        ),
      ],
    );
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: onTap == null ? 0.5 : 1,
      child: SoftCard(
        gradient: gradient,
        radius: height / 2,
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: (height - 22) / 2),
        onTap: onTap,
        child: child,
      ),
    );
  }
}

class TonalButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color? color;

  const TonalButton({super.key, required this.label, this.icon, this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return Material(
      color: c.withValues(alpha: context.dark ? 0.18 : 0.10),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, color: c, size: 19), const SizedBox(width: 6)],
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Widget? trailing;
  final Color? color;

  const SectionTitle(this.title, {super.key, this.icon, this.trailing, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Row(children: [
        if (icon != null) ...[
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
                color: (color ?? context.cs.primary).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 18, color: color ?? context.cs.primary),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

class Tag extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  final bool solid;

  const Tag(this.text, {super.key, required this.color, this.icon, this.solid = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: solid ? color : color.withValues(alpha: context.dark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: solid ? Colors.white : color), const SizedBox(width: 4)],
        Text(text,
            style: TextStyle(color: solid ? Colors.white : color, fontSize: 12.5, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class Ring extends StatelessWidget {
  final double value; // 0..1
  final double size;
  final double stroke;
  final Color color;
  final Color track;
  final Widget? child;

  const Ring(
      {super.key,
      required this.value,
      this.size = 100,
      this.stroke = 10,
      this.color = Colors.white,
      this.track = const Color(0x40FFFFFF),
      this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (c, v, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(v, stroke, color, track),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double v;
  final double stroke;
  final Color color;
  final Color track;
  _RingPainter(this.v, this.stroke, this.color, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    if (v > 0) canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.v != v || old.color != color;
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const EmptyState({super.key, required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: context.cs.primary.withValues(alpha: 0.10), shape: BoxShape.circle),
          child: Icon(icon, size: 44, color: context.cs.primary),
        ),
        const SizedBox(height: 16),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.sub, fontSize: 15, height: 1.5)),
        if (action != null) ...[const SizedBox(height: 18), action!],
      ]),
    );
  }
}

class ChoiceWrap<T> extends StatelessWidget {
  final List<(T, String)> options;
  final Set<T> selected;
  final ValueChanged<T> onTap;

  const ChoiceWrap({super.key, required this.options, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in options)
        GestureDetector(
          onTap: () => onTap(o.$1),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              gradient: selected.contains(o.$1) ? Grad.main : null,
              color: selected.contains(o.$1) ? null : context.soft,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(o.$2,
                style: TextStyle(
                    color: selected.contains(o.$1) ? Colors.white : null,
                    fontWeight: selected.contains(o.$1) ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 14)),
          ),
        ),
    ]);
  }
}

class BulletList extends StatelessWidget {
  final List<String> items;
  final IconData icon;
  final Color color;

  const BulletList(this.items, {super.key, this.icon = Icons.circle, this.color = const Color(0xFF6C5CE7)});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (final it in items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: EdgeInsets.only(top: icon == Icons.circle ? 8 : 2),
              child: Icon(icon, size: icon == Icons.circle ? 7 : 18, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(child: SelectableText(it, style: const TextStyle(fontSize: 15, height: 1.55))),
          ]),
        ),
    ]);
  }
}

/// Entrance animation: fade + slide up, staggered by index.
class FadeIn extends StatelessWidget {
  final Widget child;
  final int index;
  const FadeIn({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + math.min(index, 8) * 60),
      curve: Curves.easeOutCubic,
      builder: (c, v, ch) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: ch)),
      child: child,
    );
  }
}

class Bar extends StatelessWidget {
  final double value; // 0..1
  final Color color;
  final double height;
  const Bar({super.key, required this.value, required this.color, this.height = 8});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Stack(children: [
        Container(height: height, color: context.soft),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (c, v, _) => FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: v,
            child: Container(height: height, decoration: BoxDecoration(gradient: gradOf(color))),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ dialogs & feedback
void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontFamily: 'Tajawal')),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ));
}

Future<bool> confirm(BuildContext context, String title, String msg, {String? yes, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(title),
      content: Text(msg),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('cancel'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: badColor) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(yes ?? tr('ok')),
        ),
      ],
    ),
  );
  return r == true;
}

Future<void> showMessage(BuildContext context, String title, String msg) {
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(title),
      content: SingleChildScrollView(child: Text(msg)),
      actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(tr('ok')))],
    ),
  );
}

Future<T?> sheet<T>(BuildContext context, Widget Function(BuildContext, StateSetter) builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (c) => StatefulBuilder(
      builder: (c2, set) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c2).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: builder(c2, set),
        ),
      ),
    ),
  );
}

/// Runs an async job behind a modern progress dialog. Returns null on error (after showing it).
Future<T?> runBusy<T>(BuildContext context, String message, Future<T> Function(ValueNotifier<String> step) job) async {
  final step = ValueNotifier<String>(message);
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) => PopScope(
      canPop: false,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 30, 24, 26),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const _Pulse(),
            const SizedBox(height: 22),
            ValueListenableBuilder<String>(
              valueListenable: step,
              builder: (c, v, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: Text(v,
                    key: ValueKey(v),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, height: 1.5)),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
  try {
    final r = await job(step);
    nav.pop();
    return r;
  } catch (e) {
    nav.pop();
    if (context.mounted) await showMessage(context, tr('error'), '$e');
    return null;
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      height: 64,
      child: Stack(alignment: Alignment.center, children: [
        AnimatedBuilder(
          animation: c,
          builder: (ctx, _) => Transform.rotate(
            angle: c.value * math.pi * 2,
            child: Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(colors: [Color(0x006C5CE7), Color(0xFF6C5CE7), Color(0xFF3FA9F5), Color(0xFFFF5F9E)]),
              ),
            ),
          ),
        ),
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(shape: BoxShape.circle, color: context.card),
          child: Padding(padding: const EdgeInsets.all(8), child: Image.asset('assets/candle.png')),
        ),
      ]),
    );
  }
}

String fmtTime(int sec) {
  final s = sec < 0 ? 0 : sec;
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}
