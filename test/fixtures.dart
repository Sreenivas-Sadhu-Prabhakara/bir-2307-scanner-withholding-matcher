import 'package:sawt2307/domain/certificate.dart';
import 'package:sawt2307/domain/dates.dart';

/// Every name, TIN and amount in the tests is made up.
Settings settings() => Settings(
  tin: '111-222-333-0000',
  registeredName: 'Halimbawa Builders Inc',
  rdo: '050',
  form: '1702Q',
  year: 2026,
  endMonth: 3,
  months: 3,
);

Certificate cert({
  String id = 'c1',
  String payorTin = '444-555-666-0000',
  String payorName = 'Malaking Kliyente Corp',
  String payeeTin = '111-222-333-0000',
  String from = '01/01/2026',
  String to = '03/31/2026',
  List<CertLine>? lines,
  bool confirmed = true,
}) => Certificate(
  id: id,
  payeeTin: payeeTin,
  payorTin: payorTin,
  payorName: payorName,
  from: parseDate(from),
  to: parseDate(to),
  lines: lines ?? [CertLine(atc: 'WC160', income: 10000000, withheld: 200000)],
  confirmed: confirmed,
);

/// The text of a 2307 as a recogniser returns it once rows are rebuilt.
const String sample2307 = '''
BIR Form No. 2307
Certificate of Creditable Tax Withheld at Source
1 For the Period From 01 01 2026 (MM/DD/YYYY) To 03 31 2026 (MM/DD/YYYY)
Part I - Payee Information
2 Taxpayer Identification Number (TIN) 111 - 222 - 333 - 0000
3 Payee's Name (Last Name, First Name, Middle Name for Individual OR Registered Name for Non-Individual)
HALIMBAWA BUILDERS INC
4 Registered Address 12 Kalye Uno, Quezon City 4A ZIP Code 1100
Part II - Payor Information
6 Taxpayer Identification Number (TIN) 444 - 555 - 666 - 0000
7 Payor's Name (Last Name, First Name, Middle Name for Individual OR Registered Name for Non-Individual)
MALAKING KLIYENTE CORP
8 Registered Address 99 Ayala Avenue, Makati City 8A ZIP Code 1200
Part III - Details of Monthly Income Payments and Taxes Withheld
Income Payments Subject to Expanded Withholding Tax ATC 1st Month 2nd Month 3rd Month Total Tax Withheld
Payments by top withholding agents - services WC160 40,000.00 35,000.00 25,000.00 100,000.00 2,000.00
Payments by top withholding agents - goods WC158 50,000.00 50,000.00 500.00
Total 150,000.00 2,500.00
Money Payments Subject to Withholding of Business Tax (Government & Private)
Total
''';
