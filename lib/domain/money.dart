/// Pesos are carried as whole centavos (`int`) everywhere. No doubles touch
/// money: parsing and formatting work on the digits themselves.
library;

/// Reads "1,234.56", "₱ 1234.5", "1234" → centavos. Returns null when the text
/// is not a non-negative amount with at most two decimals. Capped below one
/// billion pesos so every product in [matchRate] stays exact on the web too.
int? parseCentavos(String input) {
  final s = input.replaceAll(RegExp(r'PHP|[₱P,\s]', caseSensitive: false), '');
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{0,2}))?$').firstMatch(s);
  if (m == null) return null;
  final cents = (m.group(2) ?? '').padRight(2, '0');
  return int.parse(m.group(1)!) * 100 + int.parse(cents);
}

/// 123456 → "1234.56" (what the DAT and CSV carry).
String plainCentavos(int centavos) {
  final sign = centavos < 0 ? '-' : '';
  final abs = centavos.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// 123456 → "1,234.56" (what a person reads).
String formatCentavos(int centavos) {
  final plain = plainCentavos(centavos.abs());
  final dot = plain.indexOf('.');
  final whole = plain.substring(0, dot);
  final grouped = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) grouped.write(',');
    grouped.write(whole[i]);
  }
  return '${centavos < 0 ? '-' : ''}$grouped${plain.substring(dot)}';
}

/// A rate held as hundredths of a percent (200 = 2.00%).
String formatRate(int rateBp) =>
    '${rateBp ~/ 100}.${(rateBp % 100).toString().padLeft(2, '0')}';

/// Reads "2", "2.5", "10%" → hundredths of a percent. Null when not a rate
/// between 0 and 100 with at most two decimals.
int? parseRate(String input) {
  final c = parseCentavos(input.replaceAll('%', ''));
  return (c == null || c > 10000) ? null : c;
}

/// The rate in [ratesBp] that explains [withheld] on [income] to within one
/// peso of rounding, or null when none does. Integer arithmetic only.
int? matchRate(int income, int withheld, List<int> ratesBp) {
  if (income <= 0) return null;
  for (final r in ratesBp) {
    if ((income * r - withheld * 10000).abs() <= 100 * 10000) return r;
  }
  return null;
}

/// withheld / income as hundredths of a percent, rounded half up.
int impliedRate(int income, int withheld) =>
    income <= 0 ? 0 : (withheld * 20000 + income) ~/ (2 * income);
