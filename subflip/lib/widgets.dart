import 'package:material_ui/material_ui.dart';

import 'book.dart';
import 'design.dart';
import 'l10n.dart';
import 'phone.dart';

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

/// Un bouton rond de 44 points avec une icône : retour, réglages, crayon, corbeille.
class IconAction extends StatelessWidget {
  const IconAction(this.icon, {super.key, required this.label, required this.onTap, this.color, this.size = 23});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: label,
      onTap: onTap,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Icon(icon, size: size, color: color ?? D.ink),
      ),
    );
  }
}

class BackAction extends StatelessWidget {
  const BackAction({super.key, this.color, this.onTap});

  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconAction(
    Icons.arrow_back_rounded,
    label: MaterialLocalizations.of(context).backButtonTooltip,
    color: color,
    onTap: onTap ?? () => Navigator.of(context).maybePop(),
  );
}

/// Une page entière : la flèche de retour, un très grand titre, puis le contenu qui défile. [bottom] : le grand
/// bouton courbe, posé en bas.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    this.title,
    this.actions = const [],
    required this.children,
    this.bottom,
    this.bottomSpace,
  });

  final String? title;
  final List<Widget> actions;
  final List<Widget> children;
  final Widget? bottom;
  final double? bottomSpace;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Material(
      color: D.paper,
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: EdgeInsets.only(
                    top: media.padding.top + 52,
                    bottom: (bottomSpace ?? 28) + media.padding.bottom + media.viewInsets.bottom,
                  ),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    if (title != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(D.margin, 8, D.margin, 0),
                        child: Semantics(
                          header: true,
                          child: Text(title!, style: inter(33, bold, D.ink, spacing: -1.2, height: 1.12)),
                        ),
                      ),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
          // Ce qui défile s'efface sous la barre du haut.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: media.padding.top + 58,
            child: IgnorePointer(child: Fade(from: Alignment.bottomCenter, solid: 0.82)),
          ),
          Positioned(
            top: media.padding.top + 4,
            left: 10,
            right: 10,
            child: Row(children: [const BackAction(), const Spacer(), ...actions]),
          ),
          if (bottom != null) Positioned(left: 0, right: 0, bottom: 0, child: bottom!),
        ],
      ),
    );
  }
}

/// Un voile de la couleur du fond, transparent d'un côté et plein à partir de [solid].
class Fade extends StatelessWidget {
  const Fade({super.key, required this.from, this.solid = 0.7, this.color});

  final Alignment from;
  final double solid;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? D.paper;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: from,
          end: Alignment(0, -from.y),
          colors: [c.withValues(alpha: 0), c, c],
          stops: [0, 1 - solid, 1],
        ),
      ),
      child: const SizedBox.expand(),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.size = 17.5, this.trailing});

  final String text;
  final double size;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: D.margin),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, style: inter(size, semibold, D.ink, spacing: -size * 0.02)),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Une action en toutes lettres, avec son icône devant.
class TextAction extends StatelessWidget {
  const TextAction(this.text, {super.key, required this.onTap, this.icon, this.color, this.enabled = true});

  final String text;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? color;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      enabled: enabled,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 22, color: color ?? D.ink), const SizedBox(width: 14)],
            Expanded(child: Text(text, style: inter(16, medium, color ?? D.ink, spacing: -0.15))),
          ],
        ),
      ),
    );
  }
}

/// Le grand bouton plein d'un panneau.
class MainButton extends StatelessWidget {
  const MainButton(this.text, {super.key, required this.onTap, this.enabled = true, this.color});

  final String text;
  final VoidCallback onTap;
  final bool enabled;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      enabled: enabled,
      child: Container(
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color ?? D.ink, borderRadius: BorderRadius.circular(27)),
        child: Text(text, style: inter(16, semibold, D.paper)),
      ),
    );
  }
}

/// Un choix parmi quelques-uns : une pastille, pleine quand elle est choisie.
class Choice extends StatelessWidget {
  const Choice(this.text, {super.key, required this.selected, required this.onTap, this.leading});

  final String text;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: Pressable(
        onTap: () {
          tick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(color: selected ? D.ink : D.pill, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 8)],
              Flexible(child: Text(text, style: inter(14.5, medium, selected ? D.paper : D.pillText))),
            ],
          ),
        ),
      ),
    );
  }
}

/// L'interrupteur des vidéos : un rond vide, vert et coché quand il est allumé.
class RoundToggle extends StatelessWidget {
  const RoundToggle({super.key, required this.value, required this.onChanged, required this.label});

  final bool value;
  final ValueChanged<bool> onChanged;

  /// Ce que l'interrupteur allume, lu par VoiceOver.
  final String label;

  @override
  Widget build(BuildContext context) {
    void flip() {
      tick();
      onChanged(!value);
    }

    return Semantics(
      container: true,
      toggled: value,
      label: label,
      onTap: flip,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: flip,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value ? D.green : D.green.withValues(alpha: 0),
                border: Border.all(color: value ? D.green : D.grey, width: 1.6),
              ),
              child: AnimatedScale(
                scale: value ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                child: Icon(Icons.check_rounded, size: 18, color: D.onGreen),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ouvre un panneau qui monte du bas de l'écran, ou de la page de droite dans un livre ouvert.
Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: Book.pageOf(context),
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: D.sheet,
    barrierColor: D.barrier,
    elevation: 0,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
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

/// Le haut d'un panneau : la poignée, puis un grand titre.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: 36,
            height: 4.5,
            decoration: BoxDecoration(color: D.greyLight, borderRadius: BorderRadius.circular(3)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 18, D.margin, 0),
          child: Semantics(
            header: true,
            child: Text(title, style: inter(27, semibold, D.ink, spacing: -0.9, height: 1.12)),
          ),
        ),
      ],
    );
  }
}

