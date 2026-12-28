import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'arc.dart';
import 'choosers.dart';
import 'coin.dart';
import 'design.dart';
import 'feedback_page.dart';
import 'find_page.dart';
import 'l10n.dart';
import 'phone.dart';
import 'pro.dart';
import 'pro_sheet.dart';
import 'store.dart';
import 'widgets.dart';

Future<void> openSettings(BuildContext context, AppStore store) {
  tick();
  return openFrom<void>(
    context,
    color: D.paper,
    builder: (_) => SettingsPage(store: store),
  );
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.store});

  final AppStore store;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  AppStore get store => widget.store;

  /// Ce que la dernière action sur les données a donné ; s'efface tout seul.
  String? _said;
  Timer? _hush;

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
    store.pro.addListener(_changed);
  }

  @override
  void dispose() {
    _hush?.cancel();
    store.removeListener(_changed);
    store.pro.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  void _say(String text) {
    _hush?.cancel();
    _hush = Timer(const Duration(seconds: 6), () => mounted ? setState(() => _said = null) : null);
    setState(() => _said = text);
  }

  Future<void> _export() async {
    await Clipboard.setData(ClipboardData(text: store.backup()));
    if (!mounted) return;
    thud();
    _say(
      tr(
        'Copied. Paste it somewhere safe, like a note or an email to yourself.',
        'Copié. Collez-le en lieu sûr, dans une note ou un message à vous-même.',
      ),
    );
  }

  Future<void> _import() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text ?? '';
    final size = AppStore.backupSize(text);
    if (size == null) {
      _say(
        tr(
          'Copy the text of a $appName backup first, then tap here again.',
          'Copiez d’abord le texte d’une sauvegarde $appName, puis touchez à nouveau ici.',
        ),
      );
      return;
    }
    final added = store.restoreBackup(text);
    thud();
    _say(
      added == size
          ? tr('${subscriptions(added)} brought back.', '${subscriptions(added)} de retour.')
          : tr(
              '${subscriptions(added)} brought back out of $size. The others were already there, or need $appName Pro.',
              '${subscriptions(added)} de retour sur $size. Les autres étaient déjà là, ou demandent $appName Pro.',
            ),
    );
  }

  /// Une Apple Watch jumelée reçoit de l'iPhone ce qu'elle affiche : on le dit là où l'app parle de confidentialité.
  static String get _watch => defaultTargetPlatform != TargetPlatform.iOS
      ? ''
      : tr(
          ' If your iPhone is paired with an Apple Watch, it passes on what the watch shows, directly.',
          ' Si votre iPhone est jumelé à une Apple Watch, il lui transmet directement ce qu’elle affiche.',
        );

  Future<void> _wipe() async {
    final sure = await showSheet<bool>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(tr('Delete everything?', 'Tout supprimer ?')),
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 10, D.margin, 20),
            child: Text(
              tr(
                'Every subscription and its past payments leave this device. There is no copy anywhere else, unless you '
                    'exported one.',
                'Tous les abonnements et leurs paiements passés quittent cet appareil. Il n’en existe aucune copie '
                    'ailleurs, sauf si vous en avez exporté une.',
              ),
              style: inter(15.5, regular, D.caption, height: 1.4),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(D.margin, 0, D.margin, MediaQuery.paddingOf(context).bottom + 14),
            child: MainButton(
              tr('Delete everything', 'Tout supprimer'),
              color: D.red,
              onTap: () => Navigator.of(context).pop(true),
            ),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    thud();
    store.clear();
    _say(tr('Everything is gone.', 'Tout est effacé.'));
  }

  @override
  Widget build(BuildContext context) {
    final count = store.history.length;
    return PageFrame(
      title: tr('Settings', 'Réglages'),
      children: [
        const SizedBox(height: 14),
        CurrencyWheel(store: store),
        const SizedBox(height: 34),
        SectionTitle(tr('Theme', 'Thème'), size: 21),
        const SizedBox(height: 12),
        LookPicker(store: store),
        if (store.canRemind) ...[const SizedBox(height: 28), ReminderChooser(store: store)],
        const SizedBox(height: 30),
        _ProRow(store: store),
        const SizedBox(height: 22),
        _Door(
          title: tr('Finding subscriptions', 'Trouver des abonnements'),
          line: tr('In a bank statement you paste.', 'Dans un relevé bancaire que vous collez.'),
          onTap: () => openFind(context, store),
        ),
        const SizedBox(height: 26),
        SectionTitle(tr('Week starts on', 'La semaine commence le'), size: 21),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 14, D.margin, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in const [DateTime.sunday, DateTime.monday])
                Choice(weekdayLong(d), selected: store.weekStart == d, onTap: () => store.setWeekStart(d)),
            ],
          ),
        ),
        const SizedBox(height: 32),
        SectionTitle(tr('Your data', 'Vos données'), size: 21),
        if (count > 0) ...[
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: CustomPaint(
              size: const Size(double.infinity, 38),
              painter: _RowPainter([for (final s in store.history.take(24)) CoinLook.of(s, store.catalog)]),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 12, D.margin, 0),
          child: Sentence([
            (
              count == 0
                  ? tr(
                      'Nothing yet. What you add is stored only on this device. ',
                      'Rien pour l’instant. Ce que vous ajoutez reste sur cet appareil. ',
                    )
                  : tr(
                      '${subscriptions(count)}, stored only on this device. ',
                      '${subscriptions(count)}, ${count < 2 ? 'gardé' : 'gardés'} seulement sur cet appareil. ',
                    ),
              null,
            ),
            (tr('You can ', 'Vous pouvez '), null),
            if (count > 0) ...[(tr('export a copy', 'exporter une copie'), _export), (', ', null)],
            (tr('import a backup', 'importer une sauvegarde'), _import),
            if (count > 0) ...[(tr(' or ', ' ou '), null), (tr('delete everything', 'tout supprimer'), _wipe)],
            ('.', null),
          ], size: 18),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          alignment: Alignment.topCenter,
          child: _said == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(D.margin, 10, D.margin, 0),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(_said!, style: inter(14.5, medium, D.green, height: 1.4)),
                  ),
                ),
        ),
        const SizedBox(height: 32),
        SectionTitle(tr('Feedback', 'Votre avis'), size: 21),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 5, D.margin, 14),
          child: Text(
            tr('Opens in your email app, ready to send.', 'S’ouvre dans votre app de courriel, prêt à partir.'),
            style: inter(14.5, regular, D.caption),
          ),
        ),
        FeedbackKinds(selected: null, onPick: (kind) => openFeedback(context, store, kind)),
        const SizedBox(height: 34),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextAction(
                      tr('Privacy', 'Confidentialité'),
                      onTap: () => _read(
                        tr('Privacy', 'Confidentialité'),
                        tr(
                          'Everything stays on this device: no account, and nothing is sent to us or to anyone else.$_watch\n\n'
                              'A statement you paste is read here and forgotten. The way you hold the device only tells '
                              'the coins which way to fall. A message to us leaves from your own email app, when you '
                              'press send.\n\nOnly the purchase of $appName Pro goes through Apple.',
                          'Tout reste sur cet appareil : pas de compte, et rien n’est envoyé, ni à nous ni à d’autres.$_watch\n\n'
                              'Un relevé collé est lu ici, puis oublié. La façon dont vous tenez l’appareil dit '
                              'seulement aux pièces où tomber. Un message pour nous part de votre propre app de '
                              'courriel, quand vous appuyez sur envoyer.\n\nSeul l’achat de $appName Pro passe par Apple.',
                        ),
                      ),
                    ),
                    TextAction(
                      tr('Credits', 'Crédits'),
                      onTap: () => _read(
                        tr('Credits', 'Crédits'),
                        tr(
                          'Names and logos belong to their owners and only help you recognise your subscriptions. '
                              '$appName is not affiliated with any of these services.\n\n'
                              'Icons from Simple Icons and Material Symbols. Typeface: Inter.',
                          'Les noms et les logos appartiennent à leurs propriétaires et servent seulement à reconnaître '
                              'vos abonnements. $appName n’est affilié à aucun de ces services.\n\n'
                              'Icônes de Simple Icons et Material Symbols. Caractère : Inter.',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const _Seal(),
            ],
          ),
        ),
      ],
    );
  }

  void _read(String title, String text) {
    showSheet<void>(
      context,
      (context) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(title),
            Padding(
              padding: EdgeInsets.fromLTRB(D.margin, 12, D.margin, MediaQuery.paddingOf(context).bottom + 26),
              child: Text(text, style: inter(16, regular, D.caption, height: 1.45)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Une ligne qui mène à une autre page.
class _Door extends StatelessWidget {
  const _Door({required this.title, required this.line, required this.onTap});

  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: D.margin, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: inter(21, semibold, D.ink, spacing: -0.6)),
                  const SizedBox(height: 4),
                  Text(line, style: inter(14.5, regular, D.caption)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_rounded, size: 21, color: D.ink),
          ],
        ),
      ),
    );
  }
}

