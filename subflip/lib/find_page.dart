import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'add_page.dart';
import 'amount.dart';
import 'arc.dart';
import 'coin.dart';
import 'design.dart';
import 'finder.dart';
import 'l10n.dart';
import 'model.dart';
import 'phone.dart';
import 'pickers.dart';
import 'pile.dart';
import 'pro_sheet.dart';
import 'store.dart';
import 'widgets.dart';

Future<void> openFind(BuildContext context, AppStore store) {
  tick();
  return openFrom<void>(
    context,
    color: D.paper,
    builder: (_) => FindPage(store: store),
  );
}

/// Trouver ce qu'on paie déjà : on colle le texte d'un relevé ou de reçus, l'app y reconnaît les services sur le
/// téléphone même, puis on passe en revue ce qu'elle a trouvé.
///
/// Un iPhone ne laisse aucune app lire les messages ni les notifications des autres : c'est donc la personne qui
/// apporte le texte.
class FindPage extends StatefulWidget {
  const FindPage({super.key, required this.store});

  final AppStore store;

  @override
  State<FindPage> createState() => _FindPageState();
}

class _FindPageState extends State<FindPage> with SingleTickerProviderStateMixin {
  AppStore get store => widget.store;
  final _text = TextEditingController();
  late final _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  List<Found>? _found;
  int _lines = 0;
  bool _empty = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() => _empty = false));
  }

  @override
  void dispose() {
    _text.dispose();
    _scan.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      setState(() => _empty = true);
      return;
    }
    _text.text = text;
    _look();
  }

  Future<void> _look() async {
    if (_text.text.trim().isEmpty) return _paste();
    FocusManager.instance.primaryFocus?.unfocus();
    final owned = {for (final s in store.history) s.serviceId};
    final monthFirst = const {'US', 'CA', 'PH'}.contains(store.locale.countryCode) && !L.fr;
    setState(() {
      _lines = _text.text.trim().split('\n').length;
      _found = [
        for (final f in findSubscriptions(_text.text, store.catalog, store.today, monthFirst: monthFirst))
          if (!owned.contains(f.service.id)) f,
      ];
    });
    await _scan.forward(from: 0).orCancel.catchError((_) {});
    if (mounted) thud();
  }

  void _again() => setState(() {
    _found = null;
    _text.clear();
  });

  @override
  Widget build(BuildContext context) {
    final found = _found;
    if (found == null) return _ask();
    return AnimatedBuilder(animation: _scan, builder: (context, _) => _result(found));
  }

  Widget _ask() {
    return PageFrame(
      title: tr('Find what you already pay for', 'Trouver ce que vous payez déjà'),
      bottomSpace: ArcButton.heightOf(context) + 20,
      bottom: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : ArcButton(
              _text.text.trim().isEmpty
                  ? tr('Paste a statement', 'Coller un relevé')
                  : tr('Look for subscriptions', 'Chercher les abonnements'),
              onTap: _look,
            ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 12, D.margin, 0),
          child: Text(
            tr(
              'Copy the lines of a bank statement or your receipts, and paste them here. $appName spots the services it '
                  'knows, with their price and dates.',
              'Copiez les lignes d’un relevé bancaire ou vos reçus, et collez-les ici. $appName y repère les services '
                  'qu’il connaît, avec leur prix et leurs dates.',
            ),
            style: inter(16, regular, D.caption, height: 1.42, spacing: -0.1),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 22, D.margin, 0),
          child: LinedField(
            controller: _text,
            lines: 7,
            hint: tr(
              'Jan 12  NETFLIX.COM  17.99\nJan 8  SPOTIFY  12.99',
              '12 janv.  NETFLIX.COM  17,99\n8 janv.  SPOTIFY  12,14',
            ),
          ),
        ),
        if (_empty)
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 12, D.margin, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(
                tr(
                  'There is no text to paste yet. Copy it first.',
                  'Il n’y a pas encore de texte à coller. Copiez-le d’abord.',
                ),
                style: inter(14.5, medium, D.red),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 16, D.margin, 0),
          child: Text(
            tr(
              'Read on this device, sent nowhere, and forgotten afterwards. Nothing is added until you approve it.',
              'Lu sur cet appareil, envoyé nulle part, puis oublié. Rien n’est ajouté sans votre accord.',
            ),
            style: inter(14, regular, D.caption, height: 1.4),
          ),
        ),
      ],
    );
  }

  Widget _result(List<Found> found) {
    final done = _scan.isCompleted;
    final names = found.take(3).map((f) => f.service.name).join(', ');
    return PageFrame(
      bottomSpace: ArcButton.heightOf(context) + 20,
      bottom: !done
          ? null
          : found.isEmpty
          ? ArcButton(tr('Try another text', 'Essayer un autre texte'), onTap: _again)
          : ArcButton(
              found.length == 1
                  ? tr('Look at it', 'Voir')
                  : tr('Go through all ${found.length}', 'Passer les ${found.length} en revue'),
              color: D.green,
              onTap: () => Navigator.of(context).pushReplacement(
                GrowRoute<void>(
                  color: D.paper,
                  builder: (_) => ReviewPage(store: store, found: found),
                ),
              ),
            ),
      children: [
        SizedBox(
          height: 250,
          child: CustomPaint(painter: _ScanPainter([for (final f in found) CoinLook.service(f.service)], _scan.value)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  !done
                      ? '${(_lines * _scan.value).ceil()}'
                      : found.isEmpty
                      ? tr('Nothing recognised', 'Rien de reconnu')
                      : tr(
                          'Found ${subscriptions(found.length)}',
                          '${subscriptions(found.length)} trouvé${found.length < 2 ? '' : 's'}',
                        ),
                  style: inter(31, bold, D.ink, spacing: -1.1, height: 1.12),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                !done
                    ? tr('lines read', 'lignes lues')
                    : found.isEmpty
                    ? tr(
                        'No service $appName knows was in this text, or you already have them all. You can still add them by hand.',
                        'Ce texte ne contient aucun service que $appName connaît, ou vous les avez déjà tous. Vous pouvez '
                            'toujours les ajouter à la main.',
                      )
                    : found.length <= 3
                    ? names
                    : tr('$names and ${found.length - 3} more', '$names et ${found.length - 3} autres'),
                style: inter(16, regular, D.caption, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Le relevé défile sous un fil vert, et chaque service reconnu en sort en pièce.
class _ScanPainter extends CustomPainter {
  _ScanPainter(this.looks, this.t);

  final List<CoinLook> looks;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    const y = 118.0;
    final left = D.margin, right = size.width - D.margin;
    final gone = ((t - 0.8) / 0.2).clamp(0.0, 1.0);
    if (gone < 1) {
      final random = math.Random(4);
      for (var i = 0; i < 26; i++) {
        final w = 0.35 + random.nextDouble() * 0.6;
        final ly = 250 + i * 34.0 - t * 1050;
        if (ly < -10 || ly > size.height) continue;
        final near = math.max(0.0, 1 - (ly - y).abs() / 90) * (1 - gone);
        final color = Color.lerp(D.thread, D.caption, near)!.withValues(alpha: (0.25 + near * 0.75) * (1 - gone));
        final pen = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3
          ..color = color;
        canvas.drawLine(Offset(left + 26, ly), Offset(left + 26 + (right - left - 26) * w, ly), pen);
        canvas.drawLine(Offset(left + 26, ly + 9), Offset(left + 26 + (right - left - 26) * w * 0.6, ly + 9), pen);
        canvas.drawCircle(Offset(left + 7, ly + 4), 4.5, Paint()..color = color);
      }
    }
    canvas.drawLine(
      Offset(left, y),
      Offset(right, y),
      Paint()
        ..strokeWidth = 2
        ..color = D.green,
    );
    final n = looks.length;
    if (n == 0) return;
    final pitch = math.min(54.0, (right - left - 44) / math.max(1, n - 1));
    final start = (left + right) / 2 - pitch * (n - 1) / 2;
    for (var i = 0; i < n; i++) {
      final u = ((t - 0.12 - 0.62 * i / n) / 0.22).clamp(0.0, 1.0);
      if (u == 0) continue;
      final e = Curves.easeOutBack.transform(u);
      paintCoin(canvas, looks[i], Offset(start + i * pitch, y - 23 * e), 22 * math.min(1, e), turn: (1 - u) * -2.4);
    }
  }

  @override
  bool shouldRepaint(_ScanPainter old) => true;
}

/// Ce qui a été trouvé, un par un : la pièce roule sur son fil, à droite pour l'ajouter, à gauche pour le passer.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, required this.store, required this.found});

  final AppStore store;
  final List<Found> found;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> with SingleTickerProviderStateMixin {
  AppStore get store => widget.store;
  late final List<(Subscription, String)> _queue = [
    for (final f in widget.found) (f.toSubscription(store.newId()), f.line),
  ];
  int _at = 0;

  /// Ce qui a été fait, pour pouvoir revenir en arrière : l'identifiant ajouté, ou null si on l'a passé.
  final _done = <String?>[];

  /// La place de la pièce sur le fil : 0 au milieu, 1 au bord droit, -1 au bord gauche.
  late final _x = AnimationController.unbounded(vsync: this, value: -1.5);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _enter();
  }

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  void _enter() {
    _x.value = -1.5;
    _x.animateTo(0, duration: const Duration(milliseconds: 620), curve: Curves.easeOutBack);
  }

  Subscription get _sub => _queue[_at].$1;

  Future<bool> _room() async {
    if (store.canAdd) return true;
    await openPro(context, store);
    return store.canAdd;
  }

  Future<void> _decide(bool add) async {
    if (_busy) return;
    _busy = true;
    if (add && !await _room()) {
      _busy = false;
      if (mounted) _x.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      return;
    }
    tick();
    await _x.animateTo(add ? 1.6 : -1.6, duration: const Duration(milliseconds: 260), curve: Curves.easeIn);
    if (!mounted) return;
    if (add) store.save(_sub);
    setState(() {
      _done.add(add ? _sub.id : null);
      _at++;
    });
    _busy = false;
    if (_at < _queue.length) _enter();
  }

  void _undo() {
    tick();
    setState(() {
      final id = _done.removeLast();
      if (id != null) store.remove(id);
      _at--;
    });
    _enter();
  }

  Future<void> _all() async {
    while (_at < _queue.length) {
      if (!await _room() || !mounted) return;
      store.save(_sub);
      setState(() {
        _done.add(_sub.id);
        _at++;
      });
    }
    thud();
  }

  void _edit() => openFrom<void>(
    context,
    color: D.paper,
    builder: (_) => PricePage(
      store: store,
      draft: _sub,
      adding: false,
      onSave: (sub) => setState(() => _queue[_at] = (sub, _queue[_at].$2)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_at >= _queue.length) return _end();
    final sub = _sub;
    final left = _queue.length - _at;
    final media = MediaQuery.of(context);
    final count = sub.paymentsUntil(store.today).length;
    return Material(
      color: D.paper,
      child: Padding(
        padding: EdgeInsets.only(top: media.padding.top + 4, bottom: media.padding.bottom + 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  const BackAction(),
                  const Spacer(),
                  if (_done.isNotEmpty)
                    IconAction(Icons.undo_rounded, label: tr('Undo', 'Annuler'), size: 21, onTap: _undo),
                  Pressable(
                    onTap: _all,
                    child: Padding(
                      padding: const EdgeInsets.all(11),
                      child: Text(
                        left == 1 ? tr('Add it', 'L’ajouter') : tr('Add all $left', 'Ajouter les $left'),
                        style: inter(15.5, semibold, D.green),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(D.margin, 14, D.margin, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(sub.name, style: inter(33, bold, D.ink, spacing: -1.2)),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      BigAmount(cents: sub.cents, money: store.money, size: 46, maxWidth: media.size.width * 0.6),
                      Padding(
                        padding: const EdgeInsets.only(left: 9, bottom: 8),
                        child: Text(perCycle(sub.unit, sub.every), style: inter(18, medium, D.caption, spacing: -0.3)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr(
                      '${payments(count)} since ${dayMonthYear(sub.start)}',
                      '${payments(count)} depuis le ${dayMonthYear(sub.start)}',
                    ),
                    style: inter(15.5, regular, D.caption),
                  ),
                ],
              ),
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (d) => _x.value += d.delta.dx / (media.size.width / 2),
                onHorizontalDragEnd: (d) {
                  final v = (d.primaryVelocity ?? 0) / 1000;
                  final to = _x.value + v * 0.5;
                  if (to.abs() > 0.5) {
                    _decide(to > 0);
                  } else {
                    _x.animateTo(0, duration: const Duration(milliseconds: 380), curve: Curves.easeOutBack);
                  }
                },
                child: CustomPaint(
                  painter: _RollPainter([
                    for (var i = _at; i < _queue.length; i++) CoinLook.of(_queue[i].$1, store.catalog),
                  ], _x),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: D.margin - 8),
              child: AnimatedBuilder(
                animation: _x,
                builder: (context, _) {
                  final x = _x.value.clamp(-1.0, 1.0);
                  return Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _Word(
                            tr('Skip', 'Passer'),
                            D.caption,
                            1 + 0.3 * math.max(0, -x),
                            () => _decide(false),
                          ),
                        ),
                      ),
                      Pressable(
                        onTap: _edit,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(Icons.edit_outlined, size: 18, color: D.caption),
                              const SizedBox(width: 7),
                              Text(tr('Edit', 'Modifier'), style: inter(16, medium, D.caption)),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: _Word(tr('Add', 'Ajouter'), D.green, 1 + 0.3 * math.max(0, x), () => _decide(true)),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(D.margin, 16, D.margin, 0),
              child: SizedBox(
                height: 74,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('In your statement', 'Dans votre relevé'), style: inter(13.5, regular, D.grey)),
                    const SizedBox(height: 4),
                    Text(
                      _queue[_at].$2,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: inter(15.5, regular, D.caption, height: 1.35),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _end() {
    final media = MediaQuery.of(context);
    final added = [
      for (final id in _done)
        if (id != null) ...store.subs.where((s) => s.id == id),
    ];
    final month = added.fold(0.0, (sum, s) => sum + s.centsPerMonth).round();
    final height = ArcButton.heightOf(context);
    return Material(
      color: D.paper,
      child: Stack(
        children: [
          Positioned(
            top: media.padding.top + 4,
            right: 14,
            child: IconAction(Icons.undo_rounded, label: tr('Undo', 'Annuler'), size: 21, onTap: _undo),
          ),
          Positioned(
            left: D.margin,
            right: D.margin,
            top: media.padding.top + 62,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  added.isEmpty
                      ? tr('Nothing added', 'Rien d’ajouté')
                      : tr(
                          'You added ${subscriptions(added.length)}',
                          '${subscriptions(added.length)} ajouté${added.length < 2 ? '' : 's'}',
                        ),
                  style: inter(22, medium, D.caption, spacing: -0.6),
                ),
                const SizedBox(height: 4),
                BigAmount(cents: month, money: store.money, from: 0, maxWidth: media.size.width - 42),
                const SizedBox(height: 2),
                Text(tr('a month', 'par mois'), style: inter(18, medium, D.caption, spacing: -0.3)),
              ],
            ),
          ),
          if (added.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: height - media.size.width / 2 * 0.17,
              child: CoinPile(
                bump: media.size.width / 2 * 0.17,
                coins: [
                  for (final s in added) PileCoin(s.id, CoinLook.of(s, store.catalog), 20 + 26 * coinScale(s, added)),
                ],
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ArcButton(
              tr('See the calendar', 'Voir le calendrier'),
              onTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
            ),
          ),
        ],
      ),
    );
  }
}

class _Word extends StatelessWidget {
  const _Word(this.text, this.color, this.scale, this.onTap);

  final String text;
  final Color color;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Text(text, style: inter(21 * scale, semibold, color, spacing: -0.6)),
      ),
    );
  }
}

class _RollPainter extends CustomPainter {
  _RollPainter(this.looks, this.x) : super(repaint: x);

  final List<CoinLook> looks;
  final Animation<double> x;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 34;
    final r = math.min(56.0, size.height * 0.24);
    final mid = size.width / 2;
    final cx = mid + x.value * mid;
    // Le fil plie sous la pièce.
    double sag(double at) {
      final d = (at - cx) / (r * 2.6);
      return 13 * math.exp(-d * d);
    }

    void thread(double from, double to, Color color, double width) {
      final path = Path()..moveTo(from, y + sag(from));
      for (var at = from + 4; at < to; at += 4) {
        path.lineTo(at, y + sag(at));
      }
      path.lineTo(to, y + sag(to));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color,
      );
    }

    thread(0, size.width, D.thread, 2);
    if (x.value.abs() > 0.02) {
      thread(
        math.max(0, math.min(mid, cx)),
        math.min(size.width, math.max(mid, cx)),
        x.value > 0 ? D.green : D.grey,
        2.4,
      );
    }
    paintCoin(canvas, looks.first, Offset(cx, y + sag(cx) - r - 1), r, turn: (cx - mid) / r);
    // Celles qui attendent.
    final waiting = math.min(6, looks.length);
    final end = size.width - D.margin - (looks.length > 6 ? 44 : 11);
    for (var i = 1; i < waiting; i++) {
      paintCoin(canvas, looks[i], Offset(end - (waiting - 1 - i) * 25, 26), 10.5, opacity: 1 - 0.12 * i);
    }
    if (looks.length > 6) {
      drawText(
        canvas,
        '+${looks.length - 6}',
        inter(13.5, medium, D.caption),
        Offset(size.width - D.margin, 26),
        ax: 1,
      );
    }
  }

  @override
  bool shouldRepaint(_RollPainter old) => true;
}
