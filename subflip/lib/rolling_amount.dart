import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Un montant dont les chiffres défilent quand il change : l'ancien chiffre part vers le haut, le nouveau
/// arrive par le bas, l'un après l'autre de gauche à droite.
class RollingAmount extends StatefulWidget {
  const RollingAmount({super.key, required this.text, required this.style, this.maxWidth = double.infinity});

  final String text;
  final TextStyle style;

  /// Au-delà de cette largeur le montant est réduit pour tenir sur une ligne.
  final double maxWidth;

  @override
  State<RollingAmount> createState() => _RollingAmountState();
}

// Mesuré sur la vidéo du concept : chaque chiffre met 0,35 s, les chiffres qui changent partent à
// 47 ms d'intervalle de gauche à droite, et le nouveau suit l'ancien comme sur un compteur.
const _stagger = 0.047;
const _each = 0.35;
const _ease = Cubic(0.40, 0, 0.55, 1);

/// La distance, en cadratins, entre l'ancien chiffre et le nouveau.
const _pitch = 1.143;

class _RollingAmountState extends State<RollingAmount> with SingleTickerProviderStateMixin {
  late final AnimationController _roll = AnimationController(vsync: this);
  late String _from = widget.text;
  late String _to = widget.text;

  @override
  void didUpdateWidget(RollingAmount old) {
    super.didUpdateWidget(old);
    if (widget.text == _to) return;
    _from = _to;
    _to = widget.text;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _from = _to;
      return;
    }
    final seconds = _seconds(_slots(_from.characters.toList(), _to.characters.toList()));
    _roll.duration = Duration(milliseconds: (seconds * 1000).round());
    _roll.forward(from: 0);
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final painter = _RollPainter(_from, _to, widget.style, _roll);
    final size = painter.measure();
    final scale = size.width > widget.maxWidth ? widget.maxWidth / size.width : 1.0;
    return Semantics(
      label: _to,
      excludeSemantics: true,
      child: SizedBox(
        width: size.width * scale,
        height: size.height,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: CustomPaint(size: size, painter: painter),
        ),
      ),
    );
  }
}

/// Une place dans le montant : le signe de l'ancien texte et celui du nouveau (l'un des deux peut manquer).
typedef _Slot = ({int? a, int? b, bool changes});

/// Met en regard les signes de deux montants. Ce qui précède le premier chiffre (un symbole de monnaie) se
/// lit de gauche à droite ; le reste s'aligne par la droite, pour que les centimes restent face aux centimes
/// quand le montant gagne ou perd un chiffre.
List<_Slot> _slots(List<String> a, List<String> b) {
  bool digit(String c) => c.length == 1 && c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39;
  var lead = 0;
  while (lead < a.length && lead < b.length && a[lead] == b[lead] && !digit(a[lead])) {
    lead++;
  }
  final slots = <_Slot>[for (var i = 0; i < lead; i++) (a: i, b: i, changes: false)];
  final restA = a.length - lead, restB = b.length - lead;
  final count = math.max(restA, restB);
  for (var k = 0; k < count; k++) {
    final ia = k - (count - restA), ib = k - (count - restB);
    final sa = ia >= 0 ? lead + ia : null, sb = ib >= 0 ? lead + ib : null;
    slots.add((a: sa, b: sb, changes: sa == null || sb == null || a[sa] != b[sb]));
  }
  return slots;
}

double _seconds(List<_Slot> slots) {
  final changing = slots.where((slot) => slot.changes).length;
  return _each + _stagger * math.max(0, changing - 1);
}

class _Glyphs {
  _Glyphs(String text, TextStyle style) {
    TextPainter layout(String t) {
      return TextPainter(
        text: TextSpan(text: t, style: style),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
    }

    // Le montant entier est mis en page une fois : chaque signe y trouve sa place exacte, puis est
    // dessiné seul pour pouvoir défiler sans les autres.
    final whole = layout(text);
    final line = whole.computeLineMetrics().firstOrNull;
    width = line?.width ?? 0;
    height = line?.height ?? 0;
    baseline = line?.baseline ?? 0;
    var offset = 0;
    for (final ch in text.characters) {
      final boxes = whole.getBoxesForSelection(TextSelection(baseOffset: offset, extentOffset: offset + ch.length));
      chars.add(ch);
      painters.add(layout(ch));
      left.add(boxes.isEmpty ? 0 : boxes.first.left);
      offset += ch.length;
    }
    whole.dispose();
  }

  final chars = <String>[];
  final painters = <TextPainter>[];
  final left = <double>[];
  double width = 0;
  double height = 0;
  double baseline = 0;
}

class _RollPainter extends CustomPainter {
  _RollPainter(String from, String to, this.style, this.roll)
    : a = _Glyphs(from, style),
      b = _Glyphs(to, style),
      super(repaint: roll);

  final TextStyle style;
  final Animation<double> roll;
  final _Glyphs a;
  final _Glyphs b;

  Size measure() => Size(math.max(a.width, b.width), math.max(a.height, b.height));

  @override
  void paint(Canvas canvas, Size size) {
    final slots = _slots(a.chars, b.chars);
    final rolling = roll.status == AnimationStatus.forward && slots.any((slot) => slot.changes);
    final bx = (size.width - b.width) / 2;
    if (!rolling) {
      for (var i = 0; i < b.chars.length; i++) {
        b.painters[i].paint(canvas, Offset(bx + b.left[i], 0));
      }
      return;
    }
    final t = roll.value * _seconds(slots);
    // La largeur passe de l'ancien montant au nouveau sur la durée : les signes qui restent glissent à leur place.
    final slide = Curves.easeInOut.transform(roll.value);
    final ax = (size.width - a.width) / 2;
    final em = style.fontSize ?? 40;
    final travel = em * _pitch;

    double place(_Slot slot) {
      final xa = slot.a != null ? ax + a.left[slot.a!] : bx + b.left[slot.b!];
      final xb = slot.b != null ? bx + b.left[slot.b!] : ax + a.left[slot.a!];
      return xa + (xb - xa) * slide;
    }

    for (final slot in slots) {
      if (!slot.changes) b.painters[slot.b!].paint(canvas, Offset(place(slot), 0));
    }

    // Les chiffres qui défilent passent derrière une fenêtre aux bords fondus, juste plus haute qu'un chiffre.
    final baseline = math.max(a.baseline, b.baseline);
    final window = Rect.fromLTRB(-em, baseline - 1.03 * em, size.width + em, baseline + 0.245 * em);
    canvas.save();
    canvas.clipRect(window);
    canvas.saveLayer(window, Paint());
    var order = 0;
    for (final slot in slots) {
      if (!slot.changes) continue;
      final u = ((t - order * _stagger) / _each).clamp(0.0, 1.0);
      order++;
      final moved = _ease.transform(u) * travel;
      final x = place(slot);
      if (slot.a != null) a.painters[slot.a!].paint(canvas, Offset(x, -moved));
      if (slot.b != null) b.painters[slot.b!].paint(canvas, Offset(x, travel - moved));
    }
    canvas.drawRect(
      window,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          Offset(0, baseline - 1.023 * em),
          Offset(0, baseline + 0.239 * em),
          const [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
          const [0, 0.168, 0.821, 1],
        ),
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RollPainter old) => true;
}
