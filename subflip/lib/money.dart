import 'dart:ui';

import 'package:intl/intl.dart';

/// Les devises proposées dans les réglages.
const currencies = [
  'USD', 'EUR', 'GBP', 'CAD', 'AUD', 'CHF', 'JPY', 'CNY', 'INR', 'BRL', 'MXN', 'SEK', 'NOK', 'DKK', 'PLN', //
  'CZK', 'HUF', 'RON', 'TRY', 'AED', 'SAR', 'MAD', 'DZD', 'TND', 'EGP', 'ZAR', 'NGN', 'KRW', 'SGD', 'HKD', //
  'NZD', 'ILS', 'IDR', 'THB', 'VND', 'PHP', 'MYR', 'COP', 'ARS', 'CLP', 'UAH',
];

/// Met les montants en forme selon la langue et le pays du téléphone, dans la devise choisie.
class Money {
  Money(this.currency, Locale locale) {
    var tag = locale.countryCode == null || locale.countryCode!.isEmpty
        ? locale.languageCode
        : '${locale.languageCode}_${locale.countryCode}';
    if (!NumberFormat.localeExists(tag)) tag = locale.languageCode;
    if (!NumberFormat.localeExists(tag)) tag = 'en_US';
    _format = NumberFormat.simpleCurrency(locale: tag, name: currency);
  }

  final String currency;
  late final NumberFormat _format;

  String get symbol => _format.currencySymbol;

  /// « $58.97 », « 58,97 € ».
  String format(int cents) => _format.format(cents / 100);

  /// Le prix sans la devise, pour le champ de saisie : « 12.99 », « 12,99 ».
  String plain(int cents) {
    final digits = _format.decimalDigits ?? 2;
    final text = (cents / 100).toStringAsFixed(digits);
    return _format.symbols.DECIMAL_SEP == ',' ? text.replaceAll('.', ',') : text;
  }

  /// La devise du pays du téléphone, ou le dollar si elle n'est pas connue.
  static String guess(Locale locale) {
    final country = locale.countryCode;
    if (country == null || country.isEmpty) return locale.languageCode == 'fr' ? 'EUR' : 'USD';
    final tag = '${locale.languageCode}_$country';
    if (!NumberFormat.localeExists(tag)) return _byCountry[country] ?? 'USD';
    final name = NumberFormat.simpleCurrency(locale: tag).currencyName;
    return name != null && currencies.contains(name) ? name : (_byCountry[country] ?? 'USD');
  }

  static const _byCountry = {
    'FR': 'EUR', 'DE': 'EUR', 'ES': 'EUR', 'IT': 'EUR', 'BE': 'EUR', 'NL': 'EUR', 'PT': 'EUR', 'IE': 'EUR', //
    'AT': 'EUR', 'FI': 'EUR', 'GR': 'EUR', 'LU': 'EUR', 'GB': 'GBP', 'CA': 'CAD', 'AU': 'AUD', 'CH': 'CHF', //
    'JP': 'JPY', 'CN': 'CNY', 'IN': 'INR', 'BR': 'BRL', 'MX': 'MXN', 'MA': 'MAD', 'DZ': 'DZD', 'TN': 'TND',
  };
}
