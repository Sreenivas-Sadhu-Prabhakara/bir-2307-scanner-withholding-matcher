/// Calendar dates (no time of day) and the period a tax return covers.
library;

DateTime? _ymd(int y, int m, int d) {
  if (y < 1990 || y > 2100 || m < 1 || m > 12 || d < 1) return null;
  final dt = DateTime.utc(y, m, d);
  return dt.month == m ? dt : null; // rejects 02/30 and the like
}

/// Reads "MM/DD/YYYY" (how BIR forms print dates) or "YYYY-MM-DD".
DateTime? parseDate(String input) {
  final s = input.trim();
  var m = RegExp(r'^(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})$').firstMatch(s);
  if (m != null) {
    return _ymd(int.parse(m[3]!), int.parse(m[1]!), int.parse(m[2]!));
  }
  m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(s);
  if (m != null) {
    return _ymd(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
  return null;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// MM/DD/YYYY
String formatDate(DateTime d) => '${_two(d.month)}/${_two(d.day)}/${d.year}';

/// YYYY-MM-DD, used for storage.
String isoDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// The span of a return: a quarter (3 months) or a year (12 months) ending on
/// the last day of [endMonth] of [year]. Fiscal-year filers pick their own
/// end month.
class ReturnPeriod {
  const ReturnPeriod({
    required this.year,
    required this.endMonth,
    required this.months,
  });

  final int year;
  final int endMonth;
  final int months;

  DateTime get start => DateTime.utc(year, endMonth - months + 1, 1);

  /// Day 0 of the next month is the last day of this one.
  DateTime get end => DateTime.utc(year, endMonth + 1, 0);

  bool contains(DateTime d) => !d.isBefore(start) && !d.isAfter(end);

  /// "03/2026" — how the SAWT states its period.
  String get mmYyyy => '${_two(endMonth)}/$year';

  String get label => '${formatDate(start)} – ${formatDate(end)}';
}
