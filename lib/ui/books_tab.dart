import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_store.dart';
import '../domain/books.dart';
import '../domain/dates.dart';
import '../domain/money.dart';
import 'theme.dart';

/// Booked income: the sales the taxpayer's own records show, net of VAT.
class BooksTab extends StatelessWidget {
  const BooksTab({required this.store, super.key});

  final AppStore store;

  Future<void> _paste(BuildContext context) async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Paste booked income'),
        content: SizedBox(
          width: 560,
          child: TextField(
            controller: controller,
            autofocus: true,
            minLines: 8,
            maxLines: 14,
            decoration: const InputDecoration(
              labelText: 'CSV rows with a header',
              helperText:
                  'Columns by name: date, tin, name, amount, reference. '
                  'Amounts net of VAT. Copying cells from a spreadsheet works too.',
              helperMaxLines: 3,
              alignLabelWithHint: true,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty || !context.mounted) return;
    final result = parseBooksCsv(text);
    store.addBooks(result.rows);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '${result.rows.length} row${result.rows.length == 1 ? '' : 's'} imported',
        ),
        content: SingleChildScrollView(
          child: Text(
            result.errors.isEmpty
                ? 'Every row was read.'
                : '${result.errors.length} left out:\n\n${result.errors.join('\n')}',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _clear(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove all booked income?'),
        content: const Text('Certificates are not touched.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove all'),
          ),
        ],
      ),
    );
    if (yes == true) store.clearBooks();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final period = store.settings.period;
    final inPeriod = store.books.where((b) => period.contains(b.date)).toList();
    final total = inPeriod.fold(0, (s, b) => s + b.amount);
    final outside = store.books.length - inPeriod.length;

    return PageBody(
      children: [
        Text(
          'What your own records say each customer was billed in the period, '
          'net of VAT. This is what each 2307 is compared with.',
          style: t.textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _paste(context),
              icon: const Icon(Icons.content_paste),
              label: const Text('Paste CSV'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  const ClipboardData(text: booksCsvTemplate),
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Template copied.')),
                );
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy template'),
            ),
            if (store.books.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => _clear(context),
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('Remove all'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Figure('Booked income in the period', formatCentavos(total)),
        Text(
          '${inPeriod.length} row${inPeriod.length == 1 ? '' : 's'} in ${period.label}'
          '${outside == 0 ? '' : ' · $outside outside the period, ignored'}',
          style: t.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (store.books.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'No booked income yet. Export your sales or receivables listing '
              'as CSV and paste it here.',
              textAlign: TextAlign.center,
            ),
          ),
        for (final b in store.books.reversed)
          Card(
            child: ListTile(
              title: Text(b.name.isEmpty ? b.tin : b.name),
              subtitle: Text(
                '${formatDate(b.date)} · TIN ${b.tin}'
                '${b.reference.isEmpty ? '' : ' · ${b.reference}'}'
                '${period.contains(b.date) ? '' : ' · outside the period'}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(formatCentavos(b.amount), style: t.textTheme.titleSmall),
                  IconButton(
                    onPressed: () => store.removeBook(b),
                    tooltip: 'Remove row',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