/// La ligne de Subflip Pro : où en est la version gratuite, et le bouton qui ouvre la feuille d'achat.
class _ProRow extends StatelessWidget {
  const _ProRow({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final pro = store.pro;
    final used = math.min(store.counted, Pro.freeLimit);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: D.margin, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$appName Pro', style: inter(21, semibold, D.ink, spacing: -0.6)),
                const SizedBox(height: 4),
                Text(
                  pro.owned
                      ? tr('Unlimited subscriptions and widgets', 'Abonnements illimités et widgets')
                      : tr(
                          '$used of ${Pro.freeLimit} subscriptions in the free version',
                          '$used abonnements sur ${Pro.freeLimit} dans la version gratuite',
                        ),
                  style: inter(14.5, regular, D.caption),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (pro.owned) ...[
            Icon(Icons.check_rounded, size: 19, color: D.green),
            const SizedBox(width: 5),
            Text(tr('Unlocked', 'Débloqué'), style: inter(15, medium, D.green)),
          ] else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(color: D.ink, borderRadius: BorderRadius.circular(20)),
              child: Text(tr('Unlock', 'Débloquer'), style: inter(14.5, semibold, D.paper)),
            ),
        ],
      ),
    );
    return pro.owned ? row : Pressable(onTap: () => openPro(context, store), child: row);
  }
}

