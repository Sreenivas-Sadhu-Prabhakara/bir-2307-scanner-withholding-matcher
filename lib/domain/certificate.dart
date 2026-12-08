/// One BIR Form 2307 as captured, and the taxpayer's own settings.
library;

import 'dates.dart';
import 'money.dart';
import 'tin.dart';

/// One row of Part III: an ATC with its income payment and tax withheld for
/// the quarter.
class CertLine {
  CertLine({
    required this.atc,
    this.nature = '',
    required this.income,
    required this.withheld,
  });

  String atc;
  String nature;
  int income;
  int withheld;

  Map<String, Object?> toJson() => {
    'atc': atc,
    'nature': nature,
    'income': income,
    'withheld': withheld,
  };

  static CertLine fromJson(Map<String, Object?> j) => CertLine(
    atc: j['atc'] as String? ?? '',
    nature: j['nature'] as String? ?? '',
    income: (j['income'] as num?)?.toInt() ?? 0,
    withheld: (j['withheld'] as num?)?.toInt() ?? 0,
  );
}

class Certificate {
  Certificate({
    required this.id,
    this.payeeTin = '',
    this.payorTin = '',
    this.payorName = '',
    this.from,
    this.to,
    List<CertLine>? lines,
    this.confirmed = false,
    this.source = 'typed',
    this.rawText = '',
    List<String>? notes,
  }) : lines = lines ?? <CertLine>[],
       notes = notes ?? <String>[];

  final String id;

  /// TINs are kept as typed/read; [parseTin] interprets them.
  String payeeTin;
  String payorTin;
  String payorName;
  DateTime? from;
  DateTime? to;
  List<CertLine> lines;

  /// A reading is a draft until a person has compared it with the paper.
  /// Only confirmed certificates reach the match and the SAWT.
  bool confirmed;

  /// 'photo', 'text' or 'typed'.
  String source;

  /// What the reader saw, kept so the person can check against it.
  String rawText;

  /// What the reader was unsure of.
  List<String> notes;

  int get income => lines.fold(0, (s, l) => s + l.income);
  int get withheld => lines.fold(0, (s, l) => s + l.withheld);

  Map<String, Object?> toJson() => {
    'id': id,
    'payeeTin': payeeTin,
    'payorTin': payorTin,
    'payorName': payorName,
    'from': from == null ? null : isoDate(from!),
    'to': to == null ? null : isoDate(to!),
    'lines': [for (final l in lines) l.toJson()],
    'confirmed': confirmed,
    'source': source,
    'rawText': rawText,
    'notes': notes,
  };

  static Certificate fromJson(Map<String, Object?> j) => Certificate(
    id: j['id'] as String,
    payeeTin: j['payeeTin'] as String? ?? '',
    payorTin: j['payorTin'] as String? ?? '',
    payorName: j['payorName'] as String? ?? '',
    from: parseDate(j['from'] as String? ?? ''),
    to: parseDate(j['to'] as String? ?? ''),
    lines: [
      for (final l in (j['lines'] as List? ?? const []))
        CertLine.fromJson((l as Map).cast<String, Object?>()),
    ],
    confirmed: j['confirmed'] as bool? ?? false,
    source: j['source'] as String? ?? 'typed',
    rawText: j['rawText'] as String? ?? '',
    notes: [...(j['notes'] as List? ?? const []).cast<String>()],
  );
}

/// Returns a SAWT can be attached to. The list is a starting point — check
/// current rules for the return you file.
const List<String> kReturnForms = [
  '1701Q', '1701', '1702Q', '1702', '2550Q', '2551Q', //
];

/// Who is claiming the credit, for which return, and the editable parameters.
class Settings {
  Settings({
    this.tin = '',
    this.registeredName = '',
    this.lastName = '',
    this.firstName = '',
    this.middleName = '',
    this.rdo = '',
    this.form = '1701Q',
    int? year,
    this.endMonth = 3,
    this.months = 3,
    this.branchWidth = 4,
    this.tolerance = 100,
    List<int>? ratesBp,
  }) : year = year ?? 2026,
       ratesBp = ratesBp ?? [100, 200, 500, 1000, 1500];

