import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'catalog.dart';
import 'l10n.dart';
import 'links.dart';
import 'notifier.dart';
import 'pro.dart';
import 'shop.dart';
import 'store.dart';
import 'widget_data.dart';

/// Pour les captures (`--dart-define=DEMO=true`) : les abonnements et la date de la vidéo du concept,
/// en anglais et en dollars, sans rien lire ni écrire sur le téléphone, sans boutique ni rappels.
const _demo = bool.fromEnvironment('DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Un téléphone Android reste debout ; l'iPhone et l'iPad suivent ce que dit Info.plist (l'iPad et l'iPhone Duo
  // ouvert tournent).
  if (defaultTargetPlatform == TargetPlatform.android) {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final catalog = await Catalog.load(rootBundle);
  // Les liens des widgets : inscrits avant que l'app s'affiche, pour passer avant elle.
  final links = Links(initial: PlatformDispatcher.instance.defaultRouteName);
  WidgetsBinding.instance.addObserver(links);
  final AppStore store;
  if (_demo) {
    const locale = Locale('en', 'US');
    L.use(locale);
    var n = 0;
    store = AppStore(
      catalog: catalog,
      locale: locale,
      pro: Pro(owned: true),
      clock: () => DateTime(2026, 12, 17, 9, 41),
    );
    store.seed(AppStore.examples(2026, 11, () => 'demo-${n++}'));
  } else {
    final locale = PlatformDispatcher.instance.locale;
    L.use(locale);
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      // Sans stockage l'app marche quand même ; elle ne retiendra simplement rien.
    }
    Shop? shop;
    try {
      shop = StoreShop();
    } catch (_) {
      // Sans boutique sur ce téléphone, l'app reste à la version gratuite.
    }
    final pro = Pro(shop: shop, prefs: prefs);
    // Subflip Pro est relu tout de suite (les widgets en dépendent) ; le prix et un achat déjà fait arrivent
    // pendant que l'app s'affiche.
    pro.start();
    store = AppStore(
      catalog: catalog,
      locale: locale,
      prefs: prefs,
      notifier: LocalNotifier(),
      board: PhoneWidgetBoard(),
      pro: pro,
    )..load();
  }
  runApp(SubflipApp(store: store, links: links));
}
