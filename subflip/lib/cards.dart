import 'package:flutter/widgets.dart';

import 'design.dart';
import 'l10n.dart';

/// Les moyens de paiement proposés.
enum CardBrand { visa, mastercard, amex, paypal, other }

/// La carte qui paie un abonnement : sa marque et ses quatre derniers chiffres, rien de plus. Une étiquette pour
/// s'y retrouver, gardée sur le téléphone ; l'app ne connaît jamais le numéro entier.
@immutable
class PayCard {
  const PayCard(this.brand, [this.last4 = '']);

  final CardBrand brand;

  /// Quatre chiffres, ou vide.
  final String last4;

  static String brandName(CardBrand brand) => switch (brand) {
    CardBrand.visa => 'Visa',
    CardBrand.mastercard => 'Mastercard',
    CardBrand.amex => 'Amex',
    CardBrand.paypal => 'PayPal',
    CardBrand.other => tr('Other', 'Autre'),
  };

  /// « 4417 », ou la marque quand les chiffres ne sont pas donnés.
  String get short => last4.isEmpty ? brandName(brand) : last4;

  /// « Visa 4417 ».
  String get full => last4.isEmpty ? brandName(brand) : '${brandName(brand)} $last4';

  String toJson() => '${brand.name}:$last4';

  static PayCard? fromJson(Object? json) {
    if (json is! String) return null;
    final parts = json.split(':');
    if (parts.length != 2 || !RegExp(r'^(\d{4})?$').hasMatch(parts[1])) return null;
    for (final brand in CardBrand.values) {
      if (brand.name == parts[0]) return PayCard(brand, parts[1]);
    }
    return null;
  }

  @override
  bool operator ==(Object other) => other is PayCard && other.brand == brand && other.last4 == last4;

  @override
  int get hashCode => Object.hash(brand, last4);
}

const _white = Color(0xFFFFFFFF);

/// La petite vignette d'une carte, centrée en [center], large de [width].
void paintCardMark(Canvas canvas, CardBrand brand, Offset center, double width) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(width / 24);
  final box = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: 24, height: 16),
    const Radius.circular(4),
  );
  canvas.drawRRect(box, Paint()..color = brand == CardBrand.amex ? const Color(0xFF1F72CD) : _white);
  canvas.drawRRect(
    box.deflate(0.3),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = const Color(0x26000000),
  );
  void slanted(String text, double size, Color color) {
    canvas.save();
    canvas.skew(-0.22, 0);
    drawText(canvas, text, inter(size, bold, color, spacing: -0.2), Offset.zero);
    canvas.restore();
  }

  switch (brand) {
    case CardBrand.visa:
      slanted('VISA', 7.4, const Color(0xFF1A1F71));
    case CardBrand.mastercard:
      canvas.drawCircle(const Offset(-3.1, 0), 5, Paint()..color = const Color(0xFFEB001B));
      canvas.drawCircle(const Offset(3.1, 0), 5, Paint()..color = const Color(0xFFF79E1B));
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: const Offset(-3.1, 0), radius: 5)));
      canvas.drawCircle(const Offset(3.1, 0), 5, Paint()..color = const Color(0xFFFF5F00));
      canvas.restore();
    case CardBrand.amex:
      drawText(canvas, 'AMEX', inter(6.4, bold, _white, spacing: -0.1), Offset.zero);
    case CardBrand.paypal:
      slanted('PP', 8.4, const Color(0xFF003087));
    case CardBrand.other:
      canvas.drawRect(const Rect.fromLTWH(-12, -4.4, 24, 3.2), Paint()..color = const Color(0xFF5B5B60));
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-9, 2, 8, 2), const Radius.circular(1)),
        Paint()..color = const Color(0xFFC9C9CC),
      );
  }
  canvas.restore();
}

/// La vignette comme widget ; [brand] nul pour « toutes les cartes » (deux cartes l'une sur l'autre).
class CardMark extends StatelessWidget {
  const CardMark(this.brand, {super.key, this.width = 24});

  final CardBrand? brand;
  final double width;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size(width, width * 2 / 3), painter: _MarkPainter(brand));
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.brand);

  final CardBrand? brand;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final brand = this.brand;
    if (brand != null) return paintCardMark(canvas, brand, c, size.width);
    paintCardMark(canvas, CardBrand.visa, c + Offset(-size.width * 0.12, -size.height * 0.16), size.width * 0.8);
    paintCardMark(canvas, CardBrand.mastercard, c + Offset(size.width * 0.12, size.height * 0.18), size.width * 0.8);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.brand != brand;
}
