import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'categories.dart';
import 'coin.dart';
import 'design.dart';
import 'icons.dart';
import 'l10n.dart';
import 'model.dart';
import 'phone.dart';
import 'store.dart';
import 'widgets.dart';

/// Les seize couleurs proposées pour une pièce.
const coinColors = [
  0xFFE50914, 0xFFE5484D, 0xFFF76B15, 0xFFF5B400, 0xFF7CB518, 0xFF16A34A, 0xFF12A594, 0xFF0EA5E9, //
  0xFF2563EB, 0xFF6D5BE8, 0xFFA13BC8, 0xFFE64595, 0xFF96694C, 0xFF64748B, 0xFF18181B, 0xFFFFFFFF,
];

/// Ouvre le choix de l'icône et de la couleur ; chaque choix est enregistré aussitôt.
Future<void> openLook(BuildContext context, AppStore store, Subscription sub, {ValueChanged<Subscription>? onChanged}) {
  return openFrom<void>(
    context,
    color: CoinLook.of(sub, store.catalog).disc,
    builder: (_) => LookPage(store: store, sub: sub, onChanged: onChanged ?? store.save),
  );
}

class LookPage extends StatefulWidget {
  const LookPage({super.key, required this.store, required this.sub, required this.onChanged});

  final AppStore store;
  final Subscription sub;
  final ValueChanged<Subscription> onChanged;

  @override
  State<LookPage> createState() => _LookPageState();
}

class _LookPageState extends State<LookPage> {
  late Subscription _sub = widget.sub;

  void _set(Subscription sub) {
    tick();
    setState(() => _sub = sub);
    widget.onChanged(sub);
  }

  void _color(int color) {
    if (color == _sub.color && _sub.icon != null) return;
    // Un logo garde ses couleurs : choisir une couleur passe à la lettre.
    _set(_sub.copyWith(color: color, icon: _sub.icon ?? letterIcon));
  }

  void _icon(String icon) {
    final fresh = _sub.icon == null;
    // La première icône prend la couleur de la marque.
    final brand = CoinLook.of(_sub, widget.store.catalog).brand;
    _set(_sub.copyWith(icon: icon, color: fresh ? brand.toARGB32() : null));
  }

  @override
  Widget build(BuildContext context) {
    final look = CoinLook.of(_sub, widget.store.catalog);
    final service = widget.store.catalog.byId(widget.sub.serviceId);
    return PageFrame(
      children: [
        const SizedBox(height: 14),
        Center(child: SpinningCoin(look, size: 142, spinFirst: false)),
        const SizedBox(height: 30),
        ColorThread(colors: coinColors, selected: _sub.icon == null ? null : _sub.color, onPick: _color),
        const SizedBox(height: 26),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin),
          child: Row(
            children: [
              if (service != null) ...[
                _Kind(
                  label: 'Logo',
                  selected: _sub.icon == null,
                  onTap: () => _set(_sub.copyWith(clearIcon: true)),
                  child: Coin(CoinLook.service(service), size: 50),
                ),
                const SizedBox(width: 26),
              ],
              _Kind(
                label: tr('Letter', 'Lettre'),
                selected: _sub.icon == letterIcon || (_sub.icon == null && service == null),
                onTap: () => _icon(letterIcon),
                child: Coin(
                  CoinLook.of(_sub.copyWith(icon: letterIcon, color: _markColor), widget.store.catalog),
                  size: 50,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SectionTitle(tr('Suggested', 'Suggestions')),
        _grid(suggestedIcons(Category.of(_sub))),
        for (final (title, icons) in iconGroups) ...[const SizedBox(height: 20), SectionTitle(title), _grid(icons)],
      ],
    );
  }

  int get _markColor => _sub.icon == null ? CoinLook.of(_sub, widget.store.catalog).brand.toARGB32() : _sub.color;

  Widget _grid(List<String> icons) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(D.margin - 9, 8, D.margin - 9, 0),
      child: Wrap(
        children: [
          for (final name in icons)
            Semantics(
              selected: name == _sub.icon,
              child: Pressable(
                label: name,
                onTap: () => _icon(name),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  width: 52,
                  height: 52,
                  margin: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: name == _sub.icon ? Color(_sub.color) : Color(_sub.color).withValues(alpha: 0),
                  ),
                  child: Icon(subIcons[name], size: 25, color: name == _sub.icon ? onColor(Color(_sub.color)) : D.ink),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Kind extends StatelessWidget {
  const _Kind({required this.label, required this.selected, required this.onTap, required this.child});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: Pressable(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: selected ? D.ink : D.ink.withValues(alpha: 0), width: 1.8),
              ),
              child: child,
            ),
            const SizedBox(height: 7),
            Text(label, style: inter(12.5, medium, selected ? D.ink : D.caption)),
          ],
        ),
      ),
    );
  }
}

