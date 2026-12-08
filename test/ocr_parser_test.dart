import 'package:flutter_test/flutter_test.dart';
import 'package:sawt2307/domain/dates.dart';
import 'package:sawt2307/domain/ocr_parser.dart';

import 'fixtures.dart';

void main() {
  group('reading a whole certificate', () {
    final c = parse2307Text(sample2307, id: 'x', ownTin: '111-222-333');

    test('period', () {
      expect(c.from, DateTime.utc(2026, 1, 1));
      expect(c.to, DateTime.utc(2026, 3, 31));
    });

    test('payee is the TIN that is ours; payor is the other one', () {
      expect(c.payeeTin, '111-222-333-0000');
      expect(c.payorTin, '444-555-666-0000');
      expect(c.payorName, 'MALAKING KLIYENTE CORP');
    });

    test('each ATC row: total income and tax withheld, in centavos', () {
      expect(c.lines.length, 2);
      expect(c.lines[0].atc, 'WC160');
      expect(c.lines[0].income, 10000000);
      expect(c.lines[0].withheld, 200000);
      expect(
        c.lines[0].nature,
        'Payments by top withholding agents - services',
      );
      expect(c.lines[1].atc, 'WC158');
      expect(c.lines[1].income, 5000000);
      expect(c.lines[1].withheld, 50000);
    });

    test('a clean reading leaves no notes and is still unconfirmed', () {
      expect(c.notes, isEmpty);
      expect(c.confirmed, isFalse);
      expect(c.rawText, sample2307);
    });
  });

  group('TIN assignment without knowing our own TIN', () {
    test('uses the Payor heading', () {
      final c = parse2307Text(sample2307, id: 'x');
      expect(c.payeeTin, '111-222-333-0000');
      expect(c.payorTin, '444-555-666-0000');
    });

    test('says so when our TIN is not on the paper', () {
      final c = parse2307Text(sample2307, id: 'x', ownTin: '999-888-777');
      expect(c.notes.join(' '), contains('Your TIN was not found'));
      expect(c.payorTin, '444-555-666-0000');
    });
  });

  group('period spellings', () {
    DateTime? fromOf(String periodLine) => parse2307Text(
      '$periodLine\nTIN 444-555-666-000\nWC160 100.00 2.00',
      id: 'x',
    ).from;

    test('slashes', () {
      expect(
        fromOf('For the Period From 01/01/2026 To 03/31/2026'),
        DateTime.utc(2026, 1, 1),
      );
    });
    test('digits boxed one by one', () {
      final c = parse2307Text(
        'For the Period From 0 4 0 1 2 0 2 6 To 0 6 3 0 2 0 2 6\nWC160 100.00 2.00',
        id: 'x',
      );
      expect(c.from, DateTime.utc(2026, 4, 1));
      expect(c.to, DateTime.utc(2026, 6, 30));
    });
    test('both dates run together', () {
      final c = parse2307Text(
        'Period 0701202609302026\nWC160 100.00 2.00',
        id: 'x',
      );
      expect(c.from, DateTime.utc(2026, 7, 1));
      expect(c.to, DateTime.utc(2026, 9, 30));
    });
    test('dates on the line after the label', () {
      final c = parse2307Text(
        '1 For the Period\n10012026 12312026\nWC160 100.00 2.00',
        id: 'x',
      );
      expect(c.from, DateTime.utc(2026, 10, 1));
      expect(c.to, DateTime.utc(2026, 12, 31));
    });
    test('an impossible date is not invented', () {
      final c = parse2307Text(
        'Period From 13/45/2026 To 03/31/2026\nWC160 100.00 2.00',
        id: 'x',
      );
      expect(c.from, isNull);
      expect(c.notes.join(' '), contains('period'));
    });
    test('the date digits are not mistaken for a TIN', () {
      final c = parse2307Text(
        'Period 01012026 03312026\nPayor TIN 444-555-666-000\nWC160 100.00 2.00',
        id: 'x',
      );
      expect(c.payorTin, '444-555-666-000');
    });
  });

  group('ATC rows', () {
    List<int> row(String line) {
      final c = parse2307Text(line, id: 'x');
      return [c.lines.single.income, c.lines.single.withheld];
    }

    test('income and tax only', () {
      expect(row('Rentals WI100 20,000.00 1,000.00'), [2000000, 100000]);
    });
    test('one month, total, tax', () {
      expect(row('WC160 50,000.00 50,000.00 1,000.00'), [5000000, 100000]);
    });
    test('two months, total, tax', () {
      expect(row('WC160 30,000.00 20,000.00 50,000.00 1,000.00'), [
        5000000,
        100000,
      ]);
    });
    test('amounts without centavos but with grouping', () {
      expect(row('WC160 50,000 1,000'), [5000000, 100000]);
    });
    test(
      'letters a recogniser confuses with digits are repaired in the code',
      () {
        final c = parse2307Text('Services W C 16O 50,000.00 1,000.00', id: 'x');
        expect(c.lines.single.atc, 'WC160');
        expect(
          parse2307Text('WIl58 100.00 1.00', id: 'x').lines.single.atc,
          'WI158',
        );
      },
    );
    test('an ordinary word is not taken for a code', () {
      expect(parse2307Text('WIBIS 100.00 1.00', id: 'x').lines, isEmpty);
    });

    test('Total column missed: months are added when a listed rate fits', () {
      final c = parse2307Text('WC158 30,000.00 20,000.00 500.00', id: 'x');
      expect(c.lines.single.income, 5000000);
      expect(c.lines.single.withheld, 50000);
      expect(c.notes.join(' '), contains('Total column was not read'));
    });

    test('months that do not add up are reported, not smoothed over', () {
      final c = parse2307Text(
        'WC160 30,000.00 20,000.00 55,000.00 1,100.00',
        id: 'x',
      );
      expect(c.lines.single.income, 5500000);
      expect(c.notes.join(' '), contains('do not add up'));
    });

    test('a single amount is kept as income and flagged', () {
      final c = parse2307Text('WC160 50,000.00', id: 'x');
      expect(c.lines.single.income, 5000000);
      expect(c.lines.single.withheld, 0);
      expect(c.notes.join(' '), contains('only one amount'));
    });

    test('cells on their own lines are gathered up to the next words', () {
      final c = parse2307Text(
        'WC160\n50,000.00\n50,000.00\n1,000.00\nTotal 50,000.00 1,000.00',
        id: 'x',
      );
      expect(c.lines.single.income, 5000000);
      expect(c.lines.single.withheld, 100000);
    });

    test('a Total row that disagrees with the rows read is reported', () {
      final c = parse2307Text(
        'WC160 50,000.00 1,000.00\nTotal 150,000.00 2,500.00',
        id: 'x',
      );
      expect(c.notes.join(' '), contains('Total row says 2,500.00'));
    });

    test('no coded row at all', () {
      final c = parse2307Text('some unrelated text 1,000.00', id: 'x');
      expect(c.lines, isEmpty);
      expect(c.notes.join(' '), contains('No ATC row'));
    });
  });

  group('payor name', () {
    test('on the same line after a colon', () {
      final c = parse2307Text(
        "Payor's Name: Tindahan ni Aling Nena\nWC160 100.00 2.00",
        id: 'x',
      );
      expect(c.payorName, 'Tindahan ni Aling Nena');
    });
    test('label lines are skipped to reach the value', () {
      final c = parse2307Text(
        "7 Payor's Name\n(Last Name, First Name, Middle Name)\nDELA CRUZ, JUAN SANTOS\nWC160 100.00 2.00",
        id: 'x',
      );
      expect(c.payorName, 'DELA CRUZ, JUAN SANTOS');
    });
  });

  group('rebuilding table rows from positioned fragments', () {
    test('cells read column by column come back row by row', () {
      const f = OcrFragment.new;
      final text = rebuildRows([
        // column 1 (ATC), then column 2 (income), then column 3 (tax)
        f('WC160', left: 300, top: 100, bottom: 120),
        f('WC158', left: 300, top: 130, bottom: 150),
        f('100,000.00', left: 500, top: 102, bottom: 121),
        f('50,000.00', left: 500, top: 131, bottom: 151),
        f('2,000.00', left: 700, top: 99, bottom: 119),
        f('500.00', left: 700, top: 133, bottom: 152),
        f('Services', left: 20, top: 101, bottom: 121),
      ]);
      expect(
        text,
        'Services  WC160  100,000.00  2,000.00\nWC158  50,000.00  500.00',
      );
      final c = parse2307Text(text, id: 'x');
      expect(c.lines.map((l) => l.withheld), [200000, 50000]);
    });

    test('nothing in, nothing out', () {
      expect(rebuildRows(const []), '');
    });
  });

  test('formatDate round trip of what was read', () {
    final c = parse2307Text(sample2307, id: 'x');
    expect(formatDate(c.to!), '03/31/2026');
  });
}
