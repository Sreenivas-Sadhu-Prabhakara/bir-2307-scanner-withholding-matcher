/// Builds the Summary Alphalist of Withholding Taxes (SAWT) from confirmed
/// certificates: one row per payor and ATC, with control totals, as a CSV for
/// people and a DAT for the BIR's Alphalist Data Entry & Validation Module.
library;

import 'certificate.dart';
import 'csv.dart';
import 'money.dart';
import 'tin.dart';

class SawtRow {
  SawtRow({
    required this.seq,
    required this.tin,
    required this.branch,
    required this.name,
    required this.atc,
    required this.nature,
    required this.income,
    required this.withheld,
    required this.rateBp,
    required this.rateListed,
  });

  final int seq;
  final String tin;
  final String branch;
  final String name;
  final String atc;
  final String nature;
  final int income;
  final int withheld;

  /// Hundredths of a percent.
  final int rateBp;

  /// False when [rateBp] is only withheld ÷ income, not one of the listed
  /// rates — worth a look before filing.
  final bool rateListed;
}

class Sawt {
  Sawt({required this.rows, required this.excluded, required this.blocking});

  final List<SawtRow> rows;

  /// Certificates left out, each with the reason.
  final List<({Certificate certificate, String reason})> excluded;

  /// What stops a file being written at all (the taxpayer's own details).
  final List<String> blocking;

  int get totalIncome => rows.fold(0, (s, r) => s + r.income);
  int get totalWithheld => rows.fold(0, (s, r) => s + r.withheld);
  bool get canExport => blocking.isEmpty && rows.isNotEmpty;
}

/// Certificates that count for the return: confirmed by a person and free of
/// errors. The match and the SAWT both start from this list.
List<Certificate> countable(List<Certificate> all, Settings s) => [
  for (final c in all)
    if (c.confirmed && !hasError(checkCertificate(c, s))) c,
];

Sawt buildSawt(List<Certificate> all, Settings s) {
  final blocking = <String>[];
  final own = parseTin(s.tin);
  if (own == null) {
    blocking.add('Enter your own TIN in Settings.');
  } else if (own.branchPadded(s.branchWidth) == null) {
    blocking.add('Your branch code does not fit in ${s.branchWidth} digits.');
  }
  if (s.displayName.isEmpty) {
    blocking.add(
      'Enter your registered name (or last and first name) in Settings.',
    );
  } else if (datName(s.displayName).unsupported.isNotEmpty) {
    blocking.add(
      'Your name has characters the DAT cannot carry: '
      '${datName(s.displayName).unsupported}.',
    );
  }
  if (!RegExp(r'^\d{2,3}[A-Z]?$').hasMatch(s.rdo.trim().toUpperCase())) {
    blocking.add('Enter your RDO code (for example 050 or 25A) in Settings.');
  }

  final excluded = <({Certificate certificate, String reason})>[];
  final groups = <String, List<(Certificate, CertLine)>>{};
  for (final c in all) {
    final issues = checkCertificate(c, s);
    if (hasError(issues)) {
      excluded.add((
        certificate: c,
        reason: issues.firstWhere((i) => i.severity == Severity.error).message,
      ));
      continue;
    }
    if (!c.confirmed) {
      excluded.add((
        certificate: c,
        reason: 'Not yet confirmed against the paper.',
      ));
      continue;
    }
    final t = parseTin(c.payorTin)!;
    for (final l in c.lines) {
      // Head office and each branch of a payor are separate SAWT lines.
      final key = '${t.base}|${t.branchPadded(s.branchWidth)}|${l.atc}';
      groups.putIfAbsent(key, () => []).add((c, l));
    }
  }

  final keys = groups.keys.toList()..sort();
  final rows = <SawtRow>[];
  for (final key in keys) {
    final parts = key.split('|');
    final members = groups[key]!;
    final income = members.fold(0, (s, m) => s + m.$2.income);
    final withheld = members.fold(0, (s, m) => s + m.$2.withheld);
    final listed = matchRate(income, withheld, s.ratesBp);
    rows.add(
      SawtRow(
        seq: rows.length + 1,
        tin: parts[0],
        branch: parts[1],
        name: datName(members.first.$1.payorName).text,
        atc: parts[2],
        nature: members.first.$2.nature,
        income: income,
        withheld: withheld,
        rateBp: listed ?? impliedRate(income, withheld),
        rateListed: listed != null,
      ),
    );
  }
  return Sawt(rows: rows, excluded: excluded, blocking: blocking);
}

/// The SAWT as a spreadsheet: the schedule's columns, then the totals.
String sawtCsv(Sawt sawt, Settings s) {
  final own = parseTin(s.tin);
  final b = StringBuffer()
    ..writeln(csvLine(['SAWT for BIR Form', s.form]))
    ..writeln(csvLine(['Taxpayer TIN', own?.display ?? s.tin]))
    ..writeln(csvLine(['Taxpayer name', datName(s.displayName).text]))
    ..writeln(csvLine(['Return period', s.period.label]))
    ..writeln()
    ..writeln(
      csvLine([
        'Seq', 'Payor TIN', 'Branch', 'Payor name', 'ATC', //
        'Nature of income payment', 'Income payment', 'Rate %', 'Tax withheld',
      ]),
    );
  for (final r in sawt.rows) {
    b.writeln(
      csvLine([
        '${r.seq}', r.tin, r.branch, r.name, r.atc, r.nature, //
        plainCentavos(r.income),
        formatRate(r.rateBp),
        plainCentavos(r.withheld),
      ]),
    );
  }
  b.writeln(
    csvLine([
      '', '', '', 'TOTAL', '', '', //
      plainCentavos(sawt.totalIncome), '', plainCentavos(sawt.totalWithheld),
    ]),
  );
  return b.toString();
}

/// `<TIN><branch><MMYYYY><form>.DAT`
String sawtDatFileName(Settings s) {
  final own = parseTin(s.tin)!;
  final p = s.period;
  return '${own.base}${own.branchPadded(s.branchWidth)}'
      '${p.endMonth.toString().padLeft(2, '0')}${p.year}${s.form}.DAT';
}

/// The DAT: a header record, one detail record per row, a control record.
///
/// The field order is the single place to adjust if the BIR's module expects
/// something different — see the README, and always run the file through the
/// BIR validation module before submitting it.
String sawtDat(Sawt sawt, Settings s) {
  if (!sawt.canExport) {
    throw StateError('SAWT cannot be exported: ${sawt.blocking.join(' ')}');
  }
  final own = parseTin(s.tin)!;
  final branch = own.branchPadded(s.branchWidth)!;
  final period = s.period.mmYyyy;
  final form = s.form;
  String q(String v) => '"${datName(v).text}"';
  final individual = s.registeredName.trim().isEmpty;

  final out = <String>[
    [
      'HSAWT', 'H$form', own.base, branch, //
      q(individual ? '' : s.registeredName),
      q(individual ? s.lastName : ''),
      q(individual ? s.firstName : ''),
      q(individual ? s.middleName : ''),
      period, s.rdo.trim().toUpperCase(),
    ].join(','),
    for (final r in sawt.rows)
      [
        'DSAWT', 'D$form', '${r.seq}', r.tin, r.branch, //
        '"${r.name}"', '""', '""', '""', period, '', r.atc,
        formatRate(r.rateBp),
        plainCentavos(r.income),
        plainCentavos(r.withheld),
      ].join(','),
    [
      'CSAWT', 'C$form', own.base, branch, period, //
      plainCentavos(sawt.totalIncome), plainCentavos(sawt.totalWithheld),
    ].join(','),
  ];
  return '${out.join('\r\n')}\r\n';
}
