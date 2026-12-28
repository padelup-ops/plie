import 'dart:ui';

import 'package:intl/intl.dart';

import 'l10n.dart';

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

  /// Le même montant sans les centimes quand ils sont nuls : « $162 », « $17.99 ».
  String brief(int cents) {
    final text = format(cents);
    final fraction = parts(cents).fraction;
    if (fraction.isEmpty || RegExp(r'[1-9]').hasMatch(fraction)) return text;
    return text.replaceFirst('${_format.symbols.DECIMAL_SEP}$fraction', '');
  }

  bool get symbolFirst {
    final text = format(100);
    return text.indexOf(symbol) < text.indexOf('1');
  }

  String get decimalSeparator => _format.symbols.DECIMAL_SEP;
  int get decimals => _format.decimalDigits ?? 2;

  /// Le montant en morceaux : la partie entière avec ses séparateurs, et les centimes.
  ({String whole, String fraction}) parts(int cents) {
    final text = format(cents).replaceAll(symbol, '').trim();
    final at = decimals == 0 ? -1 : text.lastIndexOf(decimalSeparator);
    if (at < 0) return (whole: text, fraction: '');
    return (whole: text.substring(0, at), fraction: text.substring(at + 1));
  }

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

const _names = {
  'USD': ('US Dollar', 'Dollar américain'),
  'EUR': ('Euro', 'Euro'),
  'GBP': ('British Pound', 'Livre sterling'),
  'CAD': ('Canadian Dollar', 'Dollar canadien'),
  'AUD': ('Australian Dollar', 'Dollar australien'),
  'CHF': ('Swiss Franc', 'Franc suisse'),
  'JPY': ('Japanese Yen', 'Yen japonais'),
  'CNY': ('Chinese Yuan', 'Yuan chinois'),
  'INR': ('Indian Rupee', 'Roupie indienne'),
  'BRL': ('Brazilian Real', 'Réal brésilien'),
  'MXN': ('Mexican Peso', 'Peso mexicain'),
  'SEK': ('Swedish Krona', 'Couronne suédoise'),
  'NOK': ('Norwegian Krone', 'Couronne norvégienne'),
  'DKK': ('Danish Krone', 'Couronne danoise'),
  'PLN': ('Polish Zloty', 'Zloty polonais'),
  'CZK': ('Czech Koruna', 'Couronne tchèque'),
  'HUF': ('Hungarian Forint', 'Forint hongrois'),
  'RON': ('Romanian Leu', 'Leu roumain'),
  'TRY': ('Turkish Lira', 'Livre turque'),
  'AED': ('UAE Dirham', 'Dirham des Émirats'),
  'SAR': ('Saudi Riyal', 'Riyal saoudien'),
  'MAD': ('Moroccan Dirham', 'Dirham marocain'),
  'DZD': ('Algerian Dinar', 'Dinar algérien'),
  'TND': ('Tunisian Dinar', 'Dinar tunisien'),
  'EGP': ('Egyptian Pound', 'Livre égyptienne'),
  'ZAR': ('South African Rand', 'Rand sud-africain'),
  'NGN': ('Nigerian Naira', 'Naira nigérian'),
  'KRW': ('South Korean Won', 'Won sud-coréen'),
  'SGD': ('Singapore Dollar', 'Dollar de Singapour'),
  'HKD': ('Hong Kong Dollar', 'Dollar de Hong Kong'),
  'NZD': ('New Zealand Dollar', 'Dollar néo-zélandais'),
  'ILS': ('Israeli Shekel', 'Shekel israélien'),
  'IDR': ('Indonesian Rupiah', 'Roupie indonésienne'),
  'THB': ('Thai Baht', 'Baht thaïlandais'),
  'VND': ('Vietnamese Dong', 'Dong vietnamien'),
  'PHP': ('Philippine Peso', 'Peso philippin'),
  'MYR': ('Malaysian Ringgit', 'Ringgit malaisien'),
  'COP': ('Colombian Peso', 'Peso colombien'),
  'ARS': ('Argentine Peso', 'Peso argentin'),
  'CLP': ('Chilean Peso', 'Peso chilien'),
  'UAH': ('Ukrainian Hryvnia', 'Hryvnia ukrainienne'),
};

String currencyName(String code) {
  final names = _names[code];
  return names == null ? code : tr(names.$1, names.$2);
}
