import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'calendar_page.dart';
import 'design.dart';
import 'flip.dart';
import 'l10n.dart';
import 'model.dart';
import 'store.dart';

/// Le calendrier à spirale. On change de mois avec les flèches ou en glissant le doigt de côté :
/// la page se soulève, passe par-dessus la reliure et découvre le mois suivant.
class CalendarPad extends StatefulWidget {
  const CalendarPad({
    super.key,
    required this.store,
    required this.initialMonth,
    required this.onTurned,
    required this.onDay,
  });

  final AppStore store;

  /// Le mois montré au départ (son premier jour).
  final DateTime initialMonth;

  /// Appelé quand une page finit de tourner (la feuille est presque posée ou rabattue) : le mois affiché.
  final ValueChanged<DateTime> onTurned;

  /// Appelé quand on touche un jour du mois : la date et les paiements de ce jour.
  final void Function(DateTime date, List<Occurrence> due) onDay;

  @override
  State<CalendarPad> createState() => CalendarPadState();
}

class _Flip {
  _Flip(this.from, this.to, this.sheet);

  final DateTime from;
  final DateTime to;
  final SheetImage sheet;
  bool announced = false;

  bool get forward => to.isAfter(from);

  /// La page du dessous pendant le mouvement : celle qu'on découvre, ou celle qu'on recouvre.
  DateTime get under => forward ? to : from;
}

