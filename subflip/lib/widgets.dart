import 'package:material_ui/material_ui.dart';

import 'design.dart';

/// Les petits pictogrammes de l'app, tracés à la main pour garder le même trait partout.
enum Glyph { plus, info, close, back, down, check, search, calendar, knife }

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, this.size = 22, this.color = D.icon, this.stroke = 1.8});

  final Glyph glyph;
  final double size;
  final Color color;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _GlyphPainter(glyph, color, stroke));
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color, this.stroke);

  final Glyph glyph;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    // Tracé dans une case de 22 points, mise à l'échelle de la taille demandée.
    canvas.scale(size.width / 22);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    Path line(List<double> p) {
      final path = Path()..moveTo(p[0], p[1]);
      for (var i = 2; i < p.length; i += 2) {
        path.lineTo(p[i], p[i + 1]);
      }
      return path;
    }

    switch (glyph) {
      case Glyph.plus:
        canvas.drawPath(line([11, 4, 11, 18]), pen);
        canvas.drawPath(line([4, 11, 18, 11]), pen);
      case Glyph.info:
        canvas.drawCircle(const Offset(11, 11), 9, pen..strokeWidth = stroke * 0.95);
        canvas.drawPath(line([11, 10.3, 11, 15.3]), pen..strokeWidth = stroke * 1.1);
        canvas.drawCircle(const Offset(11, 6.9), stroke * 0.7, Paint()..color = color);
      case Glyph.close:
        canvas.drawPath(line([6, 6, 16, 16]), pen);
        canvas.drawPath(line([16, 6, 6, 16]), pen);
      case Glyph.back:
        canvas.drawPath(line([13.5, 4, 7, 11, 13.5, 18]), pen);
      case Glyph.down:
        canvas.drawPath(line([6, 8.6, 11, 13.6, 16, 8.6]), pen);
      case Glyph.check:
        canvas.drawPath(line([4.5, 11.5, 9.2, 16, 17.5, 6.5]), pen);
      case Glyph.search:
        canvas.drawCircle(const Offset(9.6, 9.6), 5.8, pen);
        canvas.drawPath(line([14, 14, 18.2, 18.2]), pen);
      case Glyph.calendar:
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(3.5, 5, 15, 13.5), const Radius.circular(3)), pen);
        canvas.drawPath(line([3.5, 9.4, 18.5, 9.4]), pen);
        canvas.drawPath(line([7.5, 3, 7.5, 6.4]), pen);
        canvas.drawPath(line([14.5, 3, 14.5, 6.4]), pen);
      case Glyph.knife:
        // La lame vers le haut à gauche, le manche vers le bas à droite.
        canvas.drawPath(
          Path()
            ..moveTo(12.6, 12.6)
            ..lineTo(3.4, 3.4)
            ..cubicTo(2.6, 8.4, 5, 12.4, 9.6, 15.6)
            ..close(),
          pen,
        );
        canvas.drawPath(line([12.6, 14.6, 17.6, 19.4]), pen..strokeWidth = stroke * 1.9);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color || old.stroke != stroke;
}

/// Une zone qu'on touche : elle s'éclaircit sous le doigt.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.onTap, required this.child, this.label, this.enabled = true});

  final VoidCallback onTap;
  final Widget child;

  /// Le nom lu par VoiceOver et TalkBack quand le contenu ne se lit pas tout seul.
  final String? label;
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: widget.enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: widget.enabled ? () => setState(() => _down = false) : null,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedOpacity(
          opacity: !widget.enabled ? 0.35 : (_down ? 0.45 : 1),
          duration: Duration(milliseconds: _down ? 40 : 180),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Un bouton de la barre du haut : un pictogramme dans une zone de 44 points.
class BarButton extends StatelessWidget {
  const BarButton(this.glyph, {super.key, required this.label, required this.onTap, this.size = 22});

  final Glyph glyph;
  final String label;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: label,
      onTap: onTap,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(child: GlyphIcon(glyph, size: size)),
      ),
    );
  }
}

/// Le grand bouton noir.
class MainButton extends StatelessWidget {
  const MainButton(this.text, {super.key, required this.onTap, this.enabled = true, this.color = D.ink});

  final String text;
  final VoidCallback onTap;
  final bool enabled;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      enabled: enabled,
      child: Container(
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(26)),
        child: Text(text, style: inter(16, semibold, D.paper)),
      ),
    );
  }
}

/// Un choix parmi quelques-uns : une pastille, noire quand elle est choisie.
class Choice extends StatelessWidget {
  const Choice(this.text, {super.key, required this.selected, required this.onTap});

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: selected ? D.ink : D.pill, borderRadius: BorderRadius.circular(18)),
          child: Text(text, style: inter(14, medium, selected ? D.paper : D.pillText)),
        ),
      ),
    );
  }
}

/// Un interrupteur : noir quand il est allumé.
class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.value, required this.onChanged, required this.label});

  final bool value;
  final ValueChanged<bool> onChanged;

  /// Ce que l'interrupteur allume, lu par VoiceOver et TalkBack.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: label,
      onTap: () => onChanged(!value),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Padding(
          // La zone à toucher dépasse le dessin : 44 points de haut.
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: 48,
            height: 28,
            padding: const EdgeInsets.all(3),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(
              color: value ? D.ink : const Color(0xFFDCDCE1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                color: D.paper,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x26000000), blurRadius: 3, offset: Offset(0, 1))],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ouvre un panneau qui monte du bas de l'écran.
Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: D.paper,
    barrierColor: const Color(0x59000000),
    elevation: 0,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    clipBehavior: Clip.antiAlias,
    builder: (context) {
      final media = MediaQuery.of(context);
      return Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: (media.size.height - media.padding.top) * 0.94, maxWidth: 560),
          child: builder(context),
        ),
      );
    },
  );
}

/// L'en-tête d'un panneau : un titre centré, la croix pour fermer, et au besoin la flèche de retour.
class SheetHeader extends StatelessWidget {
  const SheetHeader(this.title, {super.key, this.onBack});

  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Semantics(
            header: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 60),
              child: Text(title, style: inter(17, semibold, D.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          if (onBack != null)
            Positioned(
              left: 10,
              child: BarButton(Glyph.back, label: MaterialLocalizations.of(context).backButtonTooltip, onTap: onBack!),
            ),
          Positioned(
            right: 12,
            child: Pressable(
              label: MaterialLocalizations.of(context).closeButtonLabel,
              onTap: () => Navigator.of(context).maybePop(),
              child: Container(
                width: 32,
                height: 32,
                margin: const EdgeInsets.all(6),
                decoration: const BoxDecoration(color: D.pill, shape: BoxShape.circle),
                child: const Center(child: GlyphIcon(Glyph.close, size: 16, color: D.pillText, stroke: 2.4)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Un trait fin entre deux lignes.
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      margin: EdgeInsets.only(left: indent),
      color: D.line,
    );
  }
}
