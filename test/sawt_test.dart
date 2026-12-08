import 'package:flutter_test/flutter_test.dart';
import 'package:sawt2307/domain/certificate.dart';
import 'package:sawt2307/domain/csv.dart';
import 'package:sawt2307/domain/ocr_parser.dart';
import 'package:sawt2307/domain/sawt.dart';

import 'fixtures.dart';

void main() {
  group('which certificates count', () {
    test('unconfirmed readings are left out and say why', () {
      final s = buildSawt([cert(confirmed: false)], settings());
      expect(s.rows, isEmpty);
      expect(s.excluded.single.reason, contains('Not yet confirmed'));
      expect(s.canExport, isFalse);
    });

    test('a certificate with an error is left out with its first error', () {
      final s = buildSawt([
        cert(from: '04/01/2026', to: '06/30/2026'),
      ], settings());
      expect(s.rows, isEmpty);
      expect(s.excluded.single.reason, contains('outside the return period'));
    });

    test('warnings do not exclude', () {
      final odd = cert(
        lines: [CertLine(atc: 'WC160', income: 10000000, withheld: 300000)],
      );
      final s = buildSawt([odd], settings());
      expect(s.rows.single.rateBp, 300);
      expect(s.rows.single.rateListed, isFalse);
    });

    test('countable() is the same gate', () {
      final all = [
        cert(id: 'a'),
        cert(id: 'b', confirmed: false),
        cert(id: 'c', payorTin: 'x'),
      ];
      expect(countable(all, settings()).map((c) => c.id), ['a']);
    });
  });

  group('rows and totals', () {
    final certs = [
      cert(
        id: 'a',
        from: '01/01/2026',
        to: '01/31/2026',
        lines: [
          CertLine(
            atc: 'WC160',
            nature: 'Services',
            income: 4000000,
            withheld: 80000,
          ),
          CertLine(
            atc: 'WC158',
            nature: 'Goods',
            income: 5000000,
            withheld: 50000,
          ),
        ],
      ),
      // Same payor and ATC, a later month: joins the WC160 row.
      cert(
        id: 'b',
        from: '02/01/2026',
        to: '03/31/2026',
        lines: [CertLine(atc: 'WC160', income: 6000000, withheld: 120000)],
      ),
      // A branch of the same payor is its own row.
      cert(id: 'c', payorTin: '444-555-666-001'),
      cert(
        id: 'd',
        payorTin: '222-333-444',
        payorName: 'Juan Dela Cruz',
        lines: [CertLine(atc: 'WI100', income: 2000000, withheld: 100000)],
      ),
    ];
    final sawt = buildSawt(certs, settings());

    test('one row per payor TIN, branch and ATC, in a stable order', () {
      expect(sawt.rows.map((r) => '${r.seq} ${r.tin}-${r.branch} ${r.atc}'), [
        '1 222333444-0000 WI100',
        '2 444555666-0000 WC158',
        '3 444555666-0000 WC160',
        '4 444555666-0001 WC160',
      ]);
    });

    test('amounts add in centavos and the rate is recognised', () {
      final wc160 = sawt.rows[2];
      expect(wc160.income, 10000000);
      expect(wc160.withheld, 200000);
      expect(wc160.rateBp, 200);
      expect(wc160.rateListed, isTrue);
      expect(wc160.nature, 'Services');
      expect(sawt.rows[0].rateBp, 500);
    });

    test('control totals equal the sum of the rows', () {
      expect(sawt.totalIncome, 2000000 + 5000000 + 10000000 + 10000000);
      expect(sawt.totalWithheld, 100000 + 50000 + 200000 + 200000);
    });

    test('DAT: header, details, control, CRLF', () {
      final dat = sawtDat(sawt, settings());
      expect(dat.endsWith('\r\n'), isTrue);
      final lines = dat.trimRight().split('\r\n');
      expect(
        lines.first,
        'HSAWT,H1702Q,111222333,0000,"HALIMBAWA BUILDERS INC","","","",03/2026,050',
      );
      expect(
        lines[1],
        'DSAWT,D1702Q,1,222333444,0000,"JUAN DELA CRUZ","","","",03/2026,,WI100,5.00,20000.00,1000.00',
      );
      expect(
        lines[3],
        'DSAWT,D1702Q,3,444555666,0000,"MALAKING KLIYENTE CORP","","","",03/2026,,WC160,2.00,100000.00,2000.00',
      );
      expect(
        lines.last,
        'CSAWT,C1702Q,111222333,0000,03/2026,270000.00,5500.00',
      );
      expect(lines.length, 6);
    });

    test('DAT control record always equals the detail records it follows', () {
      final lines = sawtDat(sawt, settings()).trimRight().split('\r\n');
      int cents(String s) => int.parse(s.replaceAll('.', ''));
      var income = 0, tax = 0;
      for (final d in lines.where((l) => l.startsWith('DSAWT'))) {
        final f = d.split(',');
        income += cents(f[f.length - 2]);
        tax += cents(f.last);
      }
      final c = lines.last.split(',');
      expect(cents(c[c.length - 2]), income);
      expect(cents(c.last), tax);
    });

    test('file name', () {
      expect(
        sawtDatFileName(settings()),
        '1112223330000032026'
        '1702Q.DAT',
      );
    });

    test('CSV carries the same rows and totals', () {
      final table = parseCsv(sawtCsv(sawt, settings()));
      expect(table[0], ['SAWT for BIR Form', '1702Q']);
      expect(table[1][1], '111-222-333-0000');
      final head = table.indexWhere((r) => r.first == 'Seq');
      expect(table[head + 3], [
        '3',
        '444555666',
        '0000',
        'MALAKING KLIYENTE CORP',
        'WC160',
        'Services',
        '100000.00',
        '2.00',
        '2000.00',
      ]);
      expect(table.last[3], 'TOTAL');
      expect(table.last[6], '270000.00');
      expect(table.last[8], '5500.00');
    });
  });

  group('the taxpayer\'s own details gate the file', () {
    test('TIN, name and RDO are needed', () {
      final s = buildSawt([cert()], Settings());
      expect(s.blocking.length, 3);
      expect(s.canExport, isFalse);
      expect(() => sawtDat(s, Settings()), throwsStateError);
    });

    test('an individual is written in the three name fields', () {
      final me = Settings(
        tin: '111-222-333',
        lastName: 'Peñaflor',
        firstName: 'Maria',
        middleName: 'Reyes',
        rdo: '39a',
        form: '1701Q',
      );
      final dat = sawtDat(buildSawt([cert(payeeTin: '')], me), me);
      expect(
        dat.split('\r\n').first,
        'HSAWT,H1701Q,111222333,0000,"","PENAFLOR","MARIA","REYES",03/2026,39A',
      );
    });

    test('nothing to export when no certificate counts', () {
      expect(buildSawt(const [], settings()).canExport, isFalse);
    });
  });

  test('from recognised text to a SAWT row, once confirmed', () {
    final c = parse2307Text(sample2307, id: 'x', ownTin: settings().tin)
      ..confirmed = true;
    final sawt = buildSawt([c], settings());
    expect(sawt.excluded, isEmpty);
    expect(sawt.rows.map((r) => r.atc), ['WC158', 'WC160']);
    expect(sawt.totalIncome, 15000000);
    expect(sawt.totalWithheld, 250000);
  });
}
