import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'coin.dart';
import 'phone.dart';

/// Une pièce du tas.
class PileCoin {
  PileCoin(this.id, this.look, this.r);

  final String id;
  CoinLook look;
  double r;
  Offset p = Offset.zero;
  Offset v = Offset.zero;
  double angle = 0;
  double spin = 0;
}

/// Le tas de pièces : elles tombent, roulent et s'entassent, suivent l'inclinaison du téléphone, et on peut en
/// attraper une pour la lancer.
class PileWorld {
  PileWorld(this.coins);

  final List<PileCoin> coins;
  Size size = Size.zero;

  /// Le sol peut être bombé, comme le haut du grand bouton : sa hauteur au milieu, au-dessus des bords.
  double bump = 0;
  Offset gravity = const Offset(0, 1);
  PileCoin? held;
  Offset _hand = Offset.zero;
  int _still = 0;

  bool get asleep => _still > 40 && held == null;
  void wake() => _still = 0;

  /// Les pièces attendent au-dessus de l'écran, à des hauteurs différentes.
  void dropAll(Size box, {int seed = 7}) {
    size = box;
    final random = math.Random(seed);
    var y = -40.0;
    for (final c in coins) {
      y -= c.r * 1.25;
      c
        ..p = Offset(c.r + random.nextDouble() * math.max(1, size.width - 2 * c.r), y)
        ..v = Offset((random.nextDouble() - 0.5) * 120, 0)
        ..angle = (random.nextDouble() - 0.5) * 1.6;
    }
    wake();
  }

  double floorAt(double x) {
    if (bump == 0) return size.height;
    final half = size.width / 2;
    final r = (half * half + bump * bump) / (2 * bump);
    final dx = x - half;
    return size.height - bump + r - math.sqrt(math.max(0, r * r - dx * dx));
  }

  Offset _normalAt(double x) {
    if (bump == 0) return const Offset(0, -1);
    final half = size.width / 2;
    final r = (half * half + bump * bump) / (2 * bump);
    return Offset((x - half) / r, -math.sqrt(math.max(0, 1 - math.pow((x - half) / r, 2))));
  }

  void grab(PileCoin coin, Offset at) {
    held = coin;
    _hand = at;
    wake();
  }

  void moveHand(Offset at) => _hand = at;

  void release(Offset velocity) {
    held?.v = Offset(velocity.dx.clamp(-2600, 2600), velocity.dy.clamp(-2600, 2600));
    held = null;
    wake();
  }

  PileCoin? at(Offset point) {
    for (final c in coins.reversed) {
      if ((c.p - point).distance <= math.max(c.r, 22)) return c;
    }
    return null;
  }

  void step(double dt) {
    const sub = 6;
    final h = dt / sub;
    var fastest = 0.0;
    for (var s = 0; s < sub; s++) {
      for (final c in coins) {
        if (c == held) {
          c.v = (_hand - c.p) / h * 0.22;
        } else {
          c.v += gravity * (2300 * h);
        }
        c.v *= 1 - 0.25 * h;
        c.p += c.v * h;
        c.angle += c.spin * h;
        c.spin *= 1 - 0.6 * h;
      }
      for (var pass = 0; pass < 3; pass++) {
        for (var i = 0; i < coins.length; i++) {
          for (var j = i + 1; j < coins.length; j++) {
            _touch(coins[i], coins[j], pass == 0);
          }
          _walls(coins[i], pass == 0);
        }
      }
    }
    for (final c in coins) {
      fastest = math.max(fastest, c.v.distance);
    }
    _still = fastest < 26 ? _still + 1 : 0;
    if (asleep) {
      for (final c in coins) {
        c.v = Offset.zero;
        c.spin = 0;
      }
    }
  }

  void _walls(PileCoin c, bool bounce) {
    void hit(Offset n, double depth) {
      c.p += n * depth;
      final into = c.v.dx * n.dx + c.v.dy * n.dy;
      if (!bounce || into >= 0) return;
      final tangent = Offset(-n.dy, n.dx);
      final along = c.v.dx * tangent.dx + c.v.dy * tangent.dy;
      final back = into < -90 ? -into * 0.28 : 0.0;
      c.v = n * back + tangent * (along * 0.985);
      // Une pièce qui glisse le long d'un bord se met à rouler.
      c.spin += (along / c.r - c.spin) * 0.25;
    }

    if (c.p.dx < c.r) hit(const Offset(1, 0), c.r - c.p.dx);
    if (c.p.dx > size.width - c.r) hit(const Offset(-1, 0), c.p.dx - size.width + c.r);
    final n = _normalAt(c.p.dx.clamp(0, size.width));
    final gap = floorAt(c.p.dx.clamp(0, size.width)) - c.p.dy;
    if (gap * -n.dy < c.r) hit(n, c.r - gap * -n.dy);
    // Le haut n'arrête que ce qui monte (téléphone retourné) : les pièces y entrent en tombant.
    if (gravity.dy < 0 && c.p.dy < c.r) hit(const Offset(0, 1), c.r - c.p.dy);
  }

