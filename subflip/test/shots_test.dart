// Fabrique des images de tout le parcours de l'app, pour les regarder et les comparer aux vidéos du concept. Ne
// tourne que sur demande ; DARK=1 pour le thème sombre, FR=1 pour le français :
//   SHOTS_DIR=/chemin flutter test test/shots_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subflip/app.dart';
import 'package:subflip/home.dart';
import 'package:subflip/intro.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/pro.dart';
import 'package:subflip/store.dart';

import 'support.dart';

void main() {
  final dir = Platform.environment['SHOTS_DIR'];
  final dark = Platform.environment['DARK'] == '1';
  final fr = Platform.environment['FR'] == '1';
  final look = dark ? Look.dark : Look.light;
  final locale = fr ? const Locale('fr', 'FR') : const Locale('en', 'US');

  Future<void> shot(WidgetTester tester, String name) async {
    await expectLater(find.byType(SubflipApp), matchesGoldenFile(Uri.file('$dir/$name.png')));
  }

  Finder l(String en, String french) => find.bySemanticsLabel(fr ? french : en);

  testWidgets('images : le mois, l\'année, les listes, les statistiques, la fiche, la résiliation', (t) async {
    usePhone(t, pixelRatio: 1.5);
    await loadFonts();
    final store = richStore(look: look, locale: locale);
    await t.pumpWidget(SubflipApp(store: store));
    await run(t, 400);
    await shot(t, 'a_month');
    t.state<HomeScreenState>(find.byType(HomeScreen)).month.currentState!.toYear();
    await run(t, 220);
    await shot(t, 'b_mid');
    await run(t, 500);
    await shot(t, 'c_year');
    t.state<HomeScreenState>(find.byType(HomeScreen)).month.currentState!.toToday();
    await t.tap(l('All', 'Tous'));
    await run(t, 500);
    await shot(t, 'd_all');
    await t.tap(l('Insights', 'Statistiques'));
    await run(t, 300);
    await shot(t, 'e_fall');
    await run(t, 3200);
    await shot(t, 'e_insights');
    await t.dragFrom(const Offset(200, 690), const Offset(0, -500));
    await run(t, 500);
    await shot(t, 'f_insights2');
    await t.tap(l('Month', 'Mois'));
    await run(t, 500);
    await t.tap(find.text('Strava').hitTestable().first);
    await run(t, 200);
    await shot(t, 'g_open');
    await run(t, 1800);
    await shot(t, 'g_detail');
    await t.drag(find.byType(Scrollable).last, const Offset(0, -620));
    await run(t, 300);
    await shot(t, 'h_detail2');
    await t.tap(l('Mark as cancelled', 'Marquer comme résilié').first);
    await run(t, 1200);
    await shot(t, 'i_cancel');
    await t.tap(l('Mark as cancelled', 'Marquer comme résilié').last);
    await run(t, 260);
    await shot(t, 'j_snip');
    await run(t, 1000);
    await shot(t, 'j_saved');
    await run(t, 3000);
    await t.pumpWidget(const SizedBox());
  }, skip: dir == null);

  testWidgets('images : l\'ajout, l\'apparence d\'une pièce, les réglages, l\'avis', (t) async {
    usePhone(t, pixelRatio: 1.5);
    await loadFonts();
    final store = richStore(look: look, locale: locale);
    await t.pumpWidget(SubflipApp(store: store));
    await run(t, 300);
    await t.tap(l('Add a subscription', 'Ajouter un abonnement'));
    await run(t, 900);
    await shot(t, 'k_add');
    await t.tap(find.text('ChatGPT').hitTestable().first);
    await run(t, 1600);
    await shot(t, 'l_price0');
    for (final k in ['2', '0', '.', '5', '0']) {
      await t.tap(find.text(k == '.' && fr ? ',' : k).last);
      await run(t, 120);
    }
    await run(t, 300);
    await shot(t, 'm_price');
    await t.tap(l('Change icon and colour', 'Changer l’icône et la couleur'));
    await run(t, 900);
    await shot(t, 'n_look');
    await t.tap(l('Letter', 'Lettre'));
    await run(t, 1000);
    await shot(t, 'n_look2');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await run(t, 600);
    await t.tap(l('Add ChatGPT', 'Ajouter ChatGPT'));
    await run(t, 1000);
    await shot(t, 'o_drop');
    await run(t, 1500);
    await shot(t, 'o_added');
    await t.tap(l('Settings', 'Réglages'));
    await run(t, 900);
    await shot(t, 'p_settings');
    await t.tap(l('Payment reminders', 'Rappels de paiement'));
    await run(t, 500);
    await t.drag(find.byType(Scrollable).last, const Offset(0, -700));
    await run(t, 700);
    await shot(t, 'q_settings2');
    await t.drag(find.byType(Scrollable).last, const Offset(0, -900));
    await run(t, 700);
    await shot(t, 'r_settings3');
    await t.tap(l('Bug', 'Problème'));
    await run(t, 900);
    await shot(t, 's_feedback');
    await t.pumpWidget(const SizedBox());
  }, skip: dir == null);

  testWidgets('images : la présentation, puis la recherche dans un relevé', (t) async {
    usePhone(t, pixelRatio: 1.5);
    await loadFonts();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    L.use(locale);
    final store = AppStore(
      catalog: loadCatalog(),
      locale: locale,
      prefs: prefs,
      notifier: FakeNotifier(),
      pro: Pro(owned: true),
      clock: () => DateTime(2026, 12, 14, 9, 41),
    )..load();
    store.setLook(dark ? Look.dark : Look.light);
    await t.pumpWidget(SubflipApp(store: store));
    await run(t, 500);
    await shot(t, 'ia');
    await run(t, 700);
    await shot(t, 'ib');
    await run(t, 3000);
    await shot(t, 'ic');
    final i = t.state<IntroState>(find.byType(Intro));
    i.next();
    await run(t, 700);
    await shot(t, 'id');
    await run(t, 500);
    await shot(t, 'ie');
    await run(t, 1500);
    await shot(t, 'if');
    i.next();
    await run(t, 260);
    await shot(t, 'ig');
    await run(t, 600);
    await shot(t, 'ih');
    await t.tap(find.text(fr ? (dark ? 'Clair' : 'Sombre') : (dark ? 'Light' : 'Dark')).hitTestable());
    await run(t, 260);
    await shot(t, 'ii');
    await run(t, 700);
    await shot(t, 'ij');
    i.next();
    await run(t, 800);
    await shot(t, 'ik');
    i.next();
    await run(t, 800);
    await shot(t, 'il');
    i.leave(IntroExit.find);
    await run(t, 1500);
    await shot(t, 'im');
    await t.enterText(
      find.byType(TextField),
      'Oct 12 NETFLIX.COM 17.99\nNov 12 NETFLIX.COM 17.99\nDec 12 NETFLIX.COM 17.99\nDec 8 SPOTIFY P2A4 12.99\nDec 3 OPENAI *CHATGPT SUBSCR 20.00\nDec 2 APPLE.COM/BILL 2.99\nDec 2 GROCERY 45.10\nDec 1 Notion Labs 12.00',
    );
    await run(t, 200);
    await t.tap(l('Look for subscriptions', 'Chercher les abonnements'));
    await run(t, 1100);
    await shot(t, 'in');
    await run(t, 2000);
    await shot(t, 'io');
    await t.tap(find.bySemanticsLabel(RegExp('Go through|Passer les')));
    await run(t, 1500);
    await shot(t, 'ip');
    await t.tap(l('Add', 'Ajouter'));
    await run(t, 180);
    await shot(t, 'iq');
    await run(t, 1000);
    await t.tap(find.bySemanticsLabel(RegExp('Add all|Ajouter les')));
    await run(t, 2500);
    await shot(t, 'ir');
    await t.pumpWidget(const SizedBox());
  }, skip: dir == null);

  // La capture demandée par Apple pour vérifier l'achat : la feuille de Subflip Pro telle qu'un iPhone la montre
  // quand la version gratuite est pleine, à 1242 × 2688 pixels. À copier dans store/iap-review.png.
  testWidgets('capture : la feuille de Subflip Pro, pour la vérification de l\'achat par Apple', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      usePhone(tester, size: const Size(414, 896), pixelRatio: 3);
      await loadFonts();
      final pro = Pro(shop: FakeShop());
      await pro.start();
      final store = demoStore(pro: pro);
      await tester.pumpWidget(SubflipApp(store: store));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Add a subscription'));
      await tester.pumpAndSettle();
      expect(find.text(r'Unlock for $4.99'), findsOneWidget);
      expect(find.text('Yours on every iPhone and iPad signed in to your Apple account'), findsOneWidget);
      await shot(tester, 'iap_review');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }, skip: dir == null);
}
