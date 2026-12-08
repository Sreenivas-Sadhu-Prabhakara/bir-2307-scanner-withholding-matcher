import 'package:flutter_test/flutter_test.dart';
import 'package:sawt2307/domain/certificate.dart';

import 'fixtures.dart';

List<String> errors(Certificate c, [Settings? s]) => [
  for (final i in checkCertificate(c, s ?? settings()))
    if (i.severity == Severity.error) i.message,
];

List<String> warnings(Certificate c, [Settings? s]) => [
  for (final i in checkCertificate(c, s ?? settings()))
    if (i.severity == Severity.warning) i.message,
];

void main() {
  test('a clean certificate has nothing against it', () {
    expect(checkCertificate(cert(), settings()), isEmpty);
  });

  group('who it is from and to', () {
    test('payor TIN must be a TIN', () {
      expect(errors(cert(payorTin: '44-55')).single, contains('Payor TIN'));
    });
    test('payor cannot be ourselves', () {
      expect(
        errors(cert(payorTin: '111-222-333-0001')).single,
        contains('your own TIN'),
      );
    });
    test('a certificate made out to someone else is an error', () {
      expect(
        errors(cert(payeeTin: '999-888-777-0000')).single,
        contains('not your TIN'),
      );
    });
    test('a blank payee TIN is allowed (typed entries)', () {
      expect(checkCertificate(cert(payeeTin: ''), settings()), isEmpty);
    });
    test('payor branch must fit the configured width', () {
      expect(
        errors(cert(payorTin: '444-555-666-12345')).single,
        contains('does not fit'),
      );
      expect(
        errors(
          cert(payorTin: '444-555-666-12345'),
          settings()..branchWidth = 5,
        ),
        isEmpty,
      );
    });
    test('payor name is required and must be writable in the DAT', () {
      expect(errors(cert(payorName: ' ')).single, contains('missing'));
      expect(errors(cert(payorName: 'Café Ünico')).single, contains('É'));
      expect(errors(cert(payorName: 'Peñafrancia Trading, Inc.')), isEmpty);
    });
  });

  group('period', () {
    test('both dates are needed', () {
      final c = cert()..to = null;
      expect(errors(c).single, contains('From and To'));
    });
    test('To before From', () {
      expect(
        errors(cert(from: '03/31/2026', to: '01/01/2026')).single,
        contains('before'),
      );
    });
    test('outside the return period', () {
      expect(
        errors(cert(from: '04/01/2026', to: '06/30/2026')).single,
        contains('outside'),
      );
      expect(
        errors(cert(from: '12/01/2025', to: '02/28/2026')).single,
        contains('outside'),
      );
    });
    test('a one-month certificate inside the quarter is fine', () {
      expect(errors(cert(from: '02/01/2026', to: '02/28/2026')), isEmpty);
    });
    test('all four quarters fit an annual return', () {
      final annual = settings()
        ..endMonth = 12
        ..months = 12;
      expect(
        errors(cert(from: '10/01/2026', to: '12/31/2026'), annual),
        isEmpty,
      );
      expect(errors(cert(), annual), isEmpty);
    });
  });

  group('lines', () {
    Certificate one(String atc, int income, int withheld) => cert(
      lines: [CertLine(atc: atc, income: income, withheld: withheld)],
    );

    test('at least one line', () {
      expect(errors(cert(lines: [])).single, contains('No income line'));
    });
    test('ATC shape', () {
      expect(errors(one('WX160', 10000000, 200000)).single, contains('ATC'));
      expect(errors(one('wc160', 10000000, 200000)).single, contains('ATC'));
      for (final ok in ['WI010', 'WC158', 'WV010', 'WB084']) {
        expect(errors(one(ok, 10000000, 200000)), isEmpty, reason: ok);
      }
    });
    test('amounts must be positive and tax below income', () {
      expect(errors(one('WC160', 0, 0)).single, contains('more than zero'));
      expect(
        errors(one('WC160', 10000000, 0)).single,
        contains('tax withheld must be'),
      );
      expect(errors(one('WC160', 100, 100)).single, contains('not less than'));
    });
    test('a rate not on the list is a warning that names the rate', () {
      expect(errors(one('WC160', 10000000, 300000)), isEmpty);
      expect(
        warnings(one('WC160', 10000000, 300000)).single,
        contains('3.00%'),
      );
    });
    test('the list of rates is the user\'s to edit', () {
      final s = settings()..ratesBp = [300];
      expect(warnings(one('WC160', 10000000, 300000), s), isEmpty);
      expect(warnings(one('WC160', 10000000, 200000), s), isNotEmpty);
    });
  });

  test('the same paper captured twice is spotted', () {
    final a = cert(id: 'a');
    final b = cert(id: 'b');
    final c = cert(
      id: 'c',
      lines: [CertLine(atc: 'WC160', income: 5000000, withheld: 100000)],
    );
    final d = cert(id: 'd', payorTin: '777-888-999-0000');
    expect(duplicateIds([a, b, c, d]), {'a', 'b'});
    expect(duplicateIds([a, c, d]), isEmpty);
  });

  test('datName', () {
    expect(
      datName('  Peñafrancia  Trading, "Inc."').text,
      'PENAFRANCIA TRADING INC.',
    );
    expect(datName('ABC & Sons (Phils.) - Branch #2').unsupported, '');
    expect(datName('Société').unsupported, 'É');
  });

  test('certificates and settings survive storage', () {
    final c = cert()
      ..notes = ['check me']
      ..rawText = 'raw'
      ..source = 'photo';
    final back = Certificate.fromJson(c.toJson());
    expect(back.toJson(), c.toJson());
    expect(back.income, 10000000);

    final s = settings()..ratesBp = [100, 250];
    expect(Settings.fromJson(s.toJson()).toJson(), s.toJson());
    expect(Settings.fromJson(const {}).ratesBp, [100, 200, 500, 1000, 1500]);
  });

  test('an individual taxpayer is named from the three parts', () {
    final s = Settings(
      lastName: 'Dela Cruz',
      firstName: 'Juan',
      middleName: 'Santos',
    );
    expect(s.displayName, 'Dela Cruz, Juan, Santos');
  });
}
