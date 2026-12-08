/// Booked income: what the taxpayer's own records say each customer was
/// billed, net of VAT — the figure a 2307's "income payment" is compared with.
library;

import 'csv.dart';
import 'dates.dart';
import 'money.dart';
import 'tin.dart';

class BookedIncome {
  BookedIncome({
    required this.tin,
    required this.name,
    required this.date,
    required this.amount,
    this.reference = '',
  });

  /// Customer's nine-digit TIN.
  final String tin;
  final String name;
  final DateTime date;
  final int amount;
  final String reference;

  Map<String, Object?> toJson() => {
    'tin': tin,
    'name': name,
    'date': isoDate(date),
    'amount': amount,
    'reference': reference,
  };

  static BookedIncome? fromJson(Map<String, Object?> j) {
    final date = parseDate(j['date'] as String? ?? '');
    if (date == null) return null;
    return BookedIncome(
      tin: j['tin'] as String? ?? '',
      name: j['name'] as String? ?? '',
      date: date,
      amount: (j['amount'] as num?)?.toInt() ?? 0,
      reference: j['reference'] as String? ?? '',
    );
  }
}

const String booksCsvTemplate =
    'date,tin,name,amount,reference\n'
    '01/15/2026,123-456-789-0000,Sample Customer Inc,50000.00,SI-0001\n';

const Map<String, List<String>> _aliases = {
  'date': ['date', 'invoice_date', 'invoice date'],
  'tin': ['tin', 'customer_tin', 'customer tin', 'payor_tin'],
  'name': ['name', 'customer', 'customer_name', 'customer name'],
  'amount': ['amount', 'income', 'net_amount', 'net amount', 'net of vat'],
  'reference': ['reference', 'ref', 'invoice', 'invoice_no', 'invoice no'],
};

/// Reads a sales / income listing by column name. Rows that cannot be read are
/// reported with their line number and left out — never guessed at.
({List<BookedIncome> rows, List<String> errors}) parseBooksCsv(String text) {
  final table = parseCsv(text);
  final rows = <BookedIncome>[];
  final errors = <String>[];
  if (table.isEmpty) return (rows: rows, errors: ['Nothing to read.']);

  final head = table.first.map((h) => h.trim().toLowerCase()).toList();
  final col = <String, int>{};
  for (final e in _aliases.entries) {
    col[e.key] = head.indexWhere(e.value.contains);
  }
  for (final need in ['date', 'tin', 'amount']) {
    if (col[need]! < 0) errors.add('Missing column "$need" in the first row.');
  }
  if (errors.isNotEmpty) return (rows: rows, errors: errors);

  String cell(List<String> r, String name) {
    final i = col[name]!;
    return i < 0 || i >= r.length ? '' : r[i].trim();
  }

  for (var n = 1; n < table.length; n++) {
    final r = table[n];
    final at = 'Row ${n + 1}';
    final date = parseDate(cell(r, 'date'));
    final tin = parseTin(cell(r, 'tin'));
    final amount = parseCentavos(cell(r, 'amount'));
    if (date == null) {
      errors.add(
        '$at: date "${cell(r, 'date')}" is not MM/DD/YYYY or YYYY-MM-DD.',
      );
    } else if (tin == null) {
      errors.add('$at: TIN "${cell(r, 'tin')}" is not 9 digits (plus branch).');
    } else if (amount == null) {
      errors.add('$at: amount "${cell(r, 'amount')}" is not a peso amount.');
    } else {
      rows.add(
        BookedIncome(
          tin: tin.base,
          name: cell(r, 'name'),
          date: date,
          amount: amount,
          reference: cell(r, 'reference'),
        ),
      );
    }
  }
  return (rows: rows, errors: errors);
}
