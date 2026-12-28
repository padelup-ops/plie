import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'month_tab.dart';
import 'store.dart';
import 'widgets.dart';

/// Ce que les deux pages du livre partagent : le calendrier, le mois qu'il montre, et ce qui s'ouvre à droite.
class Desk {
  Desk(DateTime today, {bool intro = false})
    : shown = ValueNotifier(today.year * 12 + today.month - 1),
      intro = ValueNotifier(intro);

  /// Le calendrier. Il passe d'une page à l'autre sans rien perdre quand la fenêtre change de taille.
  final calendar = GlobalKey<MonthTabState>();
  final navigator = GlobalKey<NavigatorState>();

  /// Le mois affiché (année x 12 + mois, janvier = 0).
  final ValueNotifier<int> shown;

  /// La présentation est à l'écran : le calendrier attend.
  final ValueNotifier<bool> intro;

  void dispose() {
    shown.dispose();
    intro.dispose();
  }
}

/// Comment la fenêtre se partage.
///
/// Étroite (iPhone, iPhone Duo fermé, app en fenêtre sur iPad) : une seule page. Large (iPad, iPhone Duo
/// ouvert) : un livre, le calendrier à gauche et tout le reste à droite, coupé juste au milieu, là où l'iPhone Duo
/// se plie.
class Book extends InheritedWidget {
  const Book({super.key, required this.wide, required this.desk, required super.child});

  final bool wide;
  final Desk desk;

  static Book? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Book>();

  static bool isWide(BuildContext context) => maybeOf(context)?.wide ?? false;

  /// D'où ouvrir une page : la page de droite, même quand on touche le calendrier, qui est hors d'elle.
  static BuildContext pageOf(BuildContext context) {
    final book = context.getInheritedWidgetOfExactType<Book>();
    return (book != null && book.wide ? book.desk.navigator.currentContext : null) ?? context;
  }

  @override
  bool updateShouldNotify(Book old) => old.wide != wide || old.desk != desk;
}

/// Les mesures du partage, pour une fenêtre et ses marges.
class BookLayout {
  BookLayout(Size window, EdgeInsets safe) {
    final free = window.width - safe.left - safe.right;
    wide = free >= minWide && window.height >= 480;
    // Sur un grand iPad, tout grossit un peu plutôt que de s'étirer.
    scale = wide ? math.min(window.width / 2 / 480, window.height / 760).clamp(1.0, 1.35) : 1;
    size = window / scale;
    final edges = safe / scale;
    final top = wide ? edges.top : 0.0;
    right = Rect.fromLTRB(wide ? size.width / 2 : edges.left, top, size.width - edges.right, size.height);
    left = wide ? Rect.fromLTRB(edges.left, top, size.width / 2, size.height) : null;
  }

  static const minWide = 640.0;

  late final bool wide;
  late final double scale;

  /// La fenêtre, à l'échelle où l'app se dessine.
  late final Size size;

  /// La page du calendrier, et celle où tout s'ouvre (la seule quand la fenêtre est étroite).
  late final Rect? left;
  late final Rect right;
}

/// Pose l'app dans la fenêtre : [child], qui navigue de page en page, et le calendrier à côté quand il y a la place.
///
/// Les marges de côté (la colonne de l'heure et de la caméra de l'iPhone Duo) restent vides, de la couleur du fond.
class BookFrame extends StatelessWidget {
  const BookFrame({super.key, required this.store, required this.desk, required this.child});

  final AppStore store;
  final Desk desk;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final at = BookLayout(media.size, media.padding);
    MediaQueryData page(Rect rect) => media.copyWith(
      size: rect.size,
      padding: EdgeInsets.only(top: at.wide ? 0 : media.padding.top, bottom: media.padding.bottom / at.scale),
      viewPadding: EdgeInsets.only(
        top: at.wide ? 0 : media.viewPadding.top,
        bottom: media.viewPadding.bottom / at.scale,
      ),
      viewInsets: EdgeInsets.only(bottom: media.viewInsets.bottom / at.scale),
    );
    return Book(
      wide: at.wide,
      desk: desk,
      child: ColoredBox(
        color: D.paper,
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox.fromSize(
            size: at.size,
            child: Stack(
              children: [
                if (at.left case final left?) ...[
                  Positioned.fromRect(
                    key: const ValueKey('left'),
                    rect: left,
                    child: MediaQuery(
                      data: page(left),
                      child: _CalendarPage(store: store, desk: desk),
                    ),
                  ),
                ],
                Positioned.fromRect(
                  key: const ValueKey('right'),
                  rect: at.right,
                  child: MediaQuery(
                    data: page(at.right),
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(at.wide ? 26 : 0)),
                      // La page ne déborde pas dans la bande latérale du Duo fermé.
                      clipBehavior: at.right.size == at.size ? Clip.none : Clip.antiAlias,
                      // Une page ouverte masque pour VoiceOver ce qu'elle recouvre : pas le calendrier d'à côté.
                      child: Semantics(container: true, child: child),
                    ),
                  ),
                ),
                if (at.left case final left?)
                  Positioned(
                    key: const ValueKey('fold'),
                    left: left.right - 0.5,
                    top: left.top,
                    bottom: 0,
                    width: 1,
                    child: IgnorePointer(child: ColoredBox(color: D.line)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La page de gauche : le calendrier, sous le nom de l'app.
class _CalendarPage extends StatelessWidget {
  const _CalendarPage({required this.store, required this.desk});

  final AppStore store;
  final Desk desk;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: desk.intro,
      builder: (context, waiting, child) => IgnorePointer(
        ignoring: waiting,
        child: ExcludeSemantics(
          excluding: waiting,
          child: AnimatedOpacity(
            opacity: waiting ? 0.35 : 1,
            duration: const Duration(milliseconds: 500),
            child: child,
          ),
        ),
      ),
      child: Material(
        color: D.paper,
        child: Stack(
          children: [
            Positioned.fill(
              top: 48,
              child: MonthTab(key: desk.calendar, store: store, desk: desk),
            ),
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 50,
              child: IgnorePointer(child: Fade(from: Alignment.bottomCenter, solid: 0.9)),
            ),
            const Positioned(top: 4, left: D.margin, child: AppMark()),
          ],
        ),
      ),
    );
  }
}
