import 'package:flutter_test/flutter_test.dart';
import 'package:sawt2307/domain/books.dart';
import 'package:sawt2307/domain/certificate.dart';
import 'package:sawt2307/domain/dates.dart';
import 'package:sawt2307/domain/matcher.dart';

import 'fixtures.dart';

BookedIncome booked(String tin, String date, int amount, {String name = ''}) =>
    BookedIncome(tin: tin, name: name, date: parseDate(date)!, amount: amount);

const q1 = ReturnPeriod(year: 2026, endMonth: 3, months: 3);

void main() {
  group('books CSV', () {
    test('the template reads back', () {
      final r = parseBooksCsv(booksCsvTemplate);
      expect(r.errors, isEmpty);
      expect(r.rows.single.tin, '123456789');
      expect(r.rows.single.amount, 5000000);
      expect(r.rows.single.reference, 'SI-0001');
    });

    test('columns are found by name, in any order, with aliases', () {
      final r = parseBooksCsv(
        'Customer,Net Amount,Invoice Date,Customer TIN\n'
        'ABC,"1,500.50",2026-02-10,444555666\n',
      );
      expect(r.errors, isEmpty);
      expect(r.rows.single.name, 'ABC');
      expect(r.rows.single.amount, 150050);
      expect(r.rows.single.date, DateTime.utc(2026, 2, 10));
    });

    test('a missing required column stops the import', () {
      final r = parseBooksCsv('date,name,amount\n01/01/2026,ABC,5\n');
      expect(r.rows, isEmpty);
      expect(r.errors.single, contains('"tin"'));
    });

    test('bad rows are reported by line and left out', () {
      final r = parseBooksCsv(
        'date,tin,amount\n'
        '01/15/2026,444-555-666,100.00\n'
        '31/31/2026,444-555-666,100.00\n'
        '01/15/2026,44-55,100.00\n'
        '01/15/2026,444-555-666,abc\n',
      );
      expect(r.rows.length, 1);
      expect(r.errors.length, 3);
      expect(r.errors[0], startsWith('Row 3: date'));
      expect(r.errors[1], startsWith('Row 4: TIN'));
      expect(r.errors[2], startsWith('Row 5: amount'));
    });

    test('empty input', () {
      expect(parseBooksCsv('  \n').errors.single, 'Nothing to read.');
    });

    test('booked rows survive storage', () {
      final b = booked('444555666', '01/15/2026', 12345, name: 'ABC');
      expect(BookedIncome.fromJson(b.toJson())!.toJson(), b.toJson());
    });
  });

  group('reconcile', () {
    test('certificate and books agree', () {
      final r = reconcile(
        [cert()],
        [
          booked('444555666', '01/20/2026', 6000000),
          booked('444555666', '03/05/2026', 4000000),
        ],
        q1,
      );
      final p = r.payors.single;
      expect(p.status, MatchStatus.matched);
      expect(p.difference, 0);
      expect(p.creditAtRisk, 0);
      expect(r.certWithheld, 200000);
    });

    test('within the tolerance still agrees; one centavo beyond does not', () {
      final books = [booked('444555666', '01/20/2026', 10000100)];
      expect(
        reconcile([cert()], books, q1).payors.single.status,
        MatchStatus.matched,
      );
      expect(
        reconcile(
          [cert()],
          [booked('444555666', '01/20/2026', 10000101)],
          q1,
        ).payors.single.status,
        MatchStatus.booksOverCertificate,
      );
    });

    test(
      'certificate shows more income than the books: part of the credit is at risk',
      () {
        final r = reconcile(
          [cert()],
          [booked('444555666', '01/20/2026', 7500000)],
          q1,
        );
        final p = r.payors.single;
        expect(p.status, MatchStatus.certificateOverBooks);
        expect(p.difference, 2500000);
        expect(p.creditAtRisk, 50000); // a quarter of the 2,000.00 credit
        expect(r.creditAtRisk, 50000);
      },
    );

    test('credit at risk rounds half up to the centavo', () {
      // 1.00 excess on 3.00 of income with 0.05 withheld → 0.01666… → 0.02
      final c = cert(lines: [CertLine(atc: 'WC160', income: 300, withheld: 5)]);
      final r = reconcile(
        [c],
        [booked('444555666', '01/20/2026', 200)],
        q1,
        tolerance: 0,
      );
      expect(r.payors.single.creditAtRisk, 2);
    });

    test(
      'certificate from a customer with nothing booked: whole credit at risk',
      () {
        final r = reconcile([cert()], const [], q1);
        expect(r.payors.single.status, MatchStatus.certificateNotInBooks);
        expect(r.payors.single.creditAtRisk, 200000);
      },
    );

    test('books show more than the certificate: a 2307 may be missing', () {
      final r = reconcile(
        [cert()],
        [booked('444555666', '01/20/2026', 15000000)],
        q1,
      );
      expect(r.payors.single.status, MatchStatus.booksOverCertificate);
      expect(r.payors.single.difference, -5000000);
      expect(r.payors.single.creditAtRisk, 0);
    });

    test(
      'booked customer with no certificate is listed, with the name from the books',
      () {
        final r = reconcile(const [], [
          booked('777888999', '02/01/2026', 100000, name: 'Walang Sertipiko'),
        ], q1);
        expect(r.payors.single.status, MatchStatus.bookedNoCertificate);
        expect(r.payors.single.name, 'Walang Sertipiko');
        expect(r.bookedWithCertificate, 0);
        expect(r.bookedTotal, 100000);
      },
    );

    test('booked rows outside the period are ignored', () {
      final r = reconcile(
        [cert()],
        [
          booked('444555666', '01/20/2026', 10000000),
          booked('444555666', '04/01/2026', 999999),
        ],
        q1,
      );
      expect(r.payors.single.status, MatchStatus.matched);
    });

    test(
      'branches of one payor are matched together on the nine-digit TIN',
      () {
        final r = reconcile(
          [
            cert(id: 'a', payorTin: '444-555-666-0000'),
            cert(id: 'b', payorTin: '444-555-666-0001'),
          ],
          [booked('444555666', '01/20/2026', 20000000)],
          q1,
        );
        expect(r.payors.single.certificates, 2);
        expect(r.payors.single.status, MatchStatus.matched);
      },
    );

    test('problems are listed before agreements', () {
      final r = reconcile(
        [
          cert(id: 'a'),
          cert(
            id: 'b',
            payorTin: '777-888-999-0000',
            payorName: 'Walang Libro',
          ),
        ],
        [
          booked('444555666', '01/20/2026', 10000000),
          booked('123123123', '01/20/2026', 500),
        ],
        q1,
      );
      expect(r.payors.map((p) => p.status), [
        MatchStatus.certificateNotInBooks,
        MatchStatus.bookedNoCertificate,
        MatchStatus.matched,
      ]);
      expect(r.count(MatchStatus.matched), 1);
      expect(r.certIncome, 20000000);
    });
  });
}
