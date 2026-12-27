import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/app.dart';
import 'package:subflip/catalog.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/links.dart';
import 'package:subflip/pro.dart';
import 'package:subflip/reminders.dart';
import 'package:subflip/store.dart';
import 'package:subflip/widget_data.dart';

/// Charge la police de l'app : sans elle les tests dessinent des rectangles à la place des lettres.
Future<void> loadFonts() async {
  final loader = FontLoader('Inter');
  for (final name in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final bytes = File('assets/fonts/Inter-$name.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

Catalog loadCatalog() => Catalog.parse(File('assets/catalog.json').readAsStringSync());

/// L'app telle que la montre la vidéo du concept : le 17 décembre 2026 à 9 h 41, six abonnements, en dollars.
/// Sans [pro], Subflip Pro est débloqué (aucune limite) ; sans [notifier], l'app n'a pas de rappels ;
/// sans [board], pas de widgets.
AppStore demoStore({
  Locale locale = const Locale('en', 'US'),
  bool empty = false,
  Pro? pro,
  Notifier? notifier,
  WidgetBoard? board,
  DateTime Function()? clock,
}) {
  L.use(locale);
  var n = 0;
  final store = AppStore(
    catalog: loadCatalog(),
    locale: locale,
    pro: pro ?? Pro(owned: true),
    notifier: notifier,
    board: board,
    clock: clock ?? () => DateTime(2026, 12, 17, 9, 41),
  );
  if (!empty) store.seed(AppStore.examples(2026, 11, () => 'demo-${n++}'));
  return store;
}

/// Lance l'app sur un écran de téléphone, avec les abonnements de la vidéo (ou aucun).
Future<AppStore> start(
  WidgetTester tester, {
  Locale locale = const Locale('en', 'US'),
  bool empty = false,
  Pro? pro,
  Notifier? notifier,
  Links? links,
}) async {
  usePhone(tester);
  final store = demoStore(locale: locale, empty: empty, pro: pro, notifier: notifier);
  await tester.pumpWidget(SubflipApp(store: store, links: links));
  await tester.pump();
  return store;
}

/// Avec SHOTS_DIR=/chemin et --update-goldens, laisse une image de l'écran dans ce dossier.
Future<void> snap(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS_DIR'];
  if (dir == null) return;
  await expectLater(find.byType(SubflipApp), matchesGoldenFile(Uri.file('$dir/$name.png')));
}

/// Une boutique de test : elle répond ce qu'on lui a dit de répondre, et compte ce qu'on lui demande.
class FakeShop implements Shop {
  FakeShop({this.priceText = r'$4.99', this.outcome = Purchase.owned, this.has = false});

  /// Le prix annoncé ; null pour une boutique qui ne répond pas.
  String? priceText;

  /// Ce que donne un achat.
  Purchase outcome;

  /// Vrai si le compte possède déjà Subflip Pro.
  bool has;
  int buys = 0;
  int restores = 0;
  int asked = 0;

  @override
  void Function()? onOwned;

  @override
  Future<String?> price() async => priceText;

  @override
  Future<Purchase> buy() async {
    buys++;
    return outcome;
  }

  @override
  Future<bool> restore({bool asked = false}) async {
    restores++;
    if (asked) this.asked++;
    return has;
  }
}

/// Des notifications de test : elles gardent ce que l'app pose.
class FakeNotifier implements Notifier {
  FakeNotifier({this.grant = true});

  /// Vrai si le téléphone permet les notifications.
  bool grant;
  int requests = 0;
  int opened = 0;
  final posts = <List<Reminder>>[];

  /// Les rappels en place : les derniers posés.
  List<Reminder> get posted => posts.isEmpty ? const [] : posts.last;

  @override
  Future<bool> request() async {
    requests++;
    return grant;
  }

  @override
  Future<bool> allowed() async => grant;

  @override
  Future<void> openSettings() async => opened++;

  @override
  Future<void> replace(List<Reminder> reminders) async => posts.add(reminders);
}

/// Un écran d'accueil de test : il garde ce que l'app donne à ses widgets.
class FakeBoard implements WidgetBoard {
  final posts = <String>[];

  /// Ce que les widgets affichent : la dernière fiche reçue.
  String get shown => posts.last;

  @override
  Future<void> publish(String snapshot) async => posts.add(snapshot);
}

/// Un écran d'iPhone de 393 x 852 points, avec ses marges de sécurité.
void usePhone(WidgetTester tester, {double pixelRatio = 2, Size size = const Size(393, 852)}) {
  tester.view.devicePixelRatio = pixelRatio;
  tester.view.physicalSize = size * pixelRatio;
  tester.view.padding = FakeViewPadding(top: 59 * pixelRatio, bottom: 34 * pixelRatio);
  tester.view.viewPadding = FakeViewPadding(top: 59 * pixelRatio, bottom: 34 * pixelRatio);
  addTearDown(tester.view.reset);
}
