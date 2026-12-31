import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'book.dart';

/// Une petite secousse sous le doigt.
void tick() => HapticFeedback.selectionClick();
void thud() => HapticFeedback.mediumImpact();

const _channel = MethodChannel('subflip/phone');

/// Ouvre un lien (page web, message à écrire) avec l'app du téléphone qui s'en charge. Faux si aucune ne le peut.
Future<bool> openLink(String url) async {
  try {
    return await _channel.invokeMethod<bool>('open', url) ?? false;
  } catch (_) {
    return false;
  }
}

/// La version de l'app et du téléphone (« 1.1.0 (57), iOS 26.1 »), jointe à un message d'assistance.
Future<String?> aboutPhone() async {
  try {
    return await _channel.invokeMethod<String>('about');
  } catch (_) {
    return null;
  }
}

/// La page de l'App Store où l'on gère les abonnements payés par Apple.
const appleSubscriptions = 'https://apps.apple.com/account/subscriptions';

/// L'inclinaison du téléphone, donnée par son accéléromètre : la direction où tombent les pièces. Rien n'est
/// mesuré tant qu'aucun tas n'est à l'écran, et le téléphone n'a pas d'autorisation à demander pour cela.
class Tilt extends ValueNotifier<Offset> {
  Tilt._() : super(const Offset(0, 1));

  static final gravity = Tilt._();
  int _watching = 0;

  static Future<void> _measure(bool on) async {
    try {
      await _channel.invokeMethod<void>('tilt', on);
    } catch (_) {
      // Sans capteur (simulateur, tests), les pièces tombent simplement vers le bas.
    }
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (++_watching > 1) return;
    _channel.setMethodCallHandler((call) async {
      final g = call.arguments;
      if (call.method == 'gravity' && g is List && g.length == 2 && _watching > 0) {
        final at = Offset((g[0] as num).toDouble(), (g[1] as num).toDouble());
        // Posé à plat, le téléphone n'a plus de bas : les pièces gardent un peu de poids vers le bas de l'écran.
        value = at.distance < 0.3 ? Offset(at.dx, 0.3) : at;
      }
    });
    _measure(true);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (--_watching > 0) return;
    _measure(false);
    value = const Offset(0, 1);
  }
}

/// Une page qui s'ouvre depuis l'endroit touché : un rectangle rond de la couleur [color] grandit jusqu'à prendre
/// tout l'écran, et la page apparaît dedans. Un balayage depuis le bord gauche la referme.
///
/// [leaf] : une page qu'on feuillette (une fiche, le choix d'un service). Dans un livre ouvert, celle qu'on ouvre
/// ensuite depuis le calendrier prend sa place au lieu de s'empiler dessus.
Future<T?> openFrom<T>(
  BuildContext context, {
  Rect? from,
  Color? color,
  bool leaf = false,
  required WidgetBuilder builder,
}) {
  final page = Book.pageOf(context);
  final navigator = Navigator.of(page);
  final box = navigator.context.findRenderObject();
  // L'endroit touché, dans le repère de la page où elle s'ouvre.
  final start = from == null || box is! RenderBox
      ? null
      : Rect.fromPoints(box.globalToLocal(from.topLeft), box.globalToLocal(from.bottomRight));
  final route = GrowRoute<T>(
    from: start,
    color: color,
    settings: RouteSettings(name: leaf ? _leaf : null),
    builder: builder,
  );
  return identical(page, context)
      ? navigator.push(route)
      : navigator.pushAndRemoveUntil(route, (r) => r.settings.name != _leaf);
}

const _leaf = 'leaf';

/// La place d'un élément à l'écran, pour ouvrir une page depuis lui.
Rect? rectOf(BuildContext context) {
  final box = context.findRenderObject();
  return box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
}

class GrowRoute<T> extends PageRoute<T> {
  GrowRoute({this.from, this.color, super.settings, required this.builder});

  final Rect? from;
  final Color? color;
  final WidgetBuilder builder;

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  bool get opaque => true;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 460);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 340);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final page = Stack(
      children: [
        child,
        // Le geste de retour du téléphone.
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 18,
          child: _EdgeBack(onBack: () => Navigator.of(context).maybePop()),
        ),
      ],
    );
    return AnimatedBuilder(
      animation: animation,
      child: page,
      builder: (context, child) {
        final v = animation.value;
        if (v >= 1) return child!;
        final size = MediaQuery.sizeOf(context);
        final full = Offset.zero & size;
        final t = Curves.easeInOutCubic.transform(v);
        final start = from ?? Rect.fromCenter(center: size.center(Offset(0, size.height * 0.3)), width: 60, height: 60);
        final rect = Rect.lerp(start, full, t)!;
        final radius = Radius.circular((start.shortestSide / 2) * (1 - t) + 40 * (t < 1 ? t * (1 - t) * 4 : 0));
        final scale = (rect.width / size.width).clamp(0.05, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(child: ColoredBox(color: Color.fromRGBO(0, 0, 0, 0.22 * t))),
            Opacity(
              opacity: (v * 5).clamp(0.0, 1.0),
              child: ClipPath(
                clipper: _RRectClipper(RRect.fromRectAndRadius(rect, radius)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Transform(
                      transform: Matrix4.identity()
                        ..translateByDouble(rect.left, rect.top, 0, 1)
                        ..scaleByDouble(scale, scale, 1, 1),
                      child: child,
                    ),
                    if (color != null && v < 0.55)
                      IgnorePointer(
                        child: ColoredBox(color: color!.withValues(alpha: (1 - v / 0.55).clamp(0.0, 1.0))),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RRectClipper extends CustomClipper<Path> {
  _RRectClipper(this.shape);

  final RRect shape;

  @override
  Path getClip(Size size) => Path()..addRRect(shape);

  @override
  bool shouldReclip(_RRectClipper old) => old.shape != shape;
}

class _EdgeBack extends StatefulWidget {
  const _EdgeBack({required this.onBack});

  final VoidCallback onBack;

  @override
  State<_EdgeBack> createState() => _EdgeBackState();
}

class _EdgeBackState extends State<_EdgeBack> {
  double _moved = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _moved = 0,
      onHorizontalDragUpdate: (d) => _moved += d.delta.dx,
      onHorizontalDragEnd: (d) {
        if (_moved > 70 || (d.primaryVelocity ?? 0) > 500) widget.onBack();
      },
    );
  }
}
