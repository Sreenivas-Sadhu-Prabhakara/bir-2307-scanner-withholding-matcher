import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sawt2307/data/app_store.dart';
import 'package:sawt2307/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures.dart';

/// The whole journey once, through the real widgets: settings, read a
/// certificate from text, confirm it, bring in the books, match, SAWT.
void main() {
  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('settings → read → confirm → books → match → SAWT', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    await tester.pumpWidget(SawtApp(store: store));

    expect(find.textContaining('No certificates yet'), findsOneWidget);
    expect(find.textContaining('Set your own TIN'), findsOneWidget);

    // Settings
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Your TIN with branch code'), '12345');
    await tester.tap(find.text('Save settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your TIN must be 9 digits'), findsOneWidget);

    await tester.enterText(
      field('Your TIN with branch code'),
      '111-222-333-0000',
    );
    await tester.enterText(field('Registered name'), 'Halimbawa Builders Inc');
    await tester.enterText(field('RDO code'), '050');
    await tester.enterText(field('Year the period ends'), '2026');
    await tester.tap(find.text('Save settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Form 1701Q · 01/01/2026'), findsOneWidget);
    expect(find.textContaining('Set your own TIN'), findsNothing);

    // Read a certificate from pasted text
    await tester.tap(find.text('Paste text'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Text of one 2307'), sample2307);
    await tester.tap(find.text('Read it'));
    await tester.pumpAndSettle();

    expect(find.text('Check the reading'), findsOneWidget);
    expect(find.text('MALAKING KLIYENTE CORP'), findsOneWidget);
    expect(find.text('444-555-666-0000'), findsOneWidget);
    expect(find.text('WC158'), findsOneWidget);
    expect(find.text('2,500.00'), findsOneWidget); // total tax withheld
    expect(find.text('Nothing against this certificate.'), findsOneWidget);

    // A wrong digit is caught while typing, before anything is saved.
    await tester.enterText(field('Tax withheld (line 1)'), '2900.00');
    await tester.pump();
    expect(find.textContaining('not one of your listed rates'), findsOneWidget);
    await tester.enterText(field('Tax withheld (line 1)'), '2000.00');
    await tester.pump();

    // Nothing counts until it is confirmed.
    expect(store.certificates, isEmpty);
    await tester.tap(find.text('Confirm: it matches the paper'));
    await tester.pumpAndSettle();
    expect(store.certificates.single.confirmed, isTrue);
    expect(find.text('Counted'), findsOneWidget);

    // Books
    await tester.tap(find.text('Books'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste CSV'));
    await tester.pumpAndSettle();
    await tester.enterText(
      field('CSV rows with a header'),
      'date,tin,name,amount\n'
      '01/20/2026,444-555-666,Malaking Kliyente Corp,100000.00\n'
      '02/20/2026,444-555-666,Malaking Kliyente Corp,20000.00\n'
      'not a date,444-555-666,x,1\n',
    );
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(find.text('2 rows imported'), findsOneWidget);
    expect(find.textContaining('Row 4: date'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('120,000.00'), findsOneWidget);

    // Match: the certificate shows 150,000 but only 120,000 is booked.
    await tester.tap(find.text('Match'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('30,000.00 more income than the books'),
      findsOneWidget,
    );
    // 2,500 × 30,000 / 150,000
    expect(find.text('500.00'), findsOneWidget);

    // SAWT
    await tester.tap(find.text('SAWT'));
    await tester.pumpAndSettle();
    expect(find.text('SAWT for BIR Form 1701Q'), findsOneWidget);
    expect(find.text('1. MALAKING KLIYENTE CORP'), findsOneWidget);
    expect(find.text('2. MALAKING KLIYENTE CORP'), findsOneWidget);
    expect(find.text('150,000.00'), findsOneWidget);
    expect(find.text('2,500.00'), findsOneWidget);
    final share = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Share DAT file'),
        matching: find.bySubtype<FilledButton>(),
      ),
    );
    expect(share.onPressed, isNotNull);

    // The work is still there when the app is opened again.
    final reopened = AppStore(prefs);
    expect(reopened.certificates.single.payorName, 'MALAKING KLIYENTE CORP');
    expect(reopened.books.length, 2);
    expect(reopened.settings.rdo, '050');
    expect(reopened.sawt.totalWithheld, 250000);
  });

  testWidgets(
    'without settings the SAWT explains what is missing and will not export',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(SawtApp(store: AppStore(null)));
      expect(find.textContaining('storage unavailable'), findsOneWidget);
      await tester.tap(find.text('SAWT'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Enter your own TIN'), findsOneWidget);
      final share = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Share DAT file'),
          matching: find.bySubtype<FilledButton>(),
        ),
      );
      expect(share.onPressed, isNull);
    },
  );

  test('unreadable stored data is set aside, not overwritten', () async {
    SharedPreferences.setMockInitialValues({'sawt2307.v1': '{not json'});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    expect(store.certificates, isEmpty);
    expect(prefs.getString('sawt2307.v1.unreadable'), '{not json');
  });
}