  /// Own TIN with branch, as typed.
  String tin;

  /// Non-individuals: registered name. Individuals: leave blank and fill the
  /// three name parts.
  String registeredName;
  String lastName;
  String firstName;
  String middleName;
  String rdo;
  String form;
  int year;
  int endMonth;
  int months;

  /// Digits of the branch code in the DAT. Check current rules.
  int branchWidth;

  /// Centavos within which booked income and certificate income "agree".
  int tolerance;

  /// Withholding rates (hundredths of a percent) the arithmetic check accepts
  /// without comment. A starting list — check current rules.
  List<int> ratesBp;

  ReturnPeriod get period =>
      ReturnPeriod(year: year, endMonth: endMonth, months: months);

  String get ownBase => tinBase(tin);

  String get displayName => registeredName.trim().isNotEmpty
      ? registeredName.trim()
      : [
          lastName,
          firstName,
          middleName,
        ].map((s) => s.trim()).where((s) => s.isNotEmpty).join(', ');

  Map<String, Object?> toJson() => {
    'tin': tin,
    'registeredName': registeredName,
    'lastName': lastName,
    'firstName': firstName,
    'middleName': middleName,
    'rdo': rdo,
    'form': form,
    'year': year,
    'endMonth': endMonth,
    'months': months,
    'branchWidth': branchWidth,
    'tolerance': tolerance,
    'ratesBp': ratesBp,
  };

  static Settings fromJson(Map<String, Object?> j) => Settings(
    tin: j['tin'] as String? ?? '',
    registeredName: j['registeredName'] as String? ?? '',
    lastName: j['lastName'] as String? ?? '',
    firstName: j['firstName'] as String? ?? '',
    middleName: j['middleName'] as String? ?? '',
    rdo: j['rdo'] as String? ?? '',
    form: j['form'] as String? ?? '1701Q',
    year: (j['year'] as num?)?.toInt(),
    endMonth: (j['endMonth'] as num?)?.toInt() ?? 3,
    months: (j['months'] as num?)?.toInt() ?? 3,
    branchWidth: (j['branchWidth'] as num?)?.toInt() ?? 4,
    tolerance: (j['tolerance'] as num?)?.toInt() ?? 100,
    ratesBp: (j['ratesBp'] as List?)?.map((e) => (e as num).toInt()).toList(),
  );
}

enum Severity { error, warning }

class Issue {
  const Issue(this.severity, this.message);
  const Issue.error(this.message) : severity = Severity.error;
  const Issue.warning(this.message) : severity = Severity.warning;

  final Severity severity;
  final String message;

  @override
  String toString() => '${severity.name}: $message';
}

final RegExp atcPattern = RegExp(r'^W[ICVB]\d{3}$');