  void _touch(PileCoin a, PileCoin b, bool bounce) {
    final d = b.p - a.p;
    final far = d.distance, need = a.r + b.r;
    if (far >= need || far == 0) return;
    final n = d / far;
    final ma = a.r * a.r, mb = b.r * b.r;
    final wa = a == held ? 0.0 : 1 / ma, wb = b == held ? 0.0 : 1 / mb;
    if (wa + wb == 0) return;
    final push = (need - far) * 0.85 / (wa + wb);
    a.p -= n * (push * wa);
    b.p += n * (push * wb);
    if (!bounce) return;
    final rel = b.v - a.v;
    final into = rel.dx * n.dx + rel.dy * n.dy;
    if (into >= 0) return;
    final j = -(1 + (into < -90 ? 0.22 : 0)) * into / (wa + wb);
    a.v -= n * (j * wa);
    b.v += n * (j * wb);
    final t = Offset(-n.dy, n.dx);
    final slide = rel.dx * t.dx + rel.dy * t.dy;
    a.spin += slide / a.r * 0.04;
    b.spin += slide / b.r * 0.04;
  }
}

class CoinPile extends StatefulWidget {
  const CoinPile({
    super.key,
    required this.coins,
    this.bump = 0,
    this.world,
    this.onTap,
    this.seed = 7,
    this.paintCoins = true,
  });

  final List<PileCoin> coins;
  final double bump;

  /// Rend le tas, pour savoir où sont les pièces (l'onboarding les fait voler vers leur jour).
  final ValueChanged<PileWorld>? world;
  final ValueChanged<PileCoin>? onTap;
  final int seed;
  final bool paintCoins;

  @override
  State<CoinPile> createState() => _CoinPileState();
}

class _CoinPileState extends State<CoinPile> with SingleTickerProviderStateMixin {
  late final PileWorld _world = PileWorld([...widget.coins])..bump = widget.bump;
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier(0);
  Duration _last = Duration.zero;
  PileCoin? _touched;
  double _moved = 0;

  @override
  void initState() {
    super.initState();
    Tilt.gravity.addListener(_tilted);
    widget.world?.call(_world);
  }

  @override
  void didUpdateWidget(CoinPile old) {
    super.didUpdateWidget(old);
    // Les pièces gardent leur place ; une nouvelle tombe d'en haut, une disparue s'en va.
    final wanted = {for (final c in widget.coins) c.id: c};
    final before = _world.coins.length;
    _world.coins.removeWhere((c) => !wanted.containsKey(c.id));
    var changed = before != _world.coins.length;
    for (final c in widget.coins) {
      final mine = _world.coins.where((m) => m.id == c.id).firstOrNull;
      if (mine == null) {
        c.p = Offset(_world.size.width / 2 + c.r, -c.r * 2);
        _world.coins.add(c);
        changed = true;
      } else {
        changed |= mine.r != c.r;
        mine
          ..look = c.look
          ..r = c.r;
      }
    }
    if (changed) _start();
  }

  @override
  void dispose() {
    Tilt.gravity.removeListener(_tilted);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _tilted() {
    final g = Tilt.gravity.value;
    // Un tremblement de la main ne réveille pas le tas.
    if (_world.asleep && (g - _world.gravity).distance < 0.06) return;
    _world.gravity = g;
    _start();
  }

  void _start() {
    _world.wake();
    if (!_ticker.isActive && _world.size != Size.zero) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 1 / 60 : (now - _last).inMicroseconds / 1e6;
    _last = now;
    _world.step(dt.clamp(0.001, 1 / 30));
    _frame.value++;
    if (_world.asleep) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        if (_world.size != size) {
          final first = _world.size == Size.zero;
          _world.size = size;
          if (first) {
            _world.dropAll(size, seed: widget.seed);
            if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
              for (var i = 0; i < 600; i++) {
                _world.step(1 / 60);
              }
            }
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _start();
          });
        }
        return RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          gestures: {
            _CoinDrag: GestureRecognizerFactoryWithHandlers<_CoinDrag>(
              () => _CoinDrag((p) => _world.at(p) != null),
              (drag) => drag
                ..onDown = (d) {
                  _moved = 0;
                  final coin = _touched = _world.at(d.localPosition);
                  if (coin == null) return;
                  _world.grab(coin, d.localPosition);
                  _start();
                }
                ..onUpdate = (d) {
                  _moved += d.delta.distance;
                  _world.moveHand(d.localPosition);
                }
                ..onEnd = (d) {
                  final tapped = _moved < 9;
                  _world.release(tapped ? Offset.zero : d.velocity.pixelsPerSecond);
                  if (tapped && _touched != null) widget.onTap?.call(_touched!);
                }
                ..onCancel = () => _world.release(Offset.zero),
            ),
          },
          child: CustomPaint(size: size, painter: widget.paintCoins ? _PilePainter(_world, _frame) : null),
        );
      },
    );
  }
}

/// Un doigt posé sur une pièce la prend tout de suite ; posé ailleurs, il laisse la page défiler.
class _CoinDrag extends PanGestureRecognizer {
  _CoinDrag(this._hits);

  final bool Function(Offset local) _hits;

  @override
  bool isPointerAllowed(PointerEvent event) => _hits(event.localPosition) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _PilePainter extends CustomPainter {
  _PilePainter(this.world, Listenable frame) : super(repaint: frame);

  final PileWorld world;

  @override
  void paint(Canvas canvas, Size size) {
    for (final c in world.coins) {
      paintCoin(canvas, c.look, c.p, c.r, turn: c.angle);
    }
  }

  @override
  bool shouldRepaint(_PilePainter old) => true;

  /// Seules les pièces prennent le doigt : ce qui est dessous reste touchable.
  @override
  bool? hitTest(Offset position) => false;
}
