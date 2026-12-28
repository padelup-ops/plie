import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Le changement d'habit de l'app : une photo de l'écran d'avant reste par-dessus, et un rond qui part du choix
/// touché la perce jusqu'à découvrir tout le nouvel écran.
class ThemeWipe extends StatefulWidget {
  const ThemeWipe({super.key, required this.child});

  final Widget child;

  /// Fait le changement [apply] sous la photo. Sans photo possible, il se fait d'un coup.
  static void change(BuildContext context, Offset? from, VoidCallback apply) {
    final wipe = context.findAncestorStateOfType<_ThemeWipeState>();
    wipe == null || from == null ? apply() : wipe._run(from, apply);
  }

  @override
  State<ThemeWipe> createState() => _ThemeWipeState();
}

class _ThemeWipeState extends State<ThemeWipe> with SingleTickerProviderStateMixin {
  final _screen = GlobalKey();
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  ui.Image? _before;
  Offset _from = Offset.zero;

  void _run(Offset from, VoidCallback apply) {
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      try {
        final screen = _screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        _before?.dispose();
        _before = screen.toImageSync(pixelRatio: math.min(2, MediaQuery.devicePixelRatioOf(context)));
        _from = from;
      } catch (_) {
        _before = null;
      }
    }
    apply();
    if (_before == null) return;
    setState(() {});
    _open.forward(from: 0).whenCompleteOrCancel(() {
      if (!mounted || _open.isAnimating) return;
      setState(() {
        _before?.dispose();
        _before = null;
      });
    });
  }

  @override
  void dispose() {
    _open.dispose();
    _before?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final before = _before;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(key: _screen, child: widget.child),
        if (before != null) IgnorePointer(child: CustomPaint(painter: _WipePainter(before, _from, _open))),
      ],
    );
  }
}

class _WipePainter extends CustomPainter {
  _WipePainter(this.before, this.from, this.open) : super(repaint: open);

  final ui.Image before;
  final Offset from;
  final Animation<double> open;

  @override
  void paint(Canvas canvas, Size size) {
    final far = [
      for (final corner in [Offset.zero, Offset(size.width, 0), Offset(0, size.height), size.bottomRight(Offset.zero)])
        (corner - from).distance,
    ].reduce(math.max);
    final hole = Rect.fromCircle(center: from, radius: far * Curves.easeInOutCubic.transform(open.value));
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(hole),
    );
    canvas.drawImageRect(
      before,
      Offset.zero & Size(before.width.toDouble(), before.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_WipePainter old) => old.before != before || old.from != from;
}
