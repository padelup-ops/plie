import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/catalog.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/store.dart';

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

/// L'app telle que la montre la vidéo du concept : le 17 décembre 2026, six abonnements, en dollars.
AppStore demoStore({Locale locale = const Locale('en', 'US'), bool empty = false}) {
  L.use(locale);
  var n = 0;
  final store = AppStore(catalog: loadCatalog(), locale: locale, clock: () => DateTime(2026, 12, 17, 9, 41));
  if (!empty) store.seed(AppStore.examples(2026, 11, () => 'demo-${n++}'));
  return store;
}

/// Un écran d'iPhone de 393 x 852 points, avec ses marges de sécurité.
void usePhone(WidgetTester tester, {double pixelRatio = 2, Size size = const Size(393, 852)}) {
  tester.view.devicePixelRatio = pixelRatio;
  tester.view.physicalSize = size * pixelRatio;
  tester.view.padding = FakeViewPadding(top: 59 * pixelRatio, bottom: 34 * pixelRatio);
  tester.view.viewPadding = FakeViewPadding(top: 59 * pixelRatio, bottom: 34 * pixelRatio);
  addTearDown(tester.view.reset);
}
