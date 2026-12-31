// La boutique réelle (lib/shop.dart) face à un faux module d'achat qui se comporte comme l'App Store, puis
// comme Google Play : ce que l'app comprend d'un achat réussi, annulé, refusé, en attente, retrouvé.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart'
    show InAppPurchasePlatformAddition;
import 'package:subflip/pro.dart';
import 'package:subflip/shop.dart';

PurchaseDetails event(PurchaseStatus status, {String product = proProductId, bool toComplete = false}) {
  return PurchaseDetails(
    purchaseID: product.isEmpty ? '' : 'p1',
    productID: product,
    status: status,
    transactionDate: null,
    verificationData: PurchaseVerificationData(localVerificationData: '', serverVerificationData: '', source: 'test'),
  )..pendingCompletePurchase = toComplete;
}

/// Un faux module d'achat : on décide de ce que la boutique répond et de ce qu'elle annonce.
class FakeStore implements InAppPurchase {
  final _events = StreamController<List<PurchaseDetails>>.broadcast(sync: true);
  bool available = true;
  bool known = true;

  /// Ce que fait la boutique quand on lui demande d'acheter ; rend vrai si la feuille d'achat s'est ouverte.
  Future<bool> Function() onBuy = () async => true;

  /// Ce que le compte possède déjà, annoncé quand on le redemande.
  List<PurchaseDetails> owned = [];
  final completed = <PurchaseDetails>[];
  int buys = 0;
  int restores = 0;
  int syncs = 0;

  void announce(PurchaseDetails details) => _events.add([details]);

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _events.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers) async {
    return ProductDetailsResponse(
      productDetails: [
        if (known)
          ProductDetails(
            id: proProductId,
            title: 'Subflip Pro',
            description: 'Unlimited subscriptions',
            price: r'$4.99',
            rawPrice: 4.99,
            currencyCode: 'USD',
          ),
      ],
      notFoundIDs: [if (!known) ...identifiers],
    );
  }

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) {
    buys++;
    return onBuy();
  }

  @override
  Future<bool> buyConsumable({required PurchaseParam purchaseParam, bool autoConsume = true}) {
    throw UnimplementedError();
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async => completed.add(purchase);

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restores++;
    if (owned.isNotEmpty) _events.add(owned);
  }

  @override
  Future<String> countryCode() async => 'US';

  @override
  T getPlatformAddition<T extends InAppPurchasePlatformAddition?>() {
    // Seul l'iPhone revoit ses achats avec l'App Store avant de répondre ; ce faux module n'a pas ce supplément.
    syncs++;
    throw UnimplementedError();
  }
}

