# 2307 → SAWT — BIR Form 2307 scanner, withholding matcher and SAWT builder

A drawer full of **BIR Form 2307** certificates is tax you have already paid — but only if
every one is captured, agrees with your books, and reaches the BIR on a **SAWT**. This app
photographs the stack, reads each certificate **on the phone**, reconciles the totals against
your own income listing, and writes the SAWT as a CSV you can read and a DAT you can validate.

Explainer site: **[docs/index.html](docs/index.html)** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/).

## What it does

- **Capture a 2307 four ways** — phone camera, gallery photo, pasted text, or typed by hand.
  On Android and iOS the photo goes through the phone's own *on-device* text recogniser;
  the image is read and discarded and never leaves the device.
- **Rows rebuilt before parsing.** A recogniser returns a form cell by cell. The app groups
  fragments back into rows by vertical position, so a Part III line's ATC, income payment and
  tax withheld are read together instead of as three stray columns
  ([`rebuildRows`](lib/domain/ocr_parser.dart)).
- **Nothing counts unconfirmed.** A reading is a draft: the app lists what it was unsure of,
  keeps the raw text beside it, and never marks its own work as confirmed. Only certificates a
  person confirmed against the paper reach the match or the SAWT.
- **Checks with plain-English reasons.** A payee TIN that is not yours, a payor TIN that *is*
  yours, a period outside the return period, a malformed ATC, tax withheld that is not less
  than the income payment — each is an **error** that excludes the certificate by name. An
  implied rate that is off your rate list is a **warning** that names the rate and leaves the
  judgment to you.
- **Duplicate detection.** Same payor, same period, same line amounts = the same paper
  photographed twice, flagged before it inflates a credit.
- **Reconciliation against your books.** Import a sales/income CSV and the app matches
  customer by customer, worst first: certificates with no booked income, certificates over
  books, books over certificates, and customers billed who gave no certificate. It also puts a
  peso figure on the **credit at risk** — the slice of withholding tax resting on income your
  books do not show.
- **SAWT as CSV and DAT.** One row per payor branch and ATC, numbered and totalled: a CSV with
  control totals for a person, and a header / detail / control DAT for the BIR's Alphalist
  Data Entry & Validation Module, under the BIR's `<TIN><branch><MMYYYY><form>.DAT` name.
- **Whole centavos, never floats**, from parsing to export.
- **Offline, private, no account.** No server, no sync, no analytics, no network calls.

## Who it's for

Businesses on the receiving end of creditable withholding tax — contractors, agencies,
consultants, professionals, suppliers to government and to large corporates — and the
bookkeepers and accountants who file for them. Anyone who reaches the end of a quarter with a
pile of 2307s and a deadline.

## The named rules it implements

| Rule / artefact | What this app does with it | Where |
| --- | --- | --- |
| **BIR Form 2307**, *Certificate of Creditable Tax Withheld at Source* | Captures payor TIN and name, payee TIN, the period covered, and each Part III line (ATC, income payment, tax withheld) | [`domain/ocr_parser.dart`](lib/domain/ocr_parser.dart), [`domain/certificate.dart`](lib/domain/certificate.dart) |
| **SAWT** (Summary Alphalist of Withholding Taxes) | Builds the schedule: one row per payor branch and ATC, sequence numbers, control totals | [`domain/sawt.dart`](lib/domain/sawt.dart) |
| SAWT **DAT** file for the BIR **Alphalist Data Entry & Validation Module** | Writes a header (`HSAWT`), one detail record (`DSAWT`) per row and a control record (`CSAWT`), CRLF-terminated, with the `<TIN><branch><MMYYYY><form>.DAT` file name | [`sawtDat`, `sawtDatFileName`](lib/domain/sawt.dart) |
| **TIN** format — nine digits plus a branch code | Parsed, kept as typed, displayed grouped, and padded to the branch width the DAT needs | [`domain/tin.dart`](lib/domain/tin.dart) |
| **ATC** code format | Validated by *shape* only: `W` + `I`/`C`/`V`/`B` + three digits | [`atcPattern`](lib/domain/certificate.dart) |
| Creditable withholding is claimed against **declared** income | The reconciliation, and the "credit at risk" figure | [`domain/matcher.dart`](lib/domain/matcher.dart) |

**Everything the BIR can change is a parameter you edit, not a number baked in** — each is
labelled *check current rules* in Settings:

| Parameter | Default | Why it is editable |
| --- | --- | --- |
| Return form the SAWT is attached to | `1701Q` (also 1701, 1702Q, 1702, 2550Q, 2551Q) | The list of returns a SAWT supports changes |
| Accepted withholding rates | 1%, 2%, 5%, 10%, 15% | Rates and their ATCs change; this list only drives an arithmetic sanity check |
| Branch-code width in the DAT | 4 digits | Field widths have differed between module versions |
| Matching tolerance | ₱1.00 | Your own rounding policy |
| Return period (year, end month, length) | first quarter of the current year | Fiscal-year filers end their year elsewhere |
| RDO code | — | Yours |

This app ships **no ATC table and no rate table**, and asserts no section number, no deadline
and no penalty. Take the ATC from your own certificate and the rate from current BIR
issuances.

