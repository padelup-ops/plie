import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'add_page.dart';
import 'book.dart';
import 'design.dart';
import 'find_page.dart';
import 'home.dart';
import 'intro.dart';
import 'l10n.dart';
import 'links.dart';
import 'store.dart';
import 'theme.dart';

class SubflipApp extends StatefulWidget {
  const SubflipApp({super.key, required this.store, this.links});

  final AppStore store;

  /// Les liens des widgets ; sans eux, l'app s'ouvre toujours sur son écran.
  final Links? links;

  @override
  State<SubflipApp> createState() => _SubflipAppState();
}

class _SubflipAppState extends State<SubflipApp> with WidgetsBindingObserver {
  late final _desk = Desk(widget.store.today, intro: !widget.store.introSeen);

  bool get _night => switch (widget.store.look) {
    Look.light => false,
    Look.dark => true,
    Look.system => PlatformDispatcher.instance.platformBrightness == Brightness.dark,
  };

  @override
  void initState() {
    super.initState();
    D.dark = _night;
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_dress);
  }

  @override
  void dispose() {
    widget.store.removeListener(_dress);
    WidgetsBinding.instance.removeObserver(this);
    _desk.dispose();
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _dress();

  /// Les couleurs sont lues au dessin ([D]) : quand elles changent, tout l'arbre se redessine.
  void _dress() {
    if (D.dark == _night) return;
    D.dark = _night;
    void redo(Element element) {
      element.markNeedsBuild();
      element.visitChildren(redo);
    }

    (context as Element).visitChildren(redo);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final brightness = D.dark ? Brightness.dark : Brightness.light;
    final marks = D.dark ? Brightness.light : Brightness.dark;
    return MaterialApp(
      title: appName,
      navigatorKey: _desk.navigator,
      debugShowCheckedModeBanner: false,
      themeAnimationDuration: Duration.zero,
      theme: ThemeData(
        brightness: brightness,
        fontFamily: 'Inter',
        scaffoldBackgroundColor: D.paper,
        colorScheme: ColorScheme.fromSeed(
          seedColor: D.green,
          brightness: brightness,
        ).copyWith(primary: D.ink, surface: D.paper),
        splashFactory: NoSplash.splashFactory,
        highlightColor: const Color(0x00000000),
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: D.green,
          selectionColor: D.green.withValues(alpha: 0.25),
          selectionHandleColor: D.green,
        ),
      ),
      builder: (context, child) {
        // Un texte qui grandit avec le réglage du téléphone, sans casser la mise en page.
        final style = SystemUiOverlayStyle(
          statusBarColor: const Color(0x00000000),
          statusBarIconBrightness: marks,
          statusBarBrightness: brightness,
          systemNavigationBarColor: const Color(0x00000000),
          systemNavigationBarIconBrightness: marks,
        );
        final media = MediaQuery.of(context);
        // L'heure et la batterie sont posées sur le fond de l'app, pas sur la page ouverte : elles gardent sa
        // couleur même quand une fiche prend celle d'une marque.
        final apart = BookLayout(media.size, media.padding).wide || media.padding.left + media.padding.right > 0;
        return Stack(
          fit: StackFit.expand,
          children: [
            AnnotatedRegion<SystemUiOverlayStyle>(
              value: style,
              child: ThemeWipe(
                child: MediaQuery.withClampedTextScaling(
                  minScaleFactor: 1,
                  maxScaleFactor: 1.25,
                  child: BookFrame(store: widget.store, desk: _desk, child: child!),
                ),
              ),
            ),
            if (apart)
              IgnorePointer(
                child: AnnotatedRegion<SystemUiOverlayStyle>(value: style, child: const SizedBox.expand()),
              ),
          ],
        );
      },
      // Lancée par le lien d'un widget, l'app s'ouvre sur son écran comme d'habitude.
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/'),
          builder: (_) => _Root(store: widget.store, desk: _desk, links: widget.links),
        ),
      ],
      // Rien ne s'empile par son nom : les pages s'ouvrent depuis ce qu'on touche.
      onGenerateRoute: (_) => null,
    );
  }
}

/// L'écran de l'app, et par-dessus, au premier lancement, la présentation qui explique ce qu'elle fait.
class _Root extends StatefulWidget {
  const _Root({required this.store, required this.desk, required this.links});

  final AppStore store;
  final Desk desk;
  final Links? links;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  late bool _intro = !widget.store.introSeen;
  final _home = GlobalKey();

  void _done(IntroExit exit) {
    widget.store.finishIntro();
    setState(() => _intro = false);
    widget.desk.intro.value = false;
    switch (exit) {
      case IntroExit.add:
        openAdd(context, widget.store);
      case IntroExit.find:
        openFind(context, widget.store);
      case IntroExit.look:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: D.paper,
      resizeToAvoidBottomInset: false,
      // La clé garde l'écran tel quel quand la présentation s'en va.
      body: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            excluding: _intro,
            child: HomeScreen(key: _home, store: widget.store, desk: widget.desk, links: widget.links),
          ),
          if (_intro) Intro(store: widget.store, onDone: _done),
        ],
      ),
    );
  }
}
