import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../domain/certificate.dart';
import '../domain/money.dart';
import '../domain/tin.dart';
import 'theme.dart';

const List<String> _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// Who is claiming the credit, for which return, and the editable parameters.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({required this.store, super.key});

  final AppStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final Settings _s = Settings.fromJson(widget.store.settings.toJson());
  late final _tin = TextEditingController(text: _s.tin);
  late final _registered = TextEditingController(text: _s.registeredName);
  late final _last = TextEditingController(text: _s.lastName);
  late final _first = TextEditingController(text: _s.firstName);
  late final _middle = TextEditingController(text: _s.middleName);
  late final _rdo = TextEditingController(text: _s.rdo);
  late final _year = TextEditingController(text: '${_s.year}');
  late final _tolerance = TextEditingController(
    text: plainCentavos(_s.tolerance),
  );
  late final _rates = TextEditingController(
    text: _s.ratesBp.map(formatRate).join(', '),
  );
  late final _width = TextEditingController(text: '${_s.branchWidth}');
  String? _error;

  @override
  void dispose() {
    for (final c in [
      _tin, _registered, _last, _first, _middle, _rdo, _year, _tolerance, //
      _rates, _width,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final year = int.tryParse(_year.text.trim());
    final tolerance = parseCentavos(_tolerance.text);
    final width = int.tryParse(_width.text.trim());
    final rates = _rates.text
        .split(RegExp(r'[,;\s]+'))
        .where((r) => r.isNotEmpty)
        .map(parseRate)
        .toList();
    String? error;
    if (_tin.text.trim().isNotEmpty && parseTin(_tin.text) == null) {
      error = 'Your TIN must be 9 digits, plus 3 to 5 branch digits.';
    } else if (year == null || year < 2000 || year > 2100) {
      error = 'Year must be four digits.';
    } else if (tolerance == null) {
      error = 'Tolerance must be a peso amount.';
    } else if (width == null || width < 3 || width > 5) {
      error = 'Branch code width must be 3, 4 or 5.';
    } else if (rates.isEmpty || rates.contains(null)) {
      error = 'Rates must be percentages separated by commas, such as 1, 2, 5.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    _s
      ..tin = _tin.text.trim()
      ..registeredName = _registered.text.trim()
      ..lastName = _last.text.trim()
      ..firstName = _first.text.trim()
      ..middleName = _middle.text.trim()
      ..rdo = _rdo.text.trim().toUpperCase()
      ..year = year!
      ..tolerance = tolerance!
      ..branchWidth = width!
      ..ratesBp = rates.cast<int>();
    widget.store.saveSettings(_s);
    Navigator.of(context).pop();
  }

  Widget _field(TextEditingController c, String label, {String? helper}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: c,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 3,
        ),
      ),
    );
  }

  Widget _choice<T>(
    String label,
    T value,
    Map<T, String> options,
    ValueChanged<T> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: DropdownButtonFormField<T>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final e in options.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) => setState(() => onChanged(v as T)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageBody(
        children: [
          Text('You, the payee', style: t.textTheme.titleSmall),
          _field(_tin, 'Your TIN with branch code', helper: '000-000-000-0000'),
          _field(
            _registered,
            'Registered name',
            helper:
                'For a corporation or partnership. Individuals leave this '
                'blank and fill the three name fields.',
          ),
          _field(_last, 'Last name (individual)'),
          _field(_first, 'First name (individual)'),
          _field(_middle, 'Middle name (individual)'),
          _field(_rdo, 'RDO code', helper: 'For example 050 or 25A.'),
          const SizedBox(height: 12),
          Text('The return this SAWT goes with', style: t.textTheme.titleSmall),
          _choice<String>('BIR form', _s.form, {
            for (final f in kReturnForms) f: f,
          }, (v) => _s.form = v),
          _choice<int>('Period covered', _s.months, const {
            3: 'A quarter (3 months)',
            12: 'A whole year (12 months)',
          }, (v) => _s.months = v),
          _choice<int>('Period ends in', _s.endMonth, {
            for (var m = 1; m <= 12; m++) m: _monthNames[m - 1],
          }, (v) => _s.endMonth = v),
          _field(_year, 'Year the period ends'),
          const SizedBox(height: 12),
          Text(
            'Parameters: check current rules',
            style: t.textTheme.titleSmall,
          ),
          _field(
            _rates,
            'Withholding rates accepted without comment (%)',
            helper:
                'A starting list. A certificate at any other rate is '
                'flagged for a second look, not rejected. Check current BIR '
                'issuances for the rates that apply to you.',
          ),
          _field(
            _tolerance,
            'Matching tolerance per customer (pesos)',
            helper:
                'Books and certificates agree when they differ by no more '
                'than this.',
          ),
          _field(
            _width,
            'Branch code digits in the DAT',
            helper: 'Check what the current BIR Alphalist module expects.',
          ),
          if (_error != null)
            Note(
              _error!,
              icon: Icons.error_outline,
              color: AppTheme.bad(t.colorScheme),
            ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _save, child: const Text('Save settings')),
        ],
      ),
    );
  }
}
