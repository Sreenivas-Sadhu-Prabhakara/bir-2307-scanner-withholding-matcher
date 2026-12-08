/// Reconciles what the certificates say customers paid with what the books
/// say they were billed, customer by customer, for the return period.
///
/// Why it matters: a creditable withholding tax is claimed against the tax on
/// income that is itself declared. A certificate for income that is not in the
/// books is a credit at risk; booked income with no certificate is a credit
/// not yet claimable.
library;

import 'books.dart';
import 'certificate.dart';
import 'dates.dart';
import 'tin.dart';

enum MatchStatus {
  /// Certificate income and booked income agree within the tolerance.
  matched,

  /// The certificates show more income than the books.
  certificateOverBooks,

  /// The books show more income than the certificates.
  booksOverCertificate,

  /// A certificate from a customer with no booked income in the period.
  certificateNotInBooks,

  /// Booked income from a customer who gave no certificate.
  bookedNoCertificate,
}

class PayorMatch {
  PayorMatch({
    required this.tin,
    required this.name,
    required this.certificates,
    required this.certIncome,
    required this.certWithheld,
    required this.booked,
    required this.status,
  });

  final String tin;
  final String name;
  final int certificates;
  final int certIncome;
  final int certWithheld;
  final int booked;
  final MatchStatus status;

  /// Certificate income less booked income.
  int get difference => certIncome - booked;

  /// The part of this customer's tax credit that rests on income the books do
  /// not show: the whole credit when nothing is booked, otherwise the credit
  /// in proportion to the excess. Rounded half up, to the centavo.
  int get creditAtRisk {
    if (difference <= 0 || certIncome <= 0) return 0;
    if (status == MatchStatus.certificateNotInBooks) return certWithheld;
    if (status != MatchStatus.certificateOverBooks) return 0;
    return (2 * certWithheld * difference + certIncome) ~/ (2 * certIncome);
  }
}

class Reconciliation {
  Reconciliation(this.payors);

  /// Problems first, then by size of difference.
  final List<PayorMatch> payors;

  int _sum(int Function(PayorMatch) f) => payors.fold(0, (s, p) => s + f(p));

  int get certIncome => _sum((p) => p.certIncome);
  int get certWithheld => _sum((p) => p.certWithheld);

  /// Booked income from customers who did give a certificate.
  int get bookedWithCertificate =>
      _sum((p) => p.certificates > 0 ? p.booked : 0);
  int get bookedTotal => _sum((p) => p.booked);
  int get creditAtRisk => _sum((p) => p.creditAtRisk);
  int count(MatchStatus s) => payors.where((p) => p.status == s).length;
}

/// [certificates] must already be the ones that count (confirmed, no errors).
/// Booked rows dated outside [period] are ignored.
Reconciliation reconcile(
  List<Certificate> certificates,
  List<BookedIncome> books,
  ReturnPeriod period, {
  int tolerance = 100,
}) {
  final tins = <String>[];
  final names = <String, String>{};
  final certIncome = <String, int>{};
  final certWithheld = <String, int>{};
  final certCount = <String, int>{};
  final booked = <String, int>{};

  void see(String tin, String name) {
    if (!names.containsKey(tin)) tins.add(tin);
    if ((names[tin] ?? '').isEmpty) names[tin] = name.trim();
  }

  for (final c in certificates) {
    final tin = tinBase(c.payorTin);
    if (tin.isEmpty) continue;
    see(tin, c.payorName);
    certIncome[tin] = (certIncome[tin] ?? 0) + c.income;
    certWithheld[tin] = (certWithheld[tin] ?? 0) + c.withheld;
    certCount[tin] = (certCount[tin] ?? 0) + 1;
  }
  for (final b in books) {
    if (!period.contains(b.date)) continue;
    see(b.tin, b.name);
    booked[b.tin] = (booked[b.tin] ?? 0) + b.amount;
  }

  final out = <PayorMatch>[];
  for (final tin in tins) {
    final ci = certIncome[tin] ?? 0;
    final bk = booked[tin] ?? 0;
    final n = certCount[tin] ?? 0;
    final MatchStatus status;
    if (n == 0) {
      status = MatchStatus.bookedNoCertificate;
    } else if (!booked.containsKey(tin)) {
      status = MatchStatus.certificateNotInBooks;
    } else if ((ci - bk).abs() <= tolerance) {
      status = MatchStatus.matched;
    } else {
      status = ci > bk
          ? MatchStatus.certificateOverBooks
          : MatchStatus.booksOverCertificate;
    }
    out.add(
      PayorMatch(
        tin: tin,
        name: names[tin] ?? '',
        certificates: n,
        certIncome: ci,
        certWithheld: certWithheld[tin] ?? 0,
        booked: bk,
        status: status,
      ),
    );
  }

  int rank(PayorMatch p) => switch (p.status) {
    MatchStatus.certificateNotInBooks => 0,
    MatchStatus.certificateOverBooks => 1,
    MatchStatus.booksOverCertificate => 2,
    MatchStatus.bookedNoCertificate => 3,
    MatchStatus.matched => 4,
  };
  out.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : b.difference.abs().compareTo(a.difference.abs());
  });
  return Reconciliation(out);
}
