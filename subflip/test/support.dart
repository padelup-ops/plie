import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/app.dart';
import 'package:subflip/catalog.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/links.dart';
import 'package:subflip/model.dart';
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
  // Les icônes viennent de Flutter lui-même.
  final flutter = Platform.environment['FLUTTER_ROOT'] ?? '/opt/sdk/flutter';
  final icons = File('$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (!icons.existsSync()) return;
  await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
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

/// Douze abonnements variés, le 14 décembre 2026 : de quoi remplir chaque écran.
AppStore richStore({Look look = Look.light, Locale locale = const Locale('en', 'US'), Notifier? notifier, Pro? pro}) {
  final store = demoStore(
    locale: locale,
    empty: true,
    notifier: notifier ?? FakeNotifier(),
    pro: pro,
    clock: () => DateTime(2026, 12, 14, 9, 41),
  );
  Subscription sub(String id, String name, int cents, DateTime start, [CycleUnit unit = CycleUnit.month]) =>
      Subscription(id: id, name: name, serviceId: id, cents: cents, start: start, unit: unit);
  store.seed([
    sub('netflix', 'Netflix', 1799, day(2025, 3, 5)),
    sub('spotify', 'Spotify', 1299, day(2024, 6, 8)),
    sub('claude', 'Claude', 2000, day(2026, 1, 4)),
    sub('strava', 'Strava', 1199, day(2025, 9, 17)),
    sub('playstation', 'PlayStation Plus', 1799, day(2025, 4, 20)),
    sub('figma', 'Figma', 1600, day(2025, 2, 23)),
    sub('duolingo', 'Duolingo', 1299, day(2026, 2, 23)),
    sub('youtube', 'YouTube Premium', 1399, day(2024, 11, 26)),
    sub('adobe', 'Adobe Creative Cloud', 2299, day(2025, 1, 28)),
    sub('icloud', 'iCloud+', 299, day(2023, 5, 2)),
    sub('notion', 'Notion', 1200, day(2025, 8, 5)),
    sub('amazonprime', 'Amazon Prime', 13900, day(2025, 7, 9), CycleUnit.year),
  ]);
  store.setLook(look);
  return store;
}

/// Laisse passer du temps image par image, comme sur un téléphone.
Future<void> run(WidgetTester tester, int milliseconds) async {
  for (var t = 0; t < milliseconds; t += 20) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Le jour [d] du mois affiché, tel que VoiceOver le lit et le touche.
Finder dayCell(String date) => find.bySemanticsLabel(RegExp('^${RegExp.escape(date)}'));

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
class FakeBoard extends WidgetBoard {
  final posts = <String>[];
  final watch = <String>[];

  /// Ce que les widgets affichent : la dernière fiche reçue.
  String get shown => posts.last;

  @override
  Future<void> publish(String snapshot) async => posts.add(snapshot);

  @override
  Future<void> publishWatch(String snapshot) async => watch.add(snapshot);
}

/// L'iPhone Duo, fermé et ouvert : la taille de ses écrans et leurs marges (mesurées sur le simulateur d'iOS 27.1).
/// La colonne de l'heure et de la caméra prend 84 points sur le côté.
const duoClosed = (Size(466, 678), EdgeInsets.only(right: 84, bottom: 34));
const duoOpen = (Size(951, 669), EdgeInsets.only(right: 84, bottom: 34));
const duoOpenTall = (Size(669, 951), EdgeInsets.only(top: 82, bottom: 34));

/// Un écran d'iPhone de 393 x 852 points, avec ses marges de sécurité.
void usePhone(
  WidgetTester tester, {
  double pixelRatio = 2,
  Size size = const Size(393, 852),
  EdgeInsets safe = const EdgeInsets.only(top: 59, bottom: 34),
}) {
  tester.view.devicePixelRatio = pixelRatio;
  tester.view.physicalSize = size * pixelRatio;
  final padding = FakeViewPadding(
    left: safe.left * pixelRatio,
    top: safe.top * pixelRatio,
    right: safe.right * pixelRatio,
    bottom: safe.bottom * pixelRatio,
  );
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
}
