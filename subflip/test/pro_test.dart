// Subflip Pro : la limite de la version gratuite, l'achat, sa restauration, et les abonnements de l'exemple
// qui ne comptent pas. La boutique est fausse : on décide de ce qu'elle répond.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subflip/app.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/model.dart';
import 'package:subflip/pro.dart';
import 'package:subflip/store.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);
  setUp(() => L.use(const Locale('en', 'US')));

  group('Subflip Pro', () {
    test('la version gratuite garde cinq abonnements', () {
      final pro = Pro();
      expect(Pro.freeLimit, 5);
      expect(pro.canAdd(0), isTrue);
      expect(pro.canAdd(4), isTrue);
      expect(pro.canAdd(5), isFalse);
      expect(Pro(owned: true).canAdd(500), isTrue);
    });

    test('à l\'ouverture : le prix de la boutique, et rien de débloqué sans achat', () async {
      final shop = FakeShop();
      final pro = Pro(shop: shop);
      await pro.start();
      expect(pro.price, r'$4.99');
      expect(pro.owned, isFalse);
      // La boutique a été interrogée une fois, sans rien demander à la personne.
      expect(shop.restores, 1);
      expect(shop.asked, 0);
      expect(shop.buys, 0);
    });

    test('l\'achat débloque, et reste acquis à l\'ouverture suivante même sans boutique', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final shop = FakeShop();
      final pro = Pro(shop: shop, prefs: prefs);
      await pro.start();
      var told = 0;
      pro.addListener(() => told++);
      await pro.buy();
      expect(shop.buys, 1);
      expect(pro.owned, isTrue);
      expect(pro.note, isNull);
      expect(pro.busy, ProBusy.none);
      expect(told, greaterThan(0));
      expect(pro.canAdd(500), isTrue);

      final later = Pro(shop: FakeShop(priceText: null), prefs: prefs);
      await later.start();
      expect(later.owned, isTrue);
      // Déjà acquis : acheter de nouveau ne demande rien à la boutique.
      await later.buy();
      expect(later.owned, isTrue);
    });

    test('achat annulé : rien ne change, aucun message', () async {
      final shop = FakeShop(outcome: Purchase.cancelled);
      final pro = Pro(shop: shop);
      await pro.start();
      await pro.buy();
      expect(pro.owned, isFalse);
      expect(pro.note, isNull);
      expect(pro.busy, ProBusy.none);
    });

    test('achat en attente d\'approbation : l\'app le dit, puis débloque quand la boutique l\'annonce', () async {
      final shop = FakeShop(outcome: Purchase.pending);
      final pro = Pro(shop: shop);
      await pro.start();
      await pro.buy();
      expect(pro.owned, isFalse);
      expect(pro.note, ProNote.pending);
      shop.onOwned!();
      expect(pro.owned, isTrue);
      expect(pro.note, isNull);
    });

    test('achat refusé : un message ; refusé parce que déjà acheté : débloqué', () async {
      final shop = FakeShop(outcome: Purchase.failed);
      final pro = Pro(shop: shop);
      await pro.start();
      await pro.buy();
      expect(pro.owned, isFalse);
      expect(pro.note, ProNote.failed);
      // Le compte possède déjà l'achat : la boutique refuse de le revendre, mais sait le retrouver.
      shop.has = true;
      await pro.buy();
      expect(pro.owned, isTrue);
      expect(pro.note, isNull);
    });

    test('achat déjà fait avec ce compte : retrouvé à l\'ouverture, sans rien demander', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final shop = FakeShop(has: true);
      final pro = Pro(shop: shop, prefs: prefs);
      await pro.start();
      expect(pro.owned, isTrue);
      expect(shop.asked, 0);
      expect(prefs.getBool('subflip.pro.v1'), isTrue);
    });

    test('« Restaurer mon achat » : retrouvé, ou pas d\'achat pour ce compte', () async {
      final shop = FakeShop();
      final pro = Pro(shop: shop);
      await pro.start();
      await pro.restore();
      expect(shop.asked, 1);
      expect(pro.owned, isFalse);
      expect(pro.note, ProNote.notFound);
      shop.has = true;
      await pro.restore();
      expect(pro.owned, isTrue);
      expect(pro.note, isNull);
    });

    test('boutique injoignable : l\'achat dit qu\'elle ne répond pas, puis marche quand elle revient', () async {
      final shop = FakeShop(priceText: null);
      final pro = Pro(shop: shop);
      await pro.start();
      expect(pro.price, isNull);
      await pro.buy();
      expect(shop.buys, 0);
      expect(pro.note, ProNote.unavailable);
      shop.priceText = '4,99 €';
      await pro.refresh();
      expect(pro.price, '4,99 €');
      await pro.buy();
      expect(pro.owned, isTrue);
    });

    test('sans boutique du tout : rien à acheter, rien à restaurer', () async {
      final pro = Pro();
      await pro.start();
      await pro.buy();
      expect(pro.note, ProNote.unavailable);
      await pro.restore();
      expect(pro.note, ProNote.unavailable);
      expect(pro.owned, isFalse);
    });
  });

  group('les abonnements de l\'exemple', () {
    Subscription mine(String name) => Subscription(id: name, name: name, cents: 500, start: day(2026, 12, 1));

    test('ils ne comptent pas dans la version gratuite, et laissent la place au premier abonnement ajouté', () {
      final store = demoStore(empty: true, pro: Pro());
      store.addExamples();
      expect(store.subs, hasLength(6));
      expect(store.subs.every((s) => s.example), isTrue);
      expect(store.hasExamples, isTrue);
      expect(store.counted, 0);
      expect(store.canAdd, isTrue);

      store.save(mine('Gym'));
      expect(store.subs.map((s) => s.name), ['Gym']);
      expect(store.hasExamples, isFalse);
      expect(store.counted, 1);
    });

    test('un exemple qu\'on modifie devient un abonnement comme les autres ; les autres restent des exemples', () {
      final store = demoStore(empty: true, pro: Pro());
      store.addExamples();
      final netflix = store.subs.firstWhere((s) => s.name == 'Netflix');
      // L'éditeur enregistre un abonnement neuf sous le même identifiant.
      store.save(
        Subscription(id: netflix.id, name: 'Netflix', cents: 1399, start: netflix.start, serviceId: 'netflix'),
      );
      expect(store.subs, hasLength(6));
      expect(store.counted, 1);
      store.removeExamples();
      expect(store.subs.single.cents, 1399);
    });

    test('la marque d\'exemple est gardée avec l\'abonnement', () {
      final example = mine('Gym').copyWith(example: true);
      expect(Subscription.fromJson(example.toJson())!.example, isTrue);
      expect(mine('Gym').toJson().containsKey('example'), isFalse);
      expect(Subscription.fromJson(mine('Gym').toJson())!.example, isFalse);
    });

    test('cinq abonnements à soi remplissent la version gratuite ; Subflip Pro lève la limite', () async {
      final shop = FakeShop();
      final store = demoStore(empty: true, pro: Pro(shop: shop));
      for (final name in ['A', 'B', 'C', 'D']) {
        store.save(mine(name));
      }
      expect(store.canAdd, isTrue);
      store.save(mine('E'));
      expect(store.canAdd, isFalse);
      store.remove('E');
      expect(store.canAdd, isTrue);
      store.save(mine('E'));
      await store.pro.buy();
      expect(store.canAdd, isTrue);
    });

    testWidgets('« Voir un exemple » : la note sous la liste, et le premier ajout remplace les exemples', (
      tester,
    ) async {
      final store = await start(tester, empty: true, pro: Pro(shop: FakeShop()));
      await tester.tap(find.text('See an example'));
      await tester.pumpAndSettle();
      expect(store.subs, hasLength(6));
      expect(find.textContaining('These are examples'), findsOneWidget);
      await snap(tester, 'tour_examples');

      // Six exemples à l'écran, et pourtant la version gratuite n'est pas pleine : l'ajout s'ouvre.
      await tester.tap(find.bySemanticsLabel('Add a subscription'));
      await tester.pumpAndSettle();
      expect(find.text('Add your own'), findsOneWidget);
      await tester.tap(find.text('Add your own'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'Gym');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      for (final key in ['2', '5']) {
        await tester.tap(find.text(key).last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.bySemanticsLabel('Add Gym'));
      await run(tester, 2000);
      expect(store.subs.single.name, 'Gym');
      expect(find.textContaining('These are examples'), findsNothing);
    });

    testWidgets('« Retirer les exemples » ramène à l\'accueil', (tester) async {
      final store = await start(tester, empty: true);
      await tester.tap(find.text('See an example'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Remove the examples'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove the examples'));
      await tester.pumpAndSettle();
      expect(store.subs, isEmpty);
      expect(find.text('Your subscriptions\non one calendar'), findsOneWidget);
    });
  });

  group('la feuille de Subflip Pro', () {
    /// L'app avec cinq abonnements à soi : la version gratuite est pleine.
    Future<(AppStore, FakeShop)> full(
      WidgetTester tester, {
      FakeShop? shop,
      Locale locale = const Locale('en', 'US'),
    }) async {
      final fake = shop ?? FakeShop();
      final pro = Pro(shop: fake);
      await pro.start();
      final store = await start(tester, pro: pro, locale: locale);
      store.remove(store.subs.firstWhere((s) => s.name == 'Notion').id);
      await tester.pumpAndSettle();
      expect(store.counted, 5);
      return (store, fake);
    }

    testWidgets('au sixième abonnement, la feuille s\'ouvre ; l\'achat fait, l\'ajout continue', (tester) async {
      final (store, shop) = await full(tester);
      await tester.tap(find.bySemanticsLabel('Add a subscription'));
      await tester.pumpAndSettle();
      expect(find.text('Add your own'), findsNothing);
      expect(find.text('Subflip Pro'), findsOneWidget);
      expect(find.text('The free version holds 5 subscriptions. Subflip Pro holds them all.'), findsOneWidget);
      expect(find.text('Unlimited subscriptions'), findsOneWidget);
      expect(find.text('Home Screen widgets: what’s left this month and what’s next'), findsOneWidget);
      expect(find.text('One payment, not a subscription'), findsOneWidget);
      expect(find.text(r'Unlock for $4.99'), findsOneWidget);
      expect(find.text('Restore my purchase'), findsOneWidget);
      await snap(tester, 'tour_pro');

      await tester.tap(find.text(r'Unlock for $4.99'));
      await tester.pumpAndSettle();
      expect(shop.buys, 1);
      expect(store.pro.owned, isTrue);
      expect(find.text('Subflip Pro is unlocked'), findsOneWidget);
      expect(find.text(r'Unlock for $4.99'), findsNothing);
      // Une fois débloqué, la feuille dit où trouver les widgets.
      expect(find.textContaining('To add a widget, touch and hold your Home Screen'), findsOneWidget);
      await snap(tester, 'tour_pro_thanks');

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Add your own'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fermer la feuille sans acheter n\'ouvre pas l\'ajout', (tester) async {
      final (store, shop) = await full(tester);
      await tester.tap(find.bySemanticsLabel('Add a subscription'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
      expect(find.text('Subflip Pro'), findsNothing);
      expect(find.text('Add your own'), findsNothing);
      expect(shop.buys, 0);
      expect(store.subs, hasLength(5));
    });

    testWidgets('toucher un jour vide du calendrier passe aussi par la feuille', (tester) async {
      await full(tester);
      // Mardi 22 décembre : rien ce jour-là.
      await tester.tapAt(tester.getCenter(dayCell('December 22, 2026')));
      await tester.pumpAndSettle();
      expect(find.text('Subflip Pro'), findsOneWidget);
      expect(find.text('Add your own'), findsNothing);
    });

    testWidgets('modifier ou supprimer un abonnement reste possible quand la version gratuite est pleine', (
      tester,
    ) async {
      final (store, _) = await full(tester);
      await tester.tap(find.text('Spotify'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Delete a digit'));
      await tester.tap(find.bySemanticsLabel('Delete a digit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('5').last);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(store.subs.firstWhere((s) => s.name == 'Spotify').cents, 1250);
      // Un de moins : il y a de nouveau de la place, l'ajout s'ouvre sans la feuille.
      store.remove(store.subs.first.id);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Add a subscription'));
      await tester.pumpAndSettle();
      expect(find.text('Add your own'), findsOneWidget);
    });

    testWidgets('achat annulé, refusé, en attente : la feuille reste, avec le bon message', (tester) async {
      final (store, shop) = await full(tester, shop: FakeShop(outcome: Purchase.cancelled));
      await tester.tap(find.bySemanticsLabel('Add a subscription'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(r'Unlock for $4.99'));
      await tester.pumpAndSettle();
      expect(store.pro.owned, isFalse);
      expect(find.text(r'Unlock for $4.99'), findsOneWidget);
      expect(find.textContaining('didn’t go through'), findsNothing);

      shop.outcome = Purchase.failed;
      await tester.tap(find.text(r'Unlock for $4.99'));
      await tester.pumpAndSettle();
      expect(find.text('The purchase didn’t go through. Try again in a moment.'), findsOneWidget);
      await snap(tester, 'tour_pro_failed');

      shop.outcome = Purchase.pending;
      await tester.tap(find.text(r'Unlock for $4.99'));
      await tester.pumpAndSettle();
      expect(find.textContaining('waiting for approval'), findsOneWidget);
      expect(find.textContaining('didn’t go through'), findsNothing);
      // L'approbation arrive : la feuille remercie.
      shop.onOwned!();
      await tester.pumpAndSettle();
      expect(find.text('Subflip Pro is unlocked'), findsOneWidget);
    });

    testWidgets('restaurer : aucun achat pour ce compte, puis l\'achat retrouvé', (tester) async {
      final (store, shop) = await full(tester);
      await tester.tap(find.bySemanticsLabel('Add a subscription'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore my purchase'));
      await tester.pumpAndSettle();
      expect(shop.asked, 1);
      expect(find.text('No purchase found for this account.'), findsOneWidget);
      shop.has = true;
      await tester.tap(find.text('Restore my purchase'));
      await tester.pumpAndSettle();
      expect(store.pro.owned, isTrue);
      expect(find.text('Subflip Pro is unlocked'), findsOneWidget);
    });

    testWidgets('boutique injoignable : le bouton sans prix, et un message clair', (tester) async {
      final (_, shop) = await full(tester, shop: FakeShop(priceText: null));
      await tester.tap(find.bySemanticsLabel('Add a subscription'));
      await tester.pumpAndSettle();
      expect(find.text('Unlock'), findsOneWidget);
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
      expect(shop.buys, 0);
      expect(find.textContaining('The store can’t be reached right now'), findsOneWidget);
    });

    testWidgets('dans les réglages : où en est la version gratuite, puis « Débloqué »', (tester) async {
      final (store, _) = await full(tester);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Unlock'), 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      expect(find.text('5 of 5 subscriptions in the free version'), findsOneWidget);
      await snap(tester, 'tour_settings_free');
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
      expect(find.text(r'Unlock for $4.99'), findsOneWidget);
      await tester.tap(find.text(r'Unlock for $4.99'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(store.pro.owned, isTrue);
      expect(find.text('Unlocked'), findsOneWidget);
      // Dans les réglages, rien ne s'ouvre derrière l'achat : on y reste.
      expect(find.text('Add your own'), findsNothing);
      expect(find.text('Unlimited subscriptions and widgets'), findsOneWidget);
      await snap(tester, 'tour_settings_pro');
    });

    testWidgets('en français', (tester) async {
      await full(
        tester,
        shop: FakeShop(priceText: '4,99 €'),
        locale: const Locale('fr', 'FR'),
      );
      await tester.tap(find.bySemanticsLabel('Ajouter un abonnement'));
      await tester.pumpAndSettle();
      expect(find.text('La version gratuite garde 5 abonnements. Subflip Pro les garde tous.'), findsOneWidget);
      expect(find.text('Widgets d’écran d’accueil : le reste du mois et les prochains paiements'), findsOneWidget);
      expect(find.text('Débloquer pour 4,99 €'), findsOneWidget);
      expect(find.text('Restaurer mon achat'), findsOneWidget);
      await snap(tester, 'tour_pro_fr');
    });

    testWidgets('petit écran et texte agrandi : la feuille ne déborde pas', (tester) async {
      for (final (size, scale) in [(const Size(320, 568), 1.0), (const Size(360, 640), 1.3)]) {
        usePhone(tester, size: size);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final pro = Pro(shop: FakeShop());
        await pro.start();
        final store = demoStore(pro: pro);
        await tester.pumpWidget(SubflipApp(key: ValueKey(size), store: store));
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('Add a subscription').first);
        await tester.pumpAndSettle();
        expect(find.text(r'Unlock for $4.99'), findsOneWidget, reason: '$size');
        expect(tester.takeException(), isNull, reason: '$size');
        await snap(tester, 'tour_pro_${size.width.round()}');
      }
    });
  });
}
