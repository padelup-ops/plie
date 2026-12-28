import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'arc.dart';
import 'coin.dart';
import 'design.dart';
import 'l10n.dart';
import 'phone.dart';
import 'store.dart';
import 'widgets.dart';

/// L'adresse d'assistance, la même que sur le site.
const _support = 'hfreecsapple@gmail.com';

enum FeedbackKind {
  bug(Icons.bug_report_outlined),
  feature(Icons.lightbulb_outline_rounded),
  improvement(Icons.keyboard_double_arrow_up_rounded),
  other(Icons.chat_bubble_outline_rounded);

  const FeedbackKind(this.icon);

  final IconData icon;

  String get label => switch (this) {
    bug => tr('Bug', 'Problème'),
    feature => tr('New feature', 'Nouveauté'),
    improvement => tr('Improvement', 'Mieux faire'),
    other => tr('Other', 'Autre'),
  };

  String get title => switch (this) {
    bug => tr('Report a bug', 'Signaler un problème'),
    feature => tr('Ask for a feature', 'Demander une nouveauté'),
    improvement => tr('Improve something', 'Améliorer quelque chose'),
    other => tr('Write a message', 'Écrire un message'),
  };

  String get hint => switch (this) {
    bug => tr('What did you do, and what went wrong?', 'Que faisiez-vous, et que s’est-il passé ?'),
    feature => tr('What should $appName be able to do?', 'Que devrait savoir faire $appName ?'),
    improvement => tr('What would you change, and why?', 'Que changeriez-vous, et pourquoi ?'),
    other => tr('What is on your mind?', 'Qu’avez-vous en tête ?'),
  };
}

Future<void> openFeedback(BuildContext context, AppStore store, FeedbackKind kind) {
  tick();
  return openFrom<void>(
    context,
    color: D.paper,
    builder: (_) => FeedbackPage(store: store, kind: kind),
  );
}

/// Les quatre sortes de messages, en jetons ; celui qu'on choisit se retourne du côté vert.
class FeedbackKinds extends StatelessWidget {
  const FeedbackKinds({super.key, required this.selected, required this.onPick});

  final FeedbackKind? selected;
  final ValueChanged<FeedbackKind> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: D.margin - 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final kind in FeedbackKind.values)
            Expanded(
              child: Semantics(
                selected: kind == selected,
                child: Pressable(
                  onTap: () => onPick(kind),
                  child: Column(
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: kind == selected ? 1 : 0),
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeInOut,
                        builder: (context, t, _) =>
                            CustomPaint(size: const Size.square(58), painter: _TokenPainter(kind.icon, t)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        kind.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: inter(12.5, medium, kind == selected ? D.ink : D.caption),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TokenPainter extends CustomPainter {
  _TokenPainter(this.icon, this.t);

  final IconData icon;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final on = t > 0.5;
    canvas.translate(r, r);
    canvas.scale(math.max(0.04, math.cos(t * math.pi).abs()), 1);
    canvas.drawCircle(Offset.zero, r, Paint()..color = on ? D.green : D.pill);
    canvas.drawCircle(
      Offset.zero,
      r - 3.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = on ? D.onGreen.withValues(alpha: 0.35) : D.greyLight,
    );
    paintIcon(canvas, icon, Offset.zero, 25, on ? D.onGreen : D.ink);
  }

  @override
  bool shouldRepaint(_TokenPainter old) => true;
}

/// Un message à l'équipe de l'app : il part de l'app de courriel du téléphone, où l'on peut encore le changer.
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key, required this.store, required this.kind});

  final AppStore store;
  final FeedbackKind kind;

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _text = TextEditingController();
  late FeedbackKind _kind = widget.kind;
  String _phone = appName;
  bool _sent = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    aboutPhone().then((about) {
      if (mounted && about != null) setState(() => _phone = '$appName $about');
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _facts => [
    _phone,
    tr(
      'Language ${widget.store.locale.toLanguageTag()}, totals in ${widget.store.currency}',
      'Langue ${widget.store.locale.toLanguageTag()}, totaux en ${widget.store.currency}',
    ),
  ].join('\n');

  Future<void> _open() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final body = '${_text.text.trim()}\n\n--\n$_facts';
    final done = await openLink(
      'mailto:$_support?subject=${Uri.encodeComponent('$appName: ${_kind.label}')}&body=${Uri.encodeComponent(body)}',
    );
    if (!mounted) return;
    if (done) thud();
    setState(() {
      _sent = done;
      _failed = !done;
    });
  }

  Future<void> _copy() async {
    await Clipboard.setData(const ClipboardData(text: _support));
    tick();
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) return _thanks();
    return PageFrame(
      title: _kind.title,
      bottomSpace: ArcButton.heightOf(context) + 20,
      bottom: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : ArcButton(
              tr('Open in email', 'Ouvrir le courriel'),
              icon: Icons.mail_outline_rounded,
              enabled: _text.text.trim().isNotEmpty,
              onTap: _open,
            ),
      children: [
        const SizedBox(height: 18),
        FeedbackKinds(
          selected: _kind,
          onPick: (kind) {
            tick();
            setState(() => _kind = kind);
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 24, D.margin, 0),
          child: LinedField(controller: _text, lines: 5, hint: _kind.hint),
        ),
        if (_failed)
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 14, D.margin, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    tr(
                      'This device has no email app set up. You can write to $_support from anywhere.',
                      'Aucune app de courriel n’est prête sur cet appareil. Vous pouvez écrire à $_support d’ailleurs.',
                    ),
                    style: inter(14.5, regular, D.red, height: 1.4),
                  ),
                ),
                TextAction(tr('Copy the address', 'Copier l’adresse'), icon: Icons.copy_rounded, onTap: _copy),
              ],
            ),
          ),
        Container(
          margin: const EdgeInsets.fromLTRB(D.margin, 26, D.margin, 0),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: D.pill, borderRadius: BorderRadius.circular(14)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Goes with your message', 'Joint à votre message'), style: inter(14, semibold, D.ink)),
              const SizedBox(height: 8),
              Text(_facts, style: inter(13.5, regular, D.caption, height: 1.6)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 14, D.margin, 0),
          child: Text(
            tr(
              'You can read and change all of it in your email app before you send it.',
              'Vous pourrez tout relire et tout changer dans votre app de courriel avant l’envoi.',
            ),
            style: inter(14, regular, D.caption, height: 1.4),
          ),
        ),
      ],
    );
  }

  Widget _thanks() {
    return PageFrame(
      bottomSpace: ArcButton.heightOf(context) + 20,
      bottom: ArcButton(tr('Done', 'Terminé'), onTap: () => Navigator.of(context).pop()),
      children: [
        SizedBox(height: MediaQuery.sizeOf(context).height * 0.14),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1500),
          builder: (context, t, _) => CustomPaint(size: const Size(double.infinity, 210), painter: _LetterPainter(t)),
        ),
        const SizedBox(height: 18),
        Text(tr('Thank you', 'Merci'), textAlign: TextAlign.center, style: inter(31, bold, D.ink, spacing: -1.1)),
        Padding(
          padding: const EdgeInsets.fromLTRB(44, 8, 44, 10),
          child: Text(
            tr(
              'Your message goes out when you press send in your email app. Replies come to your inbox.',
              'Votre message part quand vous appuyez sur envoyer dans votre app de courriel. La réponse arrivera là aussi.',
            ),
            textAlign: TextAlign.center,
            style: inter(15.5, regular, D.caption, height: 1.4),
          ),
        ),
        Center(
          child: DottedLink(tr('Open it again', 'Le rouvrir'), size: 16, weight: medium, onTap: _open),
        ),
      ],
    );
  }
}