/// Un trait fin entre deux lignes.
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    margin: EdgeInsets.symmetric(horizontal: indent),
    color: D.line,
  );
}

/// Une ligne « intitulé … valeur ».
class FactRow extends StatelessWidget {
  const FactRow(this.label, this.value, {super.key, this.faded = false});

  final String label;
  final String value;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: faded ? 0.35 : 1,
      duration: const Duration(milliseconds: 260),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: D.margin),
        child: Column(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 47),
              child: Row(
                children: [
                  Text(label, style: inter(15.5, regular, D.caption)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(value, textAlign: TextAlign.right, style: inter(15.5, medium, D.ink, spacing: -0.15)),
                  ),
                ],
              ),
            ),
            const Hairline(),
          ],
        ),
      ),
    );
  }
}

/// Une phrase dont certains mots se touchent : ils sont en noir, soulignés de points.
class Sentence extends StatelessWidget {
  const Sentence(this.parts, {super.key, this.size = 21});

  /// Le texte, et ce que fait un appui ; null pour les mots ordinaires.
  final List<(String, VoidCallback?)> parts;
  final double size;

  static final _stuck = RegExp(r'^[^\s\p{L}\p{N}]*\s*', unicode: true);

  @override
  Widget build(BuildContext context) {
    final plain = inter(size, medium, D.grey, spacing: -size * 0.024, height: 1.4);
    final pieces = <Widget>[];
    var skip = 0;
    for (final (i, (text, onTap)) in parts.indexed) {
      if (onTap == null) {
        for (final word in RegExp(r'\S+\s*').allMatches(text.substring(skip))) {
          pieces.add(Text(word[0]!.replaceAll(' ', '\u00A0'), style: plain));
        }
        skip = 0;
        continue;
      }
      // La ponctuation et l'espace qui suivent restent collés aux mots qu'on touche.
      final after = i + 1 < parts.length && parts[i + 1].$2 == null ? parts[i + 1].$1 : ' ';
      final stuck = _stuck.firstMatch(after)?[0] ?? '';
      skip = i + 1 < parts.length && parts[i + 1].$2 == null ? stuck.length : 0;
      pieces.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Pressable(
                onTap: () {
                  tick();
                  onTap();
                },
                child: CustomPaint(
                  painter: _DotsPainter(D.grey),
                  child: Text(text, style: plain.copyWith(color: D.ink)),
                ),
              ),
            ),
            if (stuck.isNotEmpty) Text(stuck.replaceAll(' ', '\u00A0'), style: plain),
          ],
        ),
      );
    }
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: pieces);
  }
}

/// Le soulignement en points des mots qu'on peut changer.
class _DotsPainter extends CustomPainter {
  _DotsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 1.0; x < size.width - 0.5; x += 3.6) {
      canvas.drawCircle(Offset(x, size.height - 2.4), 0.85, paint);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.color != color;
}

/// Un mot seul, souligné de points, qu'on touche pour le changer.
class DottedLink extends StatelessWidget {
  const DottedLink(this.text, {super.key, required this.onTap, this.size = 23, this.weight = semibold});

  final String text;
  final VoidCallback onTap;
  final double size;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: CustomPaint(
        painter: _DotsPainter(D.grey),
        child: Text(text, style: inter(size, weight, D.ink, spacing: -size * 0.025, height: 1.38)),
      ),
    );
  }
}

/// Un champ de plusieurs lignes, réglé comme du papier.
class LinedField extends StatelessWidget {
  const LinedField({super.key, required this.controller, required this.hint, this.lines = 6});

  final TextEditingController controller;
  final String hint;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final style = inter(16.5, regular, D.ink, height: 2);
    return CustomPaint(
      painter: _RulesPainter(D.line, 33 * MediaQuery.textScalerOf(context).scale(1)),
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines + 5,
        style: style,
        cursorColor: D.green,
        decoration: InputDecoration.collapsed(
          hintText: hint,
          hintMaxLines: 3,
          hintStyle: style.copyWith(color: D.grey),
        ),
      ),
    );
  }
}

class _RulesPainter extends CustomPainter {
  _RulesPainter(this.color, this.pitch);

  final Color color;
  final double pitch;

  @override
  void paint(Canvas canvas, Size size) {
    for (var y = pitch - 2; y <= size.height + 1; y += pitch) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_RulesPainter old) => old.color != color || old.pitch != pitch;
}

/// Le nom de l'app, avec son signe : trois pièces sur un fil.
class AppMark extends StatelessWidget {
  const AppMark({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            CustomPaint(size: const Size(26, 14), painter: _LogoPainter(D.green, D.ink)),
            const SizedBox(width: 7),
            Text(appName, style: inter(14, semibold, D.grey, spacing: -0.3)),
          ],
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.green, this.ink);

  final Color green;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round
        ..color = green,
    );
    canvas.drawCircle(Offset(size.width * 0.5, y), 6.4, Paint()..color = ink);
    canvas.drawCircle(Offset(size.width * 0.06, y), 2.3, Paint()..color = green);
    canvas.drawCircle(Offset(size.width * 0.94, y), 2.3, Paint()..color = green);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.green != green || old.ink != ink;
}