/// Les couleurs enfilées sur un fil : on glisse le doigt dessus, celle qui est dessous grossit, ses voisines un
/// peu aussi.
class ColorThread extends StatefulWidget {
  const ColorThread({super.key, required this.colors, required this.selected, required this.onPick});

  final List<int> colors;
  final int? selected;
  final ValueChanged<int> onPick;

  @override
  State<ColorThread> createState() => _ColorThreadState();
}

class _ColorThreadState extends State<ColorThread> with SingleTickerProviderStateMixin {
  late final _at = AnimationController.unbounded(vsync: this, value: _place(widget.selected));

  /// Le rang de la couleur choisie, ou de sa plus proche voisine (celle d'une marque n'est pas dans la liste) ;
  /// hors du fil si aucune ne lui ressemble.
  double _place(int? selected) {
    if (selected == null) return -3;
    int gap(int a, int b) => [
      for (final s in const [16, 8, 0]) ((a >> s & 255) - (b >> s & 255)).abs(),
    ].reduce(math.max);
    var best = 0;
    for (var i = 1; i < widget.colors.length; i++) {
      if (gap(widget.colors[i], selected) < gap(widget.colors[best], selected)) best = i;
    }
    return gap(widget.colors[best], selected) < 48 ? best.toDouble() : -3;
  }

  @override
  void didUpdateWidget(ColorThread old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected) return;
    final i = _place(widget.selected);
    if (i >= 0 && _at.value < -1) _at.value = i;
    _at.animateTo(i, duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final n = widget.colors.length;
        void pick(double x) {
          final i = ((x - D.margin) / (box.maxWidth - 2 * D.margin) * n).floor().clamp(0, n - 1);
          if (widget.colors[i] != widget.selected) widget.onPick(widget.colors[i]);
        }

        return Semantics(
          container: true,
          label: tr('Colour', 'Couleur'),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => pick(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
            child: CustomPaint(size: Size(box.maxWidth, 48), painter: _ColorsPainter(widget.colors, _at)),
          ),
        );
      },
    );
  }
}

class _ColorsPainter extends CustomPainter {
  _ColorsPainter(this.colors, this.at) : super(repaint: at);

  final List<int> colors;
  final Animation<double> at;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final slot = (size.width - 2 * D.margin) / colors.length;
    canvas.drawLine(
      Offset(D.margin + slot / 2, y),
      Offset(size.width - D.margin - slot / 2, y),
      Paint()
        ..strokeWidth = 1.4
        ..color = D.thread,
    );
    for (var i = 0; i < colors.length; i++) {
      final near = math.max(0.0, 1 - (i - at.value).abs() / 2);
      final r = 5.8 + 8.2 * near * near;
      final c = Offset(D.margin + slot * (i + 0.5), y);
      final color = Color(colors[i]);
      canvas.drawCircle(c, r + 1.4, Paint()..color = D.paper);
      canvas.drawCircle(c, r, Paint()..color = color);
      final l = color.computeLuminance();
      if (l > 0.9 || l < 0.02) {
        canvas.drawCircle(
          c,
          r - 0.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = D.greyLight,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ColorsPainter old) => true;
}
