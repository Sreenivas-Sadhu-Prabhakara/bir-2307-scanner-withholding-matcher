import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../domain/certificate.dart';
import '../domain/dates.dart';
import '../domain/money.dart';
import 'theme.dart';

/// Review and correct one certificate. A reading opens here as a draft; the
/// person compares it with the paper and confirms.
class CertificateScreen extends StatefulWidget {
  const CertificateScreen({
    required this.store,
    required this.certificate,
    required this.isNew,
    super.key,
  });

  final AppStore store;
  final Certificate certificate;
  final bool isNew;

  @override
  State<CertificateScreen> createState() => _CertificateScreenState();
}

class _LineFields {
  _LineFields(CertLine l)
    : atc = TextEditingController(text: l.atc),
      nature = TextEditingController(text: l.nature),
      income = TextEditingController(
        text: l.income == 0 ? '' : plainCentavos(l.income),
      ),
      withheld = TextEditingController(
        text: l.withheld == 0 ? '' : plainCentavos(l.withheld),
      );

  final TextEditingController atc, nature, income, withheld;

  CertLine read() => CertLine(
    atc: atc.text.trim().toUpperCase(),
    nature: nature.text.trim(),
    income: parseCentavos(income.text) ?? 0,
    withheld: parseCentavos(withheld.text) ?? 0,
  );

  void dispose() {
    for (final c in [atc, nature, income, withheld]) {
      c.dispose();
    }
  }
}

class _CertificateScreenState extends State<CertificateScreen> {
  late final Certificate _c = widget.certificate;
  late final _payorTin = TextEditingController(text: _c.payorTin);
  late final _payorName = TextEditingController(text: _c.payorName);
  late final _payeeTin = TextEditingController(text: _c.payeeTin);
  late final _from = TextEditingController(
    text: _c.from == null ? '' : formatDate(_c.from!),
  );
  late final _to = TextEditingController(
    text: _c.to == null ? '' : formatDate(_c.to!),
  );
  late final List<_LineFields> _lines = [
    for (final l in _c.lines) _LineFields(l),
    if (_c.lines.isEmpty)
      _LineFields(CertLine(atc: '', income: 0, withheld: 0)),
  ];

  @override
  void dispose() {
    for (final c in [_payorTin, _payorName, _payeeTin, _from, _to]) {
      c.dispose();
    }
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  /// The certificate as the fields currently stand.
  Certificate _draft({bool? confirmed}) => Certificate(
    id: _c.id,
    payeeTin: _payeeTin.text.trim(),
    payorTin: _payorTin.text.trim(),
    payorName: _payorName.text.trim(),
    from: parseDate(_from.text),
    to: parseDate(_to.text),
    lines: [for (final l in _lines) l.read()],
    confirmed: confirmed ?? _c.confirmed,
    source: _c.source,
    rawText: _c.rawText,
    notes: _c.notes,
  );

  void _save({required bool confirmed}) {
    widget.store.saveCertificate(_draft(confirmed: confirmed));
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this certificate?'),
        content: const Text('It is removed from the match and the SAWT.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    widget.store.deleteCertificate(_c.id);
    Navigator.of(context).pop();
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    TextInputType? keyboard,
    String? error,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: controller,
        keyboardType: keyboard,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: error,
        ),
      ),
    );
  }

  String? _amountError(String text) =>
      text.trim().isNotEmpty && parseCentavos(text) == null
      ? 'Not a peso amount'
      : null;

  String? _dateError(String text) =>
      text.trim().isNotEmpty && parseDate(text) == null ? 'MM/DD/YYYY' : null;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final draft = _draft();
    final issues = checkCertificate(draft, widget.store.settings);
    const money = TextInputType.numberWithOptions(decimal: true);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'Check the reading' : 'Certificate'),
        actions: [
          if (!widget.isNew)
            IconButton(
              onPressed: _delete,
              tooltip: 'Delete certificate',
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: PageBody(
        children: [
          if (_c.notes.isNotEmpty) ...[
            Text('The reader was unsure of', style: t.textTheme.titleSmall),
            for (final n in _c.notes)
              Note(
                n,
                icon: Icons.help_outline,
                color: AppTheme.caution(scheme),
              ),
            const SizedBox(height: 8),
          ],
          Text(
            'Payor (the customer who withheld)',
            style: t.textTheme.titleSmall,
          ),
          _field(_payorTin, 'Payor TIN', hint: '000-000-000-0000'),
          _field(_payorName, 'Payor name'),
          _field(
            _payeeTin,
            'Payee TIN on the certificate (yours)',
            hint: '000-000-000-0000',
          ),
          const SizedBox(height: 8),
          Text('Period covered', style: t.textTheme.titleSmall),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _field(
                  _from,
                  'Period from',
                  hint: 'MM/DD/YYYY',
                  error: _dateError(_from.text),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field(
                  _to,
                  'Period to',
                  hint: 'MM/DD/YYYY',
                  error: _dateError(_to.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Income payments and tax withheld',
            style: t.textTheme.titleSmall,
          ),
          for (var i = 0; i < _lines.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Line ${i + 1}',
                            style: t.textTheme.labelLarge,
                          ),
                        ),
                        if (_lines.length > 1)
                          IconButton(
                            onPressed: () =>
                                setState(() => _lines.removeAt(i).dispose()),
                            tooltip: 'Remove line ${i + 1}',
                            icon: const Icon(Icons.close),
                          ),
                      ],
                    ),
                    _field(_lines[i].atc, 'ATC (line ${i + 1})', hint: 'WC160'),
                    _field(
                      _lines[i].nature,
                      'Nature of income payment (line ${i + 1})',
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _field(
                            _lines[i].income,
                            'Income payment (line ${i + 1})',
                            keyboard: money,
                            error: _amountError(_lines[i].income.text),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _field(
                            _lines[i].withheld,
                            'Tax withheld (line ${i + 1})',
                            keyboard: money,
                            error: _amountError(_lines[i].withheld.text),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(
                () => _lines.add(
                  _LineFields(CertLine(atc: '', income: 0, withheld: 0)),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add another ATC line'),
            ),
          ),
          Figure('Total income payment', formatCentavos(draft.income)),
          Figure('Total tax withheld', formatCentavos(draft.withheld)),
          const SizedBox(height: 8),
          if (issues.isEmpty)
            Note(
              'Nothing against this certificate.',
              icon: Icons.check_circle_outline,
              color: AppTheme.good(scheme),
            ),
          for (final i in issues)
            Note(
              i.message,
              icon: i.severity == Severity.error
                  ? Icons.error_outline
                  : Icons.warning_amber,
              color: i.severity == Severity.error
                  ? AppTheme.bad(scheme)
                  : AppTheme.caution(scheme),
            ),
          if (hasError(issues))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'You can still save it. It stays out of the match and the SAWT '
                'until the errors are cleared.',
                style: t.textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _save(confirmed: true),
            icon: const Icon(Icons.verified_outlined),
            label: const Text('Confirm: it matches the paper'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _save(confirmed: false),
            child: const Text('Save as draft, confirm later'),
          ),
          if (_c.rawText.trim().isNotEmpty)
            ExpansionTile(
              title: const Text('Text as read'),
              tilePadding: EdgeInsets.zero,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(
                    _c.rawText,
                    style: t.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
