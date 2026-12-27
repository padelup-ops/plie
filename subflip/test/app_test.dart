// L'app de bout en bout, sur un écran de téléphone simulé : l'écran de la vidéo, la page qui tourne,
// l'ajout, la modification, la suppression, les réglages, le français.
//
// Avec SHOTS_DIR=/chemin et --update-goldens, chaque étape laisse aussi une image dans ce dossier.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/app.dart';
import 'package:subflip/calendar_pad.dart';
import 'package:subflip/design.dart';
import 'package:subflip/home.dart';

import 'support.dart';

/// Le centre d'une flèche du calendrier, là où elle se trouve à l'écran.
Offset arrow(WidgetTester tester, double x) {
  final pad = tester.getRect(find.byType(CalendarPad));
  final k = pad.width / D.cardW;
  return pad.topLeft + Offset(x * k, (D.padTop + D.headerY) * k);
}

void main() {
  setUpAll(loadFonts);

  testWidgets('l\'écran de la vidéo : ce qui reste à payer en décembre', (tester) async {
    await start(tester);
    expect(find.text('Subscriptions'), findsOneWidget);
    expect(find.bySemanticsLabel(r'$58.97'), findsOneWidget);
    expect(find.text('Remaining this month'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    // Notion (le 2) et Google One (le 6) sont déjà payés le 17 : la liste ne montre que la suite.
    expect(find.byType(PaymentRow), findsNWidgets(4));
    expect(find.text('Tomorrow, Dec 18'), findsOneWidget);
    expect(find.text('Monday, Dec 21'), findsOneWidget);
    expect(find.text(r'$12.99'), findsOneWidget);
    await snap(tester, 'tour_home');
  });

  testWidgets('la flèche tourne la page : janvier, son montant et ses paiements', (tester) async {
    await start(tester);
    await tester.tapAt(arrow(tester, D.nextX));
    await tester.pump();
    // À mi-course la feuille est en l'air : l'écran montre encore décembre.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Remaining this month'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(r'$73.96'), findsOneWidget);
    expect(find.text('Due in January'), findsOneWidget);
    expect(find.byType(PaymentRow), findsNWidgets(6));
    expect(find.text('Saturday, Jan 2'), findsOneWidget);

    // Retour, puis un mois en arrière : tout novembre est payé.
    await tester.tapAt(arrow(tester, D.prevX));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(r'$58.97'), findsOneWidget);
    await tester.tapAt(arrow(tester, D.prevX));
    await tester.pumpAndSettle();
    expect(find.text('Paid in November'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.bySemanticsLabel(r'$73.96'), findsOneWidget);
    await snap(tester, 'tour_november');
  });

  testWidgets('balayer le calendrier tourne aussi la page, et le titre du mois ramène à aujourd\'hui', (tester) async {
    await start(tester);
    final pad = tester.getRect(find.byType(CalendarPad));
    await tester.flingFrom(pad.center + const Offset(60, 40), const Offset(-160, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('Due in January'), findsOneWidget);
    await tester.flingFrom(pad.center + const Offset(60, 40), const Offset(-160, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('Due in February'), findsOneWidget);
    final k = pad.width / D.cardW;
    await tester.tapAt(pad.topLeft + Offset((D.headerLeft + 30) * k, (D.padTop + D.headerY) * k));
    await tester.pumpAndSettle();
    expect(find.text('Remaining this month'), findsOneWidget);
  });

  testWidgets('la liste défile sous le calendrier, qui reste en place ; sur un petit écran, toute la page défile', (
    tester,
  ) async {
    await start(tester);
    await tester.tapAt(arrow(tester, D.nextX));
    await tester.pumpAndSettle();
    final list = find.descendant(of: find.byType(ScrollingRows), matching: find.byType(Scrollable));
    final position = tester.state<ScrollableState>(list).position;
    // Six paiements en janvier, quatre lignes à l'écran : il en reste deux à faire défiler, exactement.
    expect(position.pixels, 0);
    expect(position.maxScrollExtent, closeTo(2 * D.rowH, 0.5));
    final screen = tester.getRect(find.byType(SubflipApp));
    final pad = tester.getRect(find.byType(CalendarPad));
    expect(tester.getRect(find.text('Netflix')).top, greaterThan(screen.bottom));

    await tester.drag(find.text('Spotify'), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.01));
    expect(tester.getRect(find.byType(CalendarPad)), pad);
    expect(tester.getRect(find.text('Upcoming')).top, closeTo(pad.bottom + 26.3, 8));
    // La dernière ligne s'arrête au-dessus de la barre d'accueil (34 points en bas de l'écran).
    expect(tester.getRect(find.text('Thursday, Jan 28')).bottom, lessThan(screen.bottom - 34));
    expect(tester.takeException(), isNull);
    await snap(tester, 'tour_list_end');

    // Un autre mois : la liste repart du haut.
    await tester.tapAt(arrow(tester, D.nextX));
    await tester.pumpAndSettle();
    expect(find.text('Due in February'), findsOneWidget);
    expect(tester.state<ScrollableState>(list).position.pixels, 0);

    // Petit écran : trop peu de place sous le calendrier pour y faire défiler la liste.
    usePhone(tester, size: const Size(320, 568));
    await tester.pumpWidget(SubflipApp(key: const ValueKey('small'), store: demoStore()));
    await tester.pump();
    expect(find.byType(ScrollingRows), findsNothing);
    final before = tester.getRect(find.byType(CalendarPad));
    await tester.drag(find.text('Remaining this month'), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(CalendarPad)).top, closeTo(before.top - 120, 1));
  });

  testWidgets('premier lancement : l\'accueil, puis l\'ajout d\'un abonnement du catalogue', (tester) async {
    final store = await start(tester, empty: true);
    expect(find.text('Your subscriptions\non one calendar'), findsOneWidget);
    expect(find.bySemanticsLabel(r'$0.00'), findsOneWidget);
    await snap(tester, 'tour_welcome');

    await tester.tap(find.text('Add a subscription'));
    await tester.pumpAndSettle();
    expect(find.text('New subscription'), findsOneWidget);
    expect(find.text('Popular'), findsOneWidget);
    await snap(tester, 'tour_picker');

    await tester.enterText(find.byType(EditableText).first, 'netf');
    await tester.pumpAndSettle();
    await snap(tester, 'tour_search');
    await tester.tap(find.text('Netflix'));
    await tester.pumpAndSettle();
    expect(find.text('Price'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    await snap(tester, 'tour_form');

    // Sans prix, le bouton n'ajoute rien.
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(store.subs, isEmpty);

    await tester.enterText(find.byType(EditableText).last, '17,99');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(store.subs.single.name, 'Netflix');
    expect(store.subs.single.cents, 1799);
    // Pris aujourd'hui, le 17 : le paiement du jour compte encore dans ce qui reste.
    expect(find.bySemanticsLabel(r'$17.99'), findsOneWidget);
    expect(find.byType(PaymentRow), findsOneWidget);
    await snap(tester, 'tour_added');
  });

  testWidgets('un abonnement saisi à la main, tous les ans, à une autre date', (tester) async {
    final store = await start(tester, empty: true);
    await tester.tap(find.text('Add a subscription'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Something else'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, 'Gym');
    await tester.enterText(find.byType(EditableText).last, '240');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payment date'));
    await tester.pumpAndSettle();
    await snap(tester, 'tour_custom');
    await tester.tap(find.text('29').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add'));
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    final sub = store.subs.single;
    expect(sub.name, 'Gym');
    expect(sub.cents, 24000);
    expect(sub.serviceId, isNull);
    expect(sub.start.day, 29);
    expect(sub.occurrencesIn(2027, 12), hasLength(1));
    expect(sub.occurrencesIn(2027, 6), isEmpty);
    expect(find.bySemanticsLabel(r'$240.00'), findsOneWidget);
  });

  testWidgets('« Voir un exemple » remplit le calendrier', (tester) async {
    final store = await start(tester, empty: true);
    await tester.tap(find.text('See an example'));
    await tester.pumpAndSettle();
    expect(store.subs, hasLength(6));
    expect(find.text('Your subscriptions\non one calendar'), findsNothing);
    expect(find.byType(PaymentRow), findsWidgets);
  });

  testWidgets('toucher un paiement l\'ouvre : changer le prix, puis supprimer en deux temps', (tester) async {
    final store = await start(tester);
    await tester.tap(find.text('Spotify'));
    await tester.pumpAndSettle();
    expect(find.text('Subscription'), findsOneWidget);
    await snap(tester, 'tour_edit');
    await tester.enterText(find.byType(EditableText).last, '10.99');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text(r'$10.99'), findsOneWidget);
    expect(find.bySemanticsLabel(r'$56.97'), findsOneWidget);

    await tester.tap(find.text('Spotify'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete this subscription'));
    await tester.tap(find.text('Delete this subscription'));
    await tester.pumpAndSettle();
    expect(store.subs, hasLength(6));
    await tester.tap(find.text('Tap again to delete'));
    await tester.pumpAndSettle();
    expect(store.subs, hasLength(5));
    expect(find.text('Spotify'), findsNothing);
    expect(find.bySemanticsLabel(r'$45.98'), findsOneWidget);
  });

  testWidgets('supprimer le dernier abonnement ramène à l\'accueil', (tester) async {
    final store = await start(tester);
    for (final sub in store.subs.skip(1).toList()) {
      store.remove(sub.id);
    }
    await tester.pumpAndSettle();
    // Un seul abonnement : la liste défile encore sous le calendrier.
    expect(find.byType(ScrollingRows), findsOneWidget);
    await tester.tapAt(arrow(tester, D.nextX));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notion'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete this subscription'));
    await tester.tap(find.text('Delete this subscription'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tap again to delete'));
    await tester.pumpAndSettle();
    expect(store.subs, isEmpty);
    expect(tester.takeException(), isNull);
    expect(find.byType(ScrollingRows), findsNothing);
    expect(find.text('Your subscriptions\non one calendar'), findsOneWidget);
    expect(find.text('Subscriptions'), findsOneWidget);
  });

  testWidgets('toucher un jour : vide il propose l\'ajout à cette date, occupé il ouvre le paiement', (tester) async {
    await start(tester);
    final pad = tester.getRect(find.byType(CalendarPad));
    final k = pad.width / D.cardW;
    Offset cell(int row, int col) =>
        pad.topLeft +
        Offset((D.gridInset + D.colPitch * (col + 0.5)) * k, (D.padTop + D.gridTop + D.rowPitch * (row + 0.5)) * k);
    // Mardi 22 décembre : rien ce jour-là.
    await tester.tapAt(cell(3, 1));
    await tester.pumpAndSettle();
    expect(find.text('New subscription'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    // Jeudi 24 : Dropbox.
    await tester.tapAt(cell(3, 3));
    await tester.pumpAndSettle();
    expect(find.text('Subscription'), findsOneWidget);
    expect(find.text('Dropbox'), findsWidgets);
  });

  testWidgets('le tri de la liste', (tester) async {
    final store = await start(tester);
    await tester.tap(find.text('By date'));
    await tester.pumpAndSettle();
    await snap(tester, 'tour_sort');
    await tester.tap(find.text('By price'));
    await tester.pumpAndSettle();
    expect(store.sort.name, 'price');
    final rows = tester.widgetList<PaymentRow>(find.byType(PaymentRow)).map((r) => r.occurrence.sub.name).toList();
    expect(rows, ['Netflix', 'Figma', 'Spotify', 'Dropbox']);
  });

  testWidgets('les réglages : moyennes, devise, premier jour de la semaine', (tester) async {
    final store = await start(tester);
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('per month on average'), findsOneWidget);
    expect(find.text(r'$73.96'), findsOneWidget);
    expect(find.text(r'$887.52'), findsOneWidget);
    await snap(tester, 'tour_settings');
    await tester.tap(find.text('Currency'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EUR'));
    await tester.pumpAndSettle();
    expect(store.currency, 'EUR');
    await tester.tap(find.text('Sunday'));
    await tester.pumpAndSettle();
    expect(store.weekStart, DateTime.sunday);
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('€58.97'), findsOneWidget);
    await snap(tester, 'tour_euro_sunday');
  });

  testWidgets('en français', (tester) async {
    await start(tester, locale: const Locale('fr', 'FR'));
    expect(find.text('Abonnements'), findsOneWidget);
    expect(find.text('Reste à payer ce mois-ci'), findsOneWidget);
    expect(find.text('À venir'), findsOneWidget);
    expect(find.text('Demain, 18 déc.'), findsOneWidget);
    await snap(tester, 'tour_fr');
    await tester.tapAt(arrow(tester, D.nextX));
    await tester.pumpAndSettle();
    expect(find.text('À payer en janvier'), findsOneWidget);
  });

  testWidgets('petit écran, grand écran et texte agrandi : rien ne déborde', (tester) async {
    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(360, 640), 1.3),
      (const Size(430, 932), 1.0),
      (const Size(820, 1180), 1.0),
    ]) {
      usePhone(tester, size: size);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(SubflipApp(key: ValueKey(size), store: demoStore()));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$size');
      await snap(tester, 'tour_${size.width.round()}');
      await tester.tapAt(arrow(tester, D.nextX));
      await tester.pumpAndSettle();
      expect(find.text('Due in January'), findsOneWidget, reason: '$size');
      await tester.tap(find.bySemanticsLabel('Add a subscription').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'ajout, $size');
      await snap(tester, 'tour_${size.width.round()}_picker');
    }
  });
}
