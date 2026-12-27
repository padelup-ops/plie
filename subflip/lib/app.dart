import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'home.dart';
import 'l10n.dart';
import 'store.dart';

class SubflipApp extends StatelessWidget {
  const SubflipApp({super.key, required this.store, this.autoFlip = false});

  final AppStore store;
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
      home: Scaffold(
        backgroundColor: D.paper,
        resizeToAvoidBottomInset: false,
        body: HomeScreen(store: store, autoFlip: autoFlip),
      ),
    );
  }
}
