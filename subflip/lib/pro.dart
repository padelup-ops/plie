import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// L'identifiant de l'achat « Subflip Pro », le même sur l'App Store et sur Google Play.
const proProductId = 'com.padelup.subflip.pro';

/// Comment un achat s'est terminé.
enum Purchase {
  owned,

  /// En attente d'une approbation (achat d'un enfant, paiement différé) : il arrivera plus tard.
  pending,
  cancelled,
  failed,
}

/// La boutique du téléphone (App Store ou Google Play), vue par l'app. Les tests la remplacent par une fausse.
abstract class Shop {
  /// Appelé chaque fois que la boutique annonce que Subflip Pro est acquis : achat, achat retrouvé,
  /// achat approuvé après coup.
  set onOwned(void Function()? callback);

  /// Le prix de Subflip Pro comme la boutique l'écrit (« $4.99 », « 4,99 € »), ou null si elle ne répond pas
  /// ou ne connaît pas le produit.
  Future<String?> price();

  /// Ouvre la feuille d'achat de la boutique et rend ce qu'il en est sorti.
  Future<Purchase> buy();

  /// Redemande à la boutique ce que le compte possède ; vrai si Subflip Pro en fait partie.
  /// [asked] : la personne l'a demandé elle-même, le téléphone peut alors lui demander de s'identifier.
  Future<bool> restore({bool asked = false});
}

enum ProBusy { none, buying, restoring }

/// Ce que la feuille de Subflip Pro doit dire après un achat ou une restauration qui n'a pas abouti.
enum ProNote { pending, failed, notFound, unavailable }

/// Subflip Pro : un achat unique qui lève la limite de la version gratuite. L'état est gardé sur le téléphone,
/// et retrouvé auprès de la boutique après une réinstallation ou sur un autre téléphone.
class Pro extends ChangeNotifier {
  Pro({this._shop, this._prefs, this._owned = false});

  /// Le nombre d'abonnements que garde la version gratuite.
  static const freeLimit = 5;
  static const _key = 'subflip.pro.v1';

  final Shop? _shop;
  final SharedPreferences? _prefs;
  bool _owned;
  String? _price;
  ProBusy _busy = ProBusy.none;
  ProNote? _note;
  bool _started = false;

  bool get owned => _owned;

  /// Le prix à afficher sur le bouton, ou null tant que la boutique n'a pas répondu.
  String? get price => _price;
  ProBusy get busy => _busy;
  ProNote? get note => _note;

  /// Vrai s'il reste de la place pour un abonnement de plus, quand on en a déjà [count].
  bool canAdd(int count) => _owned || count < freeLimit;

  /// À l'ouverture de l'app : relit l'état gardé, demande le prix, et revoit avec la boutique, sans rien
  /// demander à la personne, ce que le compte possède. Un achat déjà fait est ainsi retrouvé, et un achat resté
  /// en suspens (l'app fermée avant que la boutique en soit avertie) est terminé.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    if (_prefs?.getBool(_key) == true) _owned = true;
    final shop = _shop;
    if (shop == null) return;
    shop.onOwned = _unlocked;
    _price = await shop.price();
    notifyListeners();
    if (await shop.restore()) _unlocked();
  }

  void _unlocked() {
    _note = null;
    if (_owned) return;
    _owned = true;
    _prefs?.setBool(_key, true);
    notifyListeners();
  }

  /// Redemande le prix si la boutique n'avait pas répondu (pas de réseau à l'ouverture de l'app).
  Future<void> refresh() async {
    final shop = _shop;
    if (shop == null || _price != null) return;
    _price = await shop.price();
    if (_price != null) notifyListeners();
  }

  /// Oublie le message du dernier essai (à l'ouverture de la feuille).
  void clearNote() => _note = null;

  Future<void> buy() async {
    if (_owned || _busy != ProBusy.none) return;
    _busy = ProBusy.buying;
    _note = null;
    notifyListeners();
    try {
      final shop = _shop;
      _price ??= await shop?.price();
      if (shop == null || _price == null) {
        _note = ProNote.unavailable;
        return;
      }
      switch (await shop.buy()) {
        case Purchase.owned:
          _unlocked();
        case Purchase.pending:
          _note = ProNote.pending;
        case Purchase.cancelled:
          break;
        case Purchase.failed:
          // La boutique refuse de vendre deux fois le même achat : on regarde si le compte l'a déjà.
          if (await shop.restore()) {
            _unlocked();
          } else {
            _note = ProNote.failed;
          }
      }
    } finally {
      _busy = ProBusy.none;
      notifyListeners();
    }
  }

  Future<void> restore() async {
    if (_busy != ProBusy.none) return;
    _busy = ProBusy.restoring;
    _note = null;
    notifyListeners();
    try {
      final shop = _shop;
      if (shop == null) {
        _note = ProNote.unavailable;
      } else if (await shop.restore(asked: true)) {
        _unlocked();
      } else if (!_owned) {
        _note = ProNote.notFound;
      }
    } finally {
      _busy = ProBusy.none;
      notifyListeners();
    }
  }
}