/// L'enveloppe : elle se ferme, son sceau se pose, et le fil vert s'y enroule.
class _LetterPainter extends CustomPainter {
  _LetterPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    double part(double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);
    final mid = size.center(Offset.zero);
    final up = Curves.easeOutBack.transform(part(0, 0.35));
    final box = Rect.fromCenter(center: mid + Offset(0, 60 * (1 - up)), width: 248, height: 158);
    final alpha = part(0, 0.2);
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(18));
    canvas.drawRRect(shape, Paint()..color = D.pill.withValues(alpha: alpha));
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = D.greyLight.withValues(alpha: alpha);
    canvas.drawRRect(shape, edge);
    final c = Offset(box.center.dx, box.center.dy + 6);
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawLine(box.bottomLeft, c, edge);
    canvas.drawLine(box.bottomRight, c, edge);
    canvas.drawPath(
      Path()
        ..moveTo(box.left, box.top)
        ..lineTo(c.dx, c.dy)
        ..lineTo(box.right, box.top),
      edge,
    );
    canvas.restore();
    final wind = Curves.easeInOut.transform(part(0.5, 1));
    if (wind > 0) {
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = D.green;
      const r = 33.0;
      final into = (wind / 0.4).clamp(0.0, 1.0), turn = ((wind - 0.4) / 0.35).clamp(0.0, 1.0);
      final out = ((wind - 0.75) / 0.25).clamp(0.0, 1.0);
      canvas.drawLine(Offset(0, c.dy + r), Offset(c.dx * into, c.dy + r), pen);
      if (turn > 0) canvas.drawArc(Rect.fromCircle(center: c, radius: r), math.pi / 2, -2 * math.pi * turn, false, pen);
      if (out > 0) canvas.drawLine(Offset(c.dx, c.dy + r), Offset(c.dx + (size.width - c.dx) * out, c.dy + r), pen);
    }
    final seal = Curves.easeOutBack.transform(part(0.3, 0.55));
    if (seal > 0) {
      canvas.drawCircle(c, 27 * seal, Paint()..color = D.green);
      paintIcon(canvas, Icons.check_rounded, c, 28 * seal, D.onGreen);
    }
  }

  @override
  bool shouldRepaint(_LetterPainter old) => old.t != t;
}
