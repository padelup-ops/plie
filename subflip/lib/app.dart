import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'home.dart';
import 'intro.dart';
import 'l10n.dart';
import 'links.dart';
import 'store.dart';

class SubflipApp extends StatelessWidget {
  const SubflipApp({super.key, required this.store, this.links, this.autoFlip = false});

  final AppStore store;

  /// Les liens des widgets ; sans eux, l'app s'ouvre toujours sur son écran.
  final Links? links;
  final bool autoFlip;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        fontFamily: 'Inter',
        scaffoldBackgroundColor: D.paper,
        colorScheme: ColorScheme.fromSeed(
          seedColor: D.ink,
          brightness: Brightness.light,
        ).copyWith(primary: D.ink, surface: D.paper),
        splashFactory: NoSplash.splashFactory,
        highlightColor: const Color(0x00000000),
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: D.ink,
          selectionColor: Color(0x33191919),
          selectionHandleColor: D.ink,
        ),
      ),
      builder: (context, child) {
        // L'app est claire, comme le concept : icônes sombres dans la barre d'état, et un texte qui grandit
        // avec le réglage du téléphone sans casser la mise en page.
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Color(0x00000000),
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
            systemNavigationBarColor: Color(0x00000000),
            systemNavigationBarIconBrightness: Brightness.dark,
          ),
          child: MediaQuery.withClampedTextScaling(minScaleFactor: 1, maxScaleFactor: 1.25, child: child!),
        );
      },
      // L'app n'a qu'un écran : lancée par le lien d'un widget, elle s'ouvre dessus comme d'habitude.
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/'),
          builder: (_) => Scaffold(
            backgroundColor: D.paper,
            resizeToAvoidBottomInset: false,
            body: _Root(store: store, links: links, autoFlip: autoFlip),
          ),
        ),
      ],
      // Rien d'autre ne s'empile par son nom (les panneaux s'ouvrent par-dessus l'écran).
      onGenerateRoute: (_) => null,
    );
  }
}

/// L'écran de l'app, et par-dessus, au premier lancement, la présentation qui explique ce qu'elle fait.
class _Root extends StatefulWidget {
  const _Root({required this.store, required this.links, required this.autoFlip});

  final AppStore store;
  final Links? links;
  final bool autoFlip;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  late bool _intro = !widget.store.introSeen;
  final _home = GlobalKey();

  void _done() {
    widget.store.finishIntro();
    setState(() => _intro = false);
  }

  @override
  Widget build(BuildContext context) {
    // La clé garde l'écran tel quel quand la présentation s'en va.
    final home = HomeScreen(key: _home, store: widget.store, links: widget.links, autoFlip: widget.autoFlip);
    if (!_intro) return home;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(child: home),
        Intro(catalog: widget.store.catalog, locale: widget.store.locale, today: widget.store.today, onDone: _done),
      ],
    );
  }
}