/// Tous les abonnements côte à côte, qui se chevauchent quand ils sont nombreux.
class _RowPainter extends CustomPainter {
  _RowPainter(this.looks);

  final List<CoinLook> looks;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 17.0;
    final n = looks.length;
    final pitch = n < 2 ? 0.0 : math.min(36.0, (size.width - 2 * D.margin - 2 * r) / (n - 1));
    for (var i = 0; i < n; i++) {
      final c = Offset(D.margin + r + i * pitch, size.height / 2);
      if (pitch < 35) canvas.drawCircle(c, r + 1.8, Paint()..color = D.paper);
      paintCoin(canvas, looks[i], c, r);
    }
  }

  @override
  bool shouldRepaint(_RowPainter old) => true;
}

/// Le sceau de l'app, au bas des réglages : une pièce noire dont le texte fait le tour.
class _Seal extends StatefulWidget {
  const _Seal();

  @override
  State<_Seal> createState() => _SealState();
}

class _SealState extends State<_Seal> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: GestureDetector(
        onTap: () {
          tick();
          _turn.forward(from: 0);
        },
        child: CustomPaint(size: const Size.square(124), painter: _SealPainter(_turn)),
      ),
    );
  }
}

class _SealPainter extends CustomPainter {
  _SealPainter(this.turn) : super(repaint: turn);

  final Animation<double> turn;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final a = Curves.easeInOutCubic.transform(turn.value) * 2 * math.pi;
    canvas.drawCircle(c, r, Paint()..color = D.ink);
    for (var i = 0; i < 90; i++) {
      final d = Offset.fromDirection(i * 2 * math.pi / 90 + a / 4);
      canvas.drawLine(c + d * (r - 2), c + d * (r - 6), Paint()..color = D.paper.withValues(alpha: 0.5));
    }
    final style = inter(9, semibold, D.paper, spacing: 1.6);
    final around = '${appName.toUpperCase()}  •  ${tr('ONLY ON THIS PHONE', 'SUR CE TÉLÉPHONE')}  •  ';
    // Le tour entier, quelle que soit la longueur du texte.
    final fit = 2 * math.pi * (r - 17) / (textWidth('$around·', style) - textWidth('·', style));
    paintArcText(
      canvas,
      around,
      style.copyWith(fontSize: 9 * fit, letterSpacing: 1.6 * fit),
      c,
      r - 17,
      at: a,
    );
    final y = c.dy;
    canvas.drawLine(
      Offset(c.dx - 26, y),
      Offset(c.dx + 26, y),
      Paint()
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = D.dark ? const Color(0xFF0A7A55) : const Color(0xFF34D399),
    );
    canvas.drawCircle(c, 14, Paint()..color = D.paper);
  }

  @override
  bool shouldRepaint(_SealPainter old) => true;
}
