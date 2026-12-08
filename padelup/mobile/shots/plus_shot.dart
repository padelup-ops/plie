// Capture de l'écran PadelUp+ pour la vérification d'Apple (App Store Connect, abonnements).
// Copié dans lib/ de l'app au moment de la capture, compilé à part (-t lib/plus_shot.dart) : jamais dans l'app publiée.
// Prix d'exemple (ceux des abonnements créés sur App Store Connect), sans StoreKit ni serveur.
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:padel_up/core/theme/app_theme.dart';
import 'package:padel_up/features/plus/padelup_plus.dart';
import 'package:padel_up/features/plus/plus_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR', null);
  // ignore: invalid_use_of_visible_for_testing_member
  PadelUpPlus.platformOverride = false;
  PadelUpPlus.instance.products = [
    ProductDetails(
        id: 'padelup.plus.annuel',
        title: 'PadelUp+ à l\'année',
        description: 'La réservation auto, sans limite',
        price: '39,99 €',
        rawPrice: 39.99,
        currencyCode: 'EUR',
        currencySymbol: '€'),
    ProductDetails(
        id: 'padelup.plus.mensuel',
        title: 'PadelUp+ au mois',
        description: 'La réservation auto, sans limite',
        price: '4,99 €',
        rawPrice: 4.99,
        currencyCode: 'EUR',
        currencySymbol: '€'),
  ];
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.lightTheme,
    home: const PlusScreen(reason: 'Tes 3 réservations auto offertes sont utilisées.'),
  ));
}