## Install and run

Flutter 3.41 or newer with Dart 3.12. Built for Android and iOS; the camera path needs a real
phone.

```sh
flutter pub get
flutter run                 # on a connected phone or emulator

flutter test                # every rule: OCR parsing, checks, match, SAWT, DAT
flutter analyze
dart format --output=none --set-exit-if-changed .

flutter build apk --release # Android
flutter build ios --release # iOS, on a Mac with Xcode
flutter build web           # a desk version: everything but the camera
```

`flutter build web` produces a working desktop version for checking the figures, importing
books and exporting the SAWT. The camera and gallery buttons are hidden there, because
on-device text recognition exists only on the phone — paste or type the certificate instead.

The app asks for the camera the first time you photograph a certificate. Refuse it, or run
where there is no on-device recogniser, and the capture buttons fall back to pasting or typing
the certificate — never a dead end. If the device refuses the app storage, the app still opens
and still adds up; it just cannot keep the work, and says so.

## Where the data is stored

One JSON document on the device under the keys `sawt2307.v1.*`, written through
`shared_preferences` (Android `SharedPreferences`, iOS `NSUserDefaults`). The photograph is
**not** kept — it is read and discarded, and only the text and figures you confirm are saved.
Unreadable stored data is set aside under a separate key rather than overwritten, so a bad
write can still be recovered by hand.

No account, no server, no sync, no analytics, no network calls. Deleting the app deletes the
work, so export the CSV as you go — it is the only backup.

## How the code is laid out

```
lib/
  domain/   pure Dart: every rule, no Flutter imports, unit-tested
  data/     local storage and the camera + OCR wrapper
  ui/       the four tabs, the certificate editor and settings
test/       table-driven tests per rule + widget tests of the confirm gate
docs/       the explainer site published with GitHub Pages
```

`lib/domain/` imports no Flutter, no storage and no plugins, so it runs and is tested without a
device — [`test/domain_purity_test.dart`](test/domain_purity_test.dart) enforces that.

| File | What it owns |
| --- | --- |
| `domain/money.dart` | Integer centavos: parsing, formatting, rates in hundredths of a percent, `matchRate` and `impliedRate` in exact integer arithmetic |
| `domain/tin.dart` | TIN parsing, display grouping, branch padding |
| `domain/dates.dart` | `MM/DD/YYYY` parsing as BIR forms print it, and `ReturnPeriod` |
| `domain/certificate.dart` | One 2307, the taxpayer's `Settings`, `checkCertificate`, `duplicateIds`, `datName` |
| `domain/ocr_parser.dart` | `rebuildRows` and turning recognised text into a draft certificate with its doubts |
| `domain/books.dart` | The income CSV: column aliases, per-row errors by line number |
| `domain/matcher.dart` | The reconciliation and `creditAtRisk` |
| `domain/sawt.dart` | Grouping into SAWT rows, control totals, the CSV and the DAT |
| `domain/csv.dart` | Quoting and parsing, so a payor name with a comma survives a round trip |

## Dependencies, and why each one is here

Four, plus the SDK and the lint rules.

| Dependency | Why |
| --- | --- |
| `google_mlkit_text_recognition` | On-device text recognition. The alternative is uploading a tax certificate to someone's server, which this tool will not do. |
| `image_picker` | The platform camera and gallery picker. |
| `shared_preferences` | The smallest well-known local store on both platforms; the work is a few hundred lines of JSON. |
| `share_plus` | Opens the system share sheet so you can hand the DAT or CSV to *your own* apps. The app has no way to send anything itself. |
| `flutter_lints` | Lint rules, development only. |

No state-management, HTTP, date, analytics or crash-reporting package. State is one
`ChangeNotifier`; money and dates are tested functions in `lib/domain/`.

## Scope and accuracy — what it does NOT do

- **It does not file anything.** No eFPS, no eBIRForms, no submission, no income tax, VAT or
  percentage tax computation. It prepares an attachment; you attach and file it.
- **Always run the DAT through the BIR's Alphalist Data Entry & Validation Module before
  submitting.** The record layout is this app's best reading of the SAWT schedule, written in
  one place ([`sawtDat`](lib/domain/sawt.dart)) so it can be corrected in one place. The
  module, not this app, decides whether a file is accepted.
- **No ATC table, no rate table, no deadlines.** ATCs come from your certificate; the rate
  list, forms, branch width and tolerance are editable parameters to check against current
  rules. The app invents no section number, form number or rate.
- **It does not recognise text itself.** It asks the phone's recogniser. A crooked, creased,
  shadowed, faxed or handwritten 2307 reads badly, and the parser is documented rules, not a
  model — which is exactly why every certificate is confirmed by a person before it counts.
- **The match compares, it does not post.** It does not write to your books, knows nothing of
  VAT-inclusive versus net beyond the figure you give it, and treats one customer TIN as one
  customer. Resolving a difference is accounting work for a person.
- **One device, no sync, no multi-user, no automatic backup.** The manual CSV export is the
  backup.
- **Android and iOS only** for the camera path; elsewhere, paste or type.
- **English-only interface.** Not professional tax advice.

MIT licensed. Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/).