/// Everything wrong or doubtful about one certificate, judged against the
/// taxpayer's settings. An error keeps the certificate out of the SAWT; a
/// warning is shown and left to the person.
List<Issue> checkCertificate(Certificate c, Settings s) {
  final issues = <Issue>[];
  final period = s.period;

  final payor = parseTin(c.payorTin);
  if (payor == null) {
    issues.add(
      const Issue.error(
        'Payor TIN must be 9 digits, plus 3 to 5 branch digits if shown.',
      ),
    );
  } else {
    if (payor.branchPadded(s.branchWidth) == null) {
      issues.add(
        Issue.error(
          'Payor branch code "${payor.branch}" does not fit in '
          '${s.branchWidth} digits (see Settings).',
        ),
      );
    }
    if (s.ownBase.isNotEmpty && payor.base == s.ownBase) {
      issues.add(
        const Issue.error(
          'Payor TIN is your own TIN. The payor is the customer who withheld.',
        ),
      );
    }
  }

  if (c.payeeTin.trim().isNotEmpty) {
    final payee = parseTin(c.payeeTin);
    if (payee == null) {
      issues.add(
        const Issue.warning(
          'Payee TIN on the certificate is not a '
          'valid TIN shape. Check it against the paper.',
        ),
      );
    } else if (s.ownBase.isNotEmpty && payee.base != s.ownBase) {
      issues.add(
        const Issue.error(
          'Payee TIN on the certificate is not your TIN. A 2307 made out to '
          'someone else cannot support your credit.',
        ),
      );
    }
  }

  if (c.payorName.trim().isEmpty) {
    issues.add(const Issue.error('Payor name is missing.'));
  } else if (datName(c.payorName).unsupported.isNotEmpty) {
    issues.add(
      Issue.error(
        'Payor name has characters the DAT cannot carry: '
        '${datName(c.payorName).unsupported}. Retype them in plain letters.',
      ),
    );
  }

  if (c.from == null || c.to == null) {
    issues.add(const Issue.error('Period From and To dates are needed.'));
  } else if (c.to!.isBefore(c.from!)) {
    issues.add(const Issue.error('Period To is before Period From.'));
  } else if (!period.contains(c.from!) || !period.contains(c.to!)) {
    issues.add(
      Issue.error(
        'Certificate period ${formatDate(c.from!)}–${formatDate(c.to!)} is '
        'outside the return period ${period.label}.',
      ),
    );
  }

  if (c.lines.isEmpty) {
    issues.add(
      const Issue.error(
        'No income line. Add the ATC, income '
        'payment and tax withheld.',
      ),
    );
  }
  for (var i = 0; i < c.lines.length; i++) {
    final l = c.lines[i];
    final at = 'Line ${i + 1}';
    if (!atcPattern.hasMatch(l.atc)) {
      issues.add(
        Issue.error(
          '$at: ATC "${l.atc}" is not in the form W + '
          'I/C/V/B + three digits (for example WC160).',
        ),
      );
    }
    if (l.income <= 0) {
      issues.add(Issue.error('$at: income payment must be more than zero.'));
    } else if (l.withheld <= 0) {
      issues.add(Issue.error('$at: tax withheld must be more than zero.'));
    } else if (l.withheld >= l.income) {
      issues.add(
        Issue.error('$at: tax withheld is not less than the income payment.'),
      );
    } else if (matchRate(l.income, l.withheld, s.ratesBp) == null) {
      issues.add(
        Issue.warning(
          '$at: ${formatCentavos(l.withheld)} on ${formatCentavos(l.income)} '
          'is ${formatRate(impliedRate(l.income, l.withheld))}%, which is '
          'not one of your listed rates. Check the amounts against the paper.',
        ),
      );
    }
  }
  return issues;
}

bool hasError(List<Issue> issues) =>
    issues.any((i) => i.severity == Severity.error);

/// Certificates that look like the same paper captured twice: same payor,
/// period, and line amounts. Returns the ids involved.
Set<String> duplicateIds(List<Certificate> certs) {
  final seen = <String, String>{};
  final dupes = <String>{};
  for (final c in certs) {
    final key = [
      tinBase(c.payorTin),
      c.from == null ? '' : isoDate(c.from!),
      c.to == null ? '' : isoDate(c.to!),
      for (final l in c.lines) '${l.atc}:${l.income}:${l.withheld}',
    ].join('|');
    final first = seen[key];
    if (first == null) {
      seen[key] = c.id;
    } else {
      dupes
        ..add(first)
        ..add(c.id);
    }
  }
  return dupes;
}

/// A name made safe for the DAT: upper case, Ñ written as N, commas and
/// double quotes dropped. [unsupported] lists what is left that is not plain
/// ASCII print — those must be retyped by a person, not guessed at.
({String text, String unsupported}) datName(String name) {
  final t = name
      .toUpperCase()
      .replaceAll('Ñ', 'N')
      .replaceAll(RegExp(r'[",]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final bad = RegExp(r'[^\x20-\x7E]').allMatches(t).map((m) => m[0]).toSet();
  return (text: t, unsupported: bad.join(' '));
}