class CalendarPadState extends State<CalendarPad> with SingleTickerProviderStateMixin {
  late DateTime _month = widget.initialMonth;
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (flipSeconds * 1000).round()),
  );
  _Flip? _flip;
  SheetImage? _back;
  int _pressed = 0;
  double _scale = 1;
  double _pixelRatio = 1;
  final Map<String, ui.Picture> _pictures = {};
  int _picturesRevision = -1;

  DateTime get month => _flip?.to ?? _month;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_storeChanged);
    _turn.addListener(_announce);
  }

  /// Prévient l'écran du nouveau mois un peu avant la fin du mouvement, une fois par page tournée : sur la
  /// vidéo, le montant commence à défiler pendant que la feuille finit de se rabattre.
  void _announce() {
    final flip = _flip;
    if (flip == null || flip.announced || _turn.value < 0.90) return;
    flip.announced = true;
    widget.onTurned(flip.to);
  }

  @override
  void dispose() {
    widget.store.removeListener(_storeChanged);
    _turn.dispose();
    _flip?.sheet.dispose();
    _back?.dispose();
    _dropPictures();
    super.dispose();
  }

  void _storeChanged() => setState(() {});

  void _dropPictures() {
    for (final picture in _pictures.values) {
      picture.dispose();
    }
    _pictures.clear();
  }

  PageData _data(DateTime month) {
    final store = widget.store;
    return PageData(
      year: month.year,
      month: month.month,
      today: store.today,
      weekStart: store.weekStart,
      occurrences: occurrencesIn(store.subs, month.year, month.month),
      catalog: store.catalog,
    );
  }

  /// La page d'un mois, dessinée une fois et gardée tant que rien ne change.
  ui.Picture _page(DateTime month, {int pressed = 0}) {
    final store = widget.store;
    final stamp = store.revision * 2 + (L.fr ? 1 : 0);
    if (stamp != _picturesRevision) {
      _dropPictures();
      _picturesRevision = stamp;
    }
    final key = '${month.year}-${month.month}-${store.today.millisecondsSinceEpoch}-$pressed';
    return _pictures[key] ??= () {
      if (_pictures.length > 8) _dropPictures();
      final recorder = ui.PictureRecorder();
      paintCalendarPage(ui.Canvas(recorder), _data(month), pressed: pressed);
      return recorder.endRecording();
    }();
  }

  /// Tourne d'un mois : +1 vers le suivant, -1 vers le précédent.
  void flipBy(int months) {
    final from = month;
    flipTo(day(from.year, from.month + months, 1));
  }

  /// Tourne jusqu'au mois donné.
  void flipTo(DateTime to) {
    if (_flip != null) setState(_finish);
    if (to == _month) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      // Animations réduites dans les réglages du téléphone : le mois change sans mouvement.
      setState(() => _month = to);
      widget.onTurned(to);
      return;
    }
    final forward = to.isAfter(_month);
    final scale = _scale * _pixelRatio;
    if (_back == null || _back!.scale != scale) {
      _back?.dispose();
      _back = SheetImage(paintPaper, scale);
    }
    // La feuille qui bouge : la page qu'on quitte (vers l'avant) ou celle qui revient (vers l'arrière).
    final picture = _page(forward ? _month : to);
    final sheet = SheetImage((canvas) => canvas.drawPicture(picture), scale);
    setState(() => _flip = _Flip(_month, to, sheet));
    HapticFeedback.selectionClick();
    _turn.forward(from: 0).whenCompleteOrCancel(() {
      if (mounted && _flip != null && _flip!.sheet == sheet) setState(_finish);
    });
  }

  void _finish() {
    final flip = _flip;
    if (flip == null) return;
    _turn.stop();
    _flip = null;
    _month = flip.to;
    flip.sheet.dispose();
    if (!flip.announced) widget.onTurned(_month);
  }

  // Les zones sensibles, dans le repère de la page.
  Offset _toPage(Offset local) => Offset(local.dx / _scale, local.dy / _scale - D.padTop);

  int _chevronAt(Offset p) {
    if ((p - const Offset(D.prevX, D.headerY)).distance < 21) return -1;
    if ((p - const Offset(D.nextX, D.headerY)).distance < 21) return 1;
    return 0;
  }

  void _tapDown(TapDownDetails details) {
    final hit = _chevronAt(_toPage(details.localPosition));
    if (hit != _pressed) setState(() => _pressed = hit);
  }

  void _tapUp(TapUpDetails details) {
    final p = _toPage(details.localPosition);
    final hit = _chevronAt(p);
    if (hit != 0) {
      flipBy(hit);
      setState(() => _pressed = 0);
      return;
    }
    if (_pressed != 0) setState(() => _pressed = 0);
    final store = widget.store;
    if (p.dy < 52 && p.dx < D.prevX - 30) {
      // Toucher le nom du mois ramène au mois en cours.
      flipTo(day(store.today.year, store.today.month, 1));
      return;
    }
    final shown = month;
    final data = _data(shown);
    final date = data.grid.dayAt(p);
    if (date != null && data.grid.inMonth(date)) widget.onDay(date, data.on(date));
  }

  void _dragEnd(DragEndDetails details) {
    final v = details.primaryVelocity ?? 0;
    if (v < -180) flipBy(1);
    if (v > 180) flipBy(-1);
  }

  @override
  Widget build(BuildContext context) {
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        _scale = width / D.cardW;
        final height = (D.padTop + D.cardH + D.padBottom) * _scale;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _tapDown,
          onTapUp: _tapUp,
          onTapCancel: () => setState(() => _pressed = 0),
          onHorizontalDragEnd: _dragEnd,
          child: CustomPaint(
            size: Size(width, height),
            painter: _PadPainter(this, _turn),
          ),
        );
      },
    );
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter(this.state, Animation<double> turn) : super(repaint: turn);

  final CalendarPadState state;

  @override
  void paint(Canvas canvas, Size size) {
    final flip = state._flip;
    final back = state._back;
    canvas.save();
    canvas.scale(state._scale);
    canvas.translate(0, D.padTop);
    paintPadBase(canvas);
    if (flip == null || back == null) {
      canvas.drawPicture(state._page(state._month, pressed: state._pressed));
      paintRings(canvas);
    } else {
      // Vers l'avant le temps avance ; vers l'arrière, la même feuille refait le chemin à l'envers.
      final progress = state._turn.value;
      final t = (flip.forward ? progress : 1 - progress) * flipSeconds;
      canvas.drawPicture(state._page(flip.under));
      final ringsInFront = t < ringsHiddenFrom || t >= ringsHiddenUntil;
      if (!ringsInFront) paintRings(canvas);
      paintFlip(canvas, flip.sheet, back, t);
      if (ringsInFront) paintRings(canvas);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PadPainter old) => true;

  // Pour VoiceOver et TalkBack : le mois, les deux flèches, et chaque jour où un paiement tombe.
  @override
  SemanticsBuilderCallback get semanticsBuilder => (Size size) {
    final k = state._scale;
    final month = state.month;
    final data = state._data(month);
    final money = state.widget.store.money;
    Rect around(Offset center, double half) {
      return Rect.fromCenter(center: (center + const Offset(0, D.padTop)) * k, width: half * 2 * k, height: half * 2 * k);
    }

    return [
      CustomPainterSemantics(
        rect: Rect.fromLTWH(0, D.padTop * k, D.prevX * k - 24 * k, 56 * k),
        properties: SemanticsProperties(
          header: true,
          label: '${monthTitle(month.month)} ${month.year}',
          textDirection: TextDirection.ltr,
        ),
      ),
      CustomPainterSemantics(
        rect: around(const Offset(D.prevX, D.headerY), 20),
        properties: SemanticsProperties(
          button: true,
          label: tr('Previous month', 'Mois précédent'),
          textDirection: TextDirection.ltr,
          onTap: () => state.flipBy(-1),
        ),
      ),
      CustomPainterSemantics(
        rect: around(const Offset(D.nextX, D.headerY), 20),
        properties: SemanticsProperties(
          button: true,
          label: tr('Next month', 'Mois suivant'),
          textDirection: TextDirection.ltr,
          onTap: () => state.flipBy(1),
        ),
      ),
      for (var i = 0; i < data.grid.days.length; i++)
        if (data.grid.inMonth(data.grid.days[i]) && data.on(data.grid.days[i]).isNotEmpty)
          CustomPainterSemantics(
            rect: around(data.grid.center(i), 21),
            properties: SemanticsProperties(
              button: true,
              label: [
                fullDate(data.grid.days[i]),
                for (final o in data.on(data.grid.days[i])) '${o.sub.name}, ${money.format(o.sub.cents)}',
              ].join('. '),
              textDirection: TextDirection.ltr,
              onTap: () => state.widget.onDay(data.grid.days[i], data.on(data.grid.days[i])),
            ),
          ),
    ];
  };

  @override
  bool shouldRebuildSemantics(_PadPainter old) => true;
}
