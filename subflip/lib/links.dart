import 'package:flutter/widgets.dart';

/// Les liens qui ouvrent l'app depuis un widget. « subflip://pro » (le widget verrouillé) demande la feuille de
/// Subflip Pro ; tout autre lien ouvre simplement l'app.
///
/// À inscrire auprès de l'app avant qu'elle s'affiche ([WidgetsBinding.addObserver]) : sans cela, elle prendrait
/// le lien pour le nom d'un écran et empilerait un second écran d'accueil.
class Links with WidgetsBindingObserver {
  /// [initial] : le lien qui a lancé l'app, quand le téléphone le donne au démarrage (Android).
  Links({String? initial}) {
    if (initial != null) _take(Uri.tryParse(initial));
  }

  /// Augmente à chaque demande de la feuille de Subflip Pro.
  final proAsked = ValueNotifier<int>(0);

  void _take(Uri? uri) {
    if (uri != null && uri.scheme == 'subflip' && uri.host == 'pro') proAsked.value++;
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    _take(routeInformation.uri);
    return true;
  }
}
