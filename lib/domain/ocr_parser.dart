/// Turns the text read off a BIR Form 2307 into a draft [Certificate].
///
/// The reader is deliberately modest: it pulls out what it can find, says what
/// it was unsure of in [Certificate.notes], and never marks its own work as
/// confirmed. A person compares the draft with the paper before it counts.
library;

import 'certificate.dart';
import 'dates.dart';
import 'money.dart';
import 'tin.dart';

/// One piece of text from the text recogniser with where it sat on the page.
class OcrFragment {
  const OcrFragment(
    this.text, {
    required this.left,
    required this.top,
    required this.bottom,
  });
  final String text;
  final double left;
  final double top;
  final double bottom;
}

/// A text recogniser returns a table cell by cell, often column by column.
/// The 2307 is read row by row (ATC, amounts, tax withheld on one line), so
/// fragments whose vertical centres share a band are put back on one line,
/// left to right.
String rebuildRows(List<OcrFragment> fragments) {
  final sorted = [...fragments]..sort((a, b) => a.top.compareTo(b.top));
  final rows = <List<OcrFragment>>[];
  for (final f in sorted) {
    final centre = (f.top + f.bottom) / 2;
    final row = rows.isEmpty ? null : rows.last;
    if (row != null && centre >= row.first.top && centre <= row.first.bottom) {
      row.add(f);
    } else {
      rows.add([f]);
    }
  }
  return rows
      .map((r) {
        r.sort((a, b) => a.left.compareTo(b.left));
        return r.map((f) => f.text.trim()).join('  ');
      })
      .join('\n');
}

// W + I/C/V/B + three digits, allowing a stray space and the letters a
// recogniser confuses with digits.
final _atcRe = RegExp(r'\bW\s?([ICVB])\s?([0-9OoIlSB]{3})\b');

// 1,234.56 · 1234.56 · 1,234 (grouped, no centavos). A bare run of digits is
// not taken as money: it is as likely a date, a TIN or a ZIP code.
final _amountRe = RegExp(
  r'(?<![\d.,])(?:\d{1,3}(?:,\d{3})+(?:\.\d{2})?|\d+\.\d{2})(?![\d,]|\.\d)',
);

// Printed forms box the TIN in groups with " - " between them.
final _tinRe = RegExp(
  r'(?<![\d.,])(\d{3})[ -]{0,3}(\d{3})[ -]{0,3}(\d{3})(?:[ -]{0,3}(\d{3,5}))?(?![\d,]|\.\d)',
);

String? _readAtc(RegExpMatch m) {
  final digits = m[2]!
      .replaceAll(RegExp('[Oo]'), '0')
      .replaceAll(RegExp('[Il]'), '1')
      .replaceAll('S', '5')
      .replaceAll('B', '8');
  // At least one real digit, or an ordinary word would pass as a code.
  if (!RegExp(r'\d').hasMatch(m[2]!)) return null;
  return 'W${m[1]}$digits';
}

List<int> _amounts(String s) => [
  for (final m in _amountRe.allMatches(s)) parseCentavos(m[0]!)!,
];

/// Box-by-box digits ("0 1 0 1 2 0 2 6") joined back into numbers.
String _joinSpacedDigits(String s) =>
    s.replaceAllMapped(RegExp(r'(?<=(?<!\d)\d) (?=\d(?!\d))'), (_) => '');

List<DateTime> _dates(String input) {
  final out = <DateTime>[];
  // From and To boxes read as one sixteen-digit run.
  final s = input.replaceAllMapped(
    RegExp(r'(?<!\d)(\d{8})(\d{8})(?!\d)'),
    (m) => '${m[1]} ${m[2]}',
  );
  final re = RegExp(
    r'(?<!\d)(\d{2})\s*[/\-. ]?\s*(\d{2})\s*[/\-. ]?\s*((?:19|20)\d{2})(?!\d)',
  );
  for (final m in re.allMatches(s)) {
    final d = parseDate('${m[1]}/${m[2]}/${m[3]}');
    if (d != null) out.add(d);
  }
  return out;
}

