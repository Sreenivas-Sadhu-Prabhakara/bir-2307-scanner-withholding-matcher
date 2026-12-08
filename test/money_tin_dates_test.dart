import 'package:flutter_test/flutter_test.dart';
import 'package:sawt2307/domain/csv.dart';
import 'package:sawt2307/domain/dates.dart';
import 'package:sawt2307/domain/money.dart';
import 'package:sawt2307/domain/tin.dart';

void main() {
  group('money', () {
    test('parses pesos to whole centavos', () {
      expect(parseCentavos('1,234.56'), 123456);
      expect(parseCentavos('₱ 1 234.5'), 123450);
      expect(parseCentavos('PHP 100'), 10000);
      expect(parseCentavos('0.07'), 7);
    });

    test('rejects what is not an amount', () {
      for (final bad in ['', 'abc', '-5', '1.234', '1.2.3', '12345678901']) {
        expect(parseCentavos(bad), isNull, reason: bad);
      }
    });

    test('formats without floating point', () {
      expect(formatCentavos(123456789), '1,234,567.89');
      expect(formatCentavos(5), '0.05');
      expect(formatCentavos(-100000), '-1,000.00');
      expect(plainCentavos(123456789), '1234567.89');
      // 0.1 + 0.2 in binary floats is not 0.3; in centavos it is.
      expect(
        parseCentavos('0.10')! + parseCentavos('0.20')!,
        parseCentavos('0.30'),
      );
    });

    test('rates', () {
      expect(parseRate('2'), 200);
      expect(parseRate('2.5%'), 250);
      expect(parseRate('101'), isNull);
      expect(formatRate(1500), '15.00');
      expect(formatRate(50), '0.50');
    });

    test('matchRate accepts a listed rate within one peso of rounding', () {
      const rates = [100, 200, 500, 1000, 1500];
      expect(matchRate(10000000, 200000, rates), 200);
      expect(matchRate(3333333, 66667, rates), 200); // 2% of 33,333.33
      expect(matchRate(3333333, 66700, rates), 200); // payor rounded up
      expect(matchRate(10000000, 300000, rates), isNull); // 3% not listed
      expect(matchRate(10000000, 200200, rates), isNull); // ₱2 off
      expect(matchRate(0, 0, rates), isNull);
    });

    test('impliedRate rounds half up to hundredths of a percent', () {
      expect(impliedRate(10000000, 300000), 300);
      expect(impliedRate(10000000, 12500), 13); // 0.125% → 0.13
      expect(impliedRate(0, 5), 0);
    });
  });

  group('TIN', () {
    test('reads 9, 12, 13 and 14 digit forms', () {
      expect(parseTin('123-456-789')!.base, '123456789');
      expect(parseTin('123-456-789')!.branch, '');
      expect(parseTin('123 456 789 000')!.branch, '000');
      expect(parseTin('1234567890001')!.branch, '0001');
      expect(parseTin('123-456-789-00012')!.branch, '00012');
      expect(parseTin('123-456-789-0000')!.display, '123-456-789-0000');
    });

    test('rejects other shapes', () {
      for (final bad in [
        '',
        '12345678',
        '1234567890',
        '123-456-78A',
        '123456789012345',
      ]) {
        expect(parseTin(bad), isNull, reason: bad);
      }
    });

    test('pads the branch to a width or says it does not fit', () {
      expect(parseTin('123-456-789')!.branchPadded(4), '0000');
      expect(parseTin('123-456-789-001')!.branchPadded(4), '0001');
      expect(parseTin('123-456-789-00012')!.branchPadded(4), '0012');
      expect(parseTin('123-456-789-12345')!.branchPadded(4), isNull);
      expect(parseTin('123-456-789-12345')!.branchPadded(5), '12345');
    });
  });

  group('dates and return period', () {
    test('parses both spellings and rejects impossible days', () {
      expect(parseDate('03/31/2026'), DateTime.utc(2026, 3, 31));
      expect(parseDate('2026-03-31'), DateTime.utc(2026, 3, 31));
      expect(parseDate('02/30/2026'), isNull);
      expect(parseDate('13/01/2026'), isNull);
      expect(parseDate('31 March'), isNull);
      expect(formatDate(DateTime.utc(2026, 1, 5)), '01/05/2026');
    });

    test('a calendar quarter', () {
      const q1 = ReturnPeriod(year: 2026, endMonth: 3, months: 3);
      expect(q1.start, DateTime.utc(2026, 1, 1));
      expect(q1.end, DateTime.utc(2026, 3, 31));
      expect(q1.mmYyyy, '03/2026');
      expect(q1.contains(DateTime.utc(2026, 3, 31)), isTrue);
      expect(q1.contains(DateTime.utc(2026, 4, 1)), isFalse);
      expect(q1.contains(DateTime.utc(2025, 12, 31)), isFalse);
    });

    test('a fiscal year that starts in the previous calendar year', () {
      const fy = ReturnPeriod(year: 2026, endMonth: 6, months: 12);
      expect(fy.start, DateTime.utc(2025, 7, 1));
      expect(fy.end, DateTime.utc(2026, 6, 30));
    });

    test('February ends on the right day in a leap year', () {
      expect(
        const ReturnPeriod(year: 2028, endMonth: 2, months: 3).end,
        DateTime.utc(2028, 2, 29),
      );
    });
  });

  group('csv', () {
    test('reads quotes, doubled quotes, CRLF, tabs and a BOM', () {
      expect(parseCsv('﻿a,b\r\n"x, y","say ""hi"""\r\n\r\n1\t2\n'), [
        ['a', 'b'],
        ['x, y', 'say "hi"'],
        ['1', '2'],
      ]);
    });

    test('writes fields a spreadsheet cannot run as a formula', () {
      expect(csvLine(['a', 'b,c', 'say "hi"']), 'a,"b,c","say ""hi"""');
      expect(csvField('=SUM(A1)'), "'=SUM(A1)");
      expect(csvField('-5'), "'-5");
    });
  });
}
