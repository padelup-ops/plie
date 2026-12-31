import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';

import 'pro.dart';

/// La boutique réelle : l'App Store sur iPhone, Google Play sur Android.
class StoreShop implements Shop {
  /// [store] : le module d'achat ; les tests en donnent un faux.
  StoreShop({InAppPurchase? store}) : _iap = store ?? InAppPurchase.instance {
    // À écouter dès l'ouverture : la boutique y rejoue les achats restés en suspens (approuvés plus tard,
    // interrompus par une fermeture de l'app).
    _iap.purchaseStream.listen(_updated, onError: (Object _) {});
  }

  /// Sur iPhone, l'appel d'achat ne revient qu'une fois la feuille refermée : le verdict suit aussitôt.
  static const _appleVerdict = Duration(seconds: 5);

  /// Sur Android, l'appel revient dès que la feuille s'ouvre : le verdict arrive quand elle se referme. Passé ce
  /// délai l'app cesse d'attendre ; un achat qui aboutirait plus tard débloque quand même Subflip Pro.
  static const _googleVerdict = Duration(minutes: 10);

  final InAppPurchase _iap;
  ProductDetails? _product;
  Completer<Purchase>? _buying;
  Completer<bool>? _restoring;

  @override
  void Function()? onOwned;

  Future<void> _updated(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      // Google Play annonce un achat annulé ou refusé sans nommer le produit : c'est celui qui est en cours.
      final unnamed = purchase.productID.isEmpty;
      if (!unnamed && purchase.productID != proProductId) continue;
      switch (purchase.status) {
        case PurchaseStatus.purchased || PurchaseStatus.restored:
          if (unnamed) {
            // Rien de nommé, rien d'acquis : l'app ira voir ce que le compte possède.
            _settle(Purchase.failed);
          } else {
            onOwned?.call();
            _settle(Purchase.owned);
            final restoring = _restoring;
            if (restoring != null && !restoring.isCompleted) restoring.complete(true);
          }
        case PurchaseStatus.pending:
          _settle(Purchase.pending);
        case PurchaseStatus.canceled:
          _settle(Purchase.cancelled);
        case PurchaseStatus.error:
          _settle(Purchase.failed);
      }
      // Dire à la boutique que l'achat est bien arrivé : sans cela Google le rembourse au bout de trois jours,
      // et Apple le représente à chaque ouverture.
      if (purchase.pendingCompletePurchase) {
        try {
          await _iap.completePurchase(purchase);
        } catch (_) {
          // La boutique le représentera à la prochaine ouverture.
        }
      }
    }
  }

  void _settle(Purchase result) {
    final buying = _buying;
    if (buying != null && !buying.isCompleted) buying.complete(result);
  }

  @override
  Future<String?> price() async {
    try {
      if (!await _iap.isAvailable()) return null;
      final response = await _iap.queryProductDetails({proProductId});
      for (final product in response.productDetails) {
        if (product.id == proProductId) {
          _product = product;
          return product.price;
        }
      }
    } catch (_) {
      // Pas de boutique sur ce téléphone, ou pas de réseau : pas de prix.
    }
    return null;
  }

  @override
  Future<Purchase> buy() async {
    final product = _product;
    if (product == null) return Purchase.failed;
    final running = _buying;
    if (running != null) return running.future;
    final done = _buying = Completer<Purchase>();
    try {
      final opened = await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: product));
      if (!opened) return Purchase.failed;
      final wait = defaultTargetPlatform == TargetPlatform.iOS ? _appleVerdict : _googleVerdict;
      return await done.future.timeout(wait, onTimeout: () => Purchase.cancelled);
    } catch (_) {
      // L'App Store refuse ainsi un produit déjà acheté dont la remise n'est pas terminée, ou un achat interdit.
      return Purchase.failed;
    } finally {
      _buying = null;
      if (!done.isCompleted) done.complete(Purchase.cancelled);
    }
  }

  @override
  Future<bool> restore({bool asked = false}) async {
    final running = _restoring;
    if (running != null) return running.future;
    final found = _restoring = Completer<bool>();
    try {
      if (asked && defaultTargetPlatform == TargetPlatform.iOS) {
        // Demandé par la personne : le téléphone revoit d'abord ses achats avec l'App Store, quitte à lui
        // demander de s'identifier. Sans cela il répond d'après ce qu'il sait déjà.
        try {
          await _iap.getPlatformAddition<InAppPurchaseStoreKitPlatformAddition>().sync();
        } catch (_) {
          // Identification refusée ou pas de réseau : on s'en tient à ce que le téléphone sait.
        }
      }
      await _iap.restorePurchases();
      // Les achats retrouvés arrivent par le flux des achats, juste après le retour de l'appel.
      return await found.future.timeout(const Duration(seconds: 2), onTimeout: () => false);
    } catch (_) {
      return false;
    } finally {
      _restoring = null;
      if (!found.isCompleted) found.complete(false);
    }
  }
}