bool _isLabel(String line) => RegExp(
  r'^\W*(\d+[A-Z]?\s+)?(\(?last name|registered (name|address)|'
  r'zip|foreign address|taxpayer|tin\b|part\s+[IVX]+|payee|payor)',
  caseSensitive: false,
).hasMatch(line);

/// Reads the text of one certificate. [ownTin] (the user's TIN) settles which
/// of the two TINs on the form is the payee's.
Certificate parse2307Text(
  String text, {
  required String id,
  String ownTin = '',
  List<int> ratesBp = const [100, 200, 500, 1000, 1500],
  String source = 'text',
}) {
  final notes = <String>[];
  final lines = text
      .split('\n')
      .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((l) => l.isNotEmpty)
      .toList();

  // ---- Part III rows -------------------------------------------------------
  final certLines = <CertLine>[];
  var firstAtcLine = lines.length;
  var totalRowWithheld = 0;
  var totalRows = 0;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final m = _atcRe.firstMatch(line);
    final atc = m == null ? null : _readAtc(m);
    if (m == null || atc == null) {
      if (i > firstAtcLine &&
          RegExp(r'^\W*total\b', caseSensitive: false).hasMatch(line)) {
        final a = _amounts(line);
        if (a.length >= 2) {
          totalRowWithheld += a.last;
          totalRows++;
        }
      }
      continue;
    }
    if (i < firstAtcLine) firstAtcLine = i;

    var amounts = _amounts(line.substring(m.end));
    // Some recognisers put each cell on its own line; take the amount-only
    // lines that follow, up to the next coded row.
    for (
      var j = i + 1;
      amounts.length < 5 && j < lines.length && j <= i + 5;
      j++
    ) {
      // Only when the coded row itself had none: otherwise a Total row whose
      // label was lost would be swallowed as extra columns.
      if (line.substring(m.end).contains(_amountRe)) break;
      if (RegExp(r'[A-Za-z]').hasMatch(lines[j])) break;
      amounts = [...amounts, ..._amounts(lines[j])];
    }

    final nature = line
        .substring(0, m.start)
        .replaceAll(RegExp(r'^\W+|\W+$'), '');
    var income = 0;
    var withheld = 0;
    if (amounts.isEmpty) {
      notes.add('$atc: no amounts could be read on this row.');
    } else if (amounts.length == 1) {
      income = amounts.single;
      notes.add('$atc: only one amount was read. Enter the tax withheld.');
    } else {
      // Columns: month 1, month 2, month 3, total, tax withheld.
      withheld = amounts.last;
      final total = amounts[amounts.length - 2];
      final months = amounts.sublist(0, amounts.length - 2);
      final monthSum = months.fold(0, (s, a) => s + a);
      income = total;
      if (months.isNotEmpty && monthSum != total) {
        // The Total cell may have been missed: then every amount before the
        // tax is a month. Prefer whichever reading a listed rate explains.
        final allMonths = monthSum + total;
        if (matchRate(total, withheld, ratesBp) == null &&
            matchRate(allMonths, withheld, ratesBp) != null) {
          income = allMonths;
          notes.add(
            '$atc: the Total column was not read; the monthly '
            'amounts were added up instead.',
          );
        } else {
          notes.add(
            '$atc: the monthly amounts do not add up to the total '
            '(${formatCentavos(monthSum)} vs ${formatCentavos(total)}).',
          );
        }
      }
    }
    certLines.add(
      CertLine(atc: atc, nature: nature, income: income, withheld: withheld),
    );
  }
  if (certLines.isEmpty) {
    notes.add(
      'No ATC row (such as WC160) was found. Add the income lines by hand.',
    );
  } else if (totalRows > 0) {
    final sum = certLines.fold(0, (s, l) => s + l.withheld);
    if (sum != totalRowWithheld) {
      notes.add(
        'The rows read add up to ${formatCentavos(sum)} tax withheld '
        'but the Total row says ${formatCentavos(totalRowWithheld)}. '
        'A row may be missing or misread.',
      );
    }
  }

  // ---- Header: period, TINs, payor name -----------------------------------
  final header = lines.sublist(0, firstAtcLine);

  var dates = <DateTime>[];
  final periodAt = header.indexWhere(
    (l) => RegExp(r'period', caseSensitive: false).hasMatch(l),
  );
  if (periodAt >= 0) {
    final end = periodAt + 3 > header.length ? header.length : periodAt + 3;
    dates = _dates(_joinSpacedDigits(header.sublist(periodAt, end).join('  ')));
  }
  if (dates.length < 2) dates = _dates(header.join('  '));
  DateTime? from;
  DateTime? to;
  if (dates.length >= 2) {
    from = dates[0];
    to = dates[1];
  } else {
    notes.add('The period (From / To) could not be read.');
  }

  // TINs: a line that already gave up a date is skipped, since eight date
  // digits beside each other can look like the start of a TIN.
  final tins = <({Tin tin, int line})>[];
  for (var i = 0; i < header.length; i++) {
    if (_dates(_joinSpacedDigits(header[i])).isNotEmpty) continue;
    for (final m in _tinRe.allMatches(header[i])) {
      tins.add((tin: Tin('${m[1]}${m[2]}${m[3]}', m[4] ?? ''), line: i));
    }
  }
  final own = tinBase(ownTin);
  Tin? payee;
  Tin? payor;
  if (own.isNotEmpty && tins.any((t) => t.tin.base == own)) {
    payee = tins.firstWhere((t) => t.tin.base == own).tin;
    final others = tins.where((t) => t.tin.base != own);
    payor = others.isEmpty ? null : others.first.tin;
  } else {
    final payorAt = header.indexWhere(
      (l) => RegExp(r'payor', caseSensitive: false).hasMatch(l),
    );
    if (payorAt >= 0) {
      final after = tins.where((t) => t.line >= payorAt);
      final before = tins.where((t) => t.line < payorAt);
      payor = after.isEmpty ? null : after.first.tin;
      payee = before.isEmpty ? null : before.first.tin;
    } else {
      if (tins.isNotEmpty) payee = tins[0].tin;
      if (tins.length > 1) payor = tins[1].tin;
    }
    if (own.isNotEmpty) {
      notes.add(
        'Your TIN was not found on this certificate. Check that it '
        'is made out to you.',
      );
    }
  }
  if (payor == null) notes.add('The payor TIN could not be read.');

  var payorName = '';
  final nameAt = header.indexWhere(
    (l) => RegExp(r"payor.{0,3}s?\s+name", caseSensitive: false).hasMatch(l),
  );
  if (nameAt >= 0) {
    // "Payor's Name: ABC Corp" on one line (typed or pasted text).
    final colon = header[nameAt].indexOf(':');
    if (colon >= 0 &&
        RegExp(r'[A-Za-z]{2}').hasMatch(header[nameAt].substring(colon))) {
      payorName = header[nameAt].substring(colon + 1).trim();
    }
    for (var i = nameAt + 1; i < header.length && i <= nameAt + 3; i++) {
      final l = header[i];
      if (payorName.isNotEmpty) break;
      if (_isLabel(l) || !RegExp(r'[A-Za-z]{2}').hasMatch(l)) continue;
      payorName = l;
      break;
    }
  }
  if (payorName.isEmpty) notes.add('The payor name could not be read.');

  return Certificate(
    id: id,
    payeeTin: payee?.display ?? '',
    payorTin: payor?.display ?? '',
    payorName: payorName,
    from: from,
    to: to,
    lines: certLines,
    source: source,
    rawText: text,
    notes: notes,
  );
}