void main() {
  late FakeStore store;
  late StoreShop shop;
  var unlocked = 0;

  void on(TargetPlatform platform) {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }

  setUp(() {
    store = FakeStore();
    shop = StoreShop(store: store)..onOwned = () => unlocked++;
    unlocked = 0;
  });

  group('le prix', () {
    test('celui que la boutique écrit', () async {
      expect(await shop.price(), r'$4.99');
    });

    test('aucun quand la boutique ne répond pas, ne connaît pas le produit, ou échoue', () async {
      store.available = false;
      expect(await shop.price(), isNull);
      store
        ..available = true
        ..known = false;
      expect(await shop.price(), isNull);
      // Sans prix, il n'y a rien à acheter : la boutique n'est même pas sollicitée.
      expect(await shop.buy(), Purchase.failed);
      expect(store.buys, 0);
    });
  });

  group('comme l\'App Store', () {
    // L'appel d'achat ne revient qu'une fois la feuille refermée ; l'annonce du résultat l'accompagne.
    testWidgets('achat réussi : débloqué, et la boutique est avertie que l\'achat est arrivé', (tester) async {
      on(TargetPlatform.iOS);
      await shop.price();
      store.onBuy = () async {
        store.announce(event(PurchaseStatus.purchased, toComplete: true));
        return true;
      };
      expect(await shop.buy(), Purchase.owned);
      expect(unlocked, 1);
      expect(store.completed, hasLength(1));
    });

    testWidgets('l\'annonce arrive un instant après le retour de l\'appel : elle est attendue', (tester) async {
      on(TargetPlatform.iOS);
      await shop.price();
      final result = shop.buy();
      await tester.pump(const Duration(milliseconds: 300));
      store.announce(event(PurchaseStatus.purchased));
      expect(await result, Purchase.owned);
    });

    testWidgets('achat annulé, ou feuille refermée sans rien annoncer : rien ne change', (tester) async {
      on(TargetPlatform.iOS);
      await shop.price();
      store.onBuy = () async {
        store.announce(event(PurchaseStatus.canceled));
        return true;
      };
      expect(await shop.buy(), Purchase.cancelled);
      store.onBuy = () async => true;
      final silent = shop.buy();
      await tester.pump(const Duration(seconds: 6));
      expect(await silent, Purchase.cancelled);
      expect(unlocked, 0);
      // L'app n'attend plus rien : un nouvel essai repart de zéro.
      store.onBuy = () async {
        store.announce(event(PurchaseStatus.purchased));
        return true;
      };
      expect(await shop.buy(), Purchase.owned);
    });

    testWidgets('achat en attente d\'approbation, approuvé plus tard : débloqué à ce moment-là', (tester) async {
      on(TargetPlatform.iOS);
      await shop.price();
      store.onBuy = () async {
        store.announce(event(PurchaseStatus.pending));
        return true;
      };
      expect(await shop.buy(), Purchase.pending);
      expect(unlocked, 0);
      store.announce(event(PurchaseStatus.purchased, toComplete: true));
      await tester.pump();
      expect(unlocked, 1);
      expect(store.completed, hasLength(1));
    });

    testWidgets('achat refusé par l\'App Store (déjà acheté, achats interdits) : un échec, pas un blocage', (
      tester,
    ) async {
      on(TargetPlatform.iOS);
      await shop.price();
      store.onBuy = () async => throw PlatformException(code: 'storekit_duplicate_product_object');
      expect(await shop.buy(), Purchase.failed);
      expect(unlocked, 0);
    });

    testWidgets('« Restaurer » revoit d\'abord les achats avec l\'App Store ; à l\'ouverture, non', (tester) async {
      on(TargetPlatform.iOS);
      store.owned = [event(PurchaseStatus.restored, toComplete: true)];
      expect(await shop.restore(), isTrue);
      expect(store.syncs, 0);
      expect(await shop.restore(asked: true), isTrue);
      expect(store.syncs, 1);
      expect(store.restores, 2);
      expect(unlocked, 2);
      expect(store.completed, hasLength(2));
    });
  });

  group('comme Google Play', () {
    // L'appel d'achat revient dès que la feuille s'ouvre ; le résultat est annoncé quand elle se referme.
    testWidgets('achat réussi : débloqué, et l\'achat est confirmé à Google', (tester) async {
      on(TargetPlatform.android);
      await shop.price();
      final result = shop.buy();
      await tester.pump(const Duration(seconds: 40));
      store.announce(event(PurchaseStatus.purchased, toComplete: true));
      expect(await result, Purchase.owned);
      expect(unlocked, 1);
      expect(store.completed, hasLength(1));
    });

    testWidgets('achat annulé : Google l\'annonce sans nommer le produit, et l\'app cesse d\'attendre', (tester) async {
      on(TargetPlatform.android);
      await shop.price();
      final result = shop.buy();
      await tester.pump(const Duration(seconds: 3));
      store.announce(event(PurchaseStatus.canceled, product: ''));
      expect(await result, Purchase.cancelled);
      expect(unlocked, 0);
    });

    testWidgets('achat refusé (déjà acheté, carte refusée) : annoncé sans nom lui aussi', (tester) async {
      on(TargetPlatform.android);
      await shop.price();
      final result = shop.buy();
      await tester.pump(const Duration(seconds: 3));
      store.announce(event(PurchaseStatus.error, product: ''));
      expect(await result, Purchase.failed);
      // Une annonce « acheté » sans produit ne débloque rien.
      final odd = shop.buy();
      await tester.pump(const Duration(seconds: 1));
      store.announce(event(PurchaseStatus.purchased, product: ''));
      expect(await odd, Purchase.failed);
      expect(unlocked, 0);
    });

    testWidgets('la feuille d\'achat ne s\'ouvre pas : un échec', (tester) async {
      on(TargetPlatform.android);
      await shop.price();
      store.onBuy = () async => false;
      expect(await shop.buy(), Purchase.failed);
    });

    testWidgets('paiement différé : en attente, puis débloqué quand il aboutit', (tester) async {
      on(TargetPlatform.android);
      await shop.price();
      final result = shop.buy();
      await tester.pump(const Duration(seconds: 3));
      store.announce(event(PurchaseStatus.pending));
      expect(await result, Purchase.pending);
      store.announce(event(PurchaseStatus.purchased, toComplete: true));
      await tester.pump();
      expect(unlocked, 1);
      expect(store.completed, hasLength(1));
    });

    testWidgets('aucune annonce au bout de dix minutes : l\'app cesse d\'attendre, et un achat tardif compte', (
      tester,
    ) async {
      on(TargetPlatform.android);
      await shop.price();
      final result = shop.buy();
      await tester.pump(const Duration(minutes: 11));
      expect(await result, Purchase.cancelled);
      store.announce(event(PurchaseStatus.purchased));
      await tester.pump();
      expect(unlocked, 1);
    });

    testWidgets('achat déjà fait avec ce compte : retrouvé sans rien demander, et confirmé s\'il ne l\'était pas', (
      tester,
    ) async {
      on(TargetPlatform.android);
      store.owned = [event(PurchaseStatus.restored, toComplete: true)];
      expect(await shop.restore(asked: true), isTrue);
      expect(store.syncs, 0);
      expect(unlocked, 1);
      expect(store.completed, hasLength(1));
    });

    testWidgets('rien à retrouver : non, après deux secondes d\'attente', (tester) async {
      on(TargetPlatform.android);
      final result = shop.restore();
      // Demandé deux fois de suite : une seule question à la boutique.
      final again = shop.restore();
      await tester.pump(const Duration(seconds: 3));
      expect(await result, isFalse);
      expect(await again, isFalse);
      expect(store.restores, 1);
    });
  });

  testWidgets('les achats d\'un autre produit sont ignorés', (tester) async {
    await shop.price();
    store.announce(event(PurchaseStatus.purchased, product: 'com.example.other'));
    store.owned = [event(PurchaseStatus.restored, product: 'com.example.other')];
    final result = shop.restore();
    await tester.pump(const Duration(seconds: 3));
    expect(await result, isFalse);
    expect(unlocked, 0);
  });

  testWidgets('du module d\'achat jusqu\'à Subflip Pro : achat annulé puis réussi sur Android', (tester) async {
    on(TargetPlatform.android);
    final pro = Pro(shop: shop);
    await tester.runAsync(() async {});
    final starting = pro.start();
    await tester.pump(const Duration(seconds: 3));
    await starting;
    expect(pro.price, r'$4.99');
    expect(pro.owned, isFalse);

    final cancelled = pro.buy();
    await tester.pump(const Duration(seconds: 2));
    expect(pro.busy, ProBusy.buying);
    store.announce(event(PurchaseStatus.canceled, product: ''));
    await cancelled;
    expect(pro.busy, ProBusy.none);
    expect(pro.note, isNull);
    expect(pro.owned, isFalse);

    final bought = pro.buy();
    await tester.pump(const Duration(seconds: 2));
    store.announce(event(PurchaseStatus.purchased, toComplete: true));
    await bought;
    expect(pro.owned, isTrue);
    expect(pro.busy, ProBusy.none);
  });

  testWidgets('du module d\'achat jusqu\'à Subflip Pro : « déjà acheté » sur Android retrouve l\'achat', (
    tester,
  ) async {
    on(TargetPlatform.android);
    final pro = Pro(shop: shop);
    final starting = pro.start();
    await tester.pump(const Duration(seconds: 3));
    await starting;
    // Le compte possède l'achat, mais l'app ne le sait pas encore (réinstallation sans réseau à l'ouverture).
    store.owned = [event(PurchaseStatus.restored)];
    final result = pro.buy();
    await tester.pump(const Duration(seconds: 1));
    store.announce(event(PurchaseStatus.error, product: ''));
    await tester.pump(const Duration(seconds: 3));
    await result;
    expect(pro.owned, isTrue);
    expect(pro.note, isNull);
  });
}
