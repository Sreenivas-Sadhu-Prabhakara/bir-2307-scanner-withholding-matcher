import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_store.dart';
import '../domain/certificate.dart';
import '../domain/money.dart';
import '../domain/sawt.dart';
import '../domain/tin.dart';
import 'theme.dart';

/// The Summary Alphalist of Withholding Taxes, and the files to take away.
class SawtTab extends StatelessWidget {
  const SawtTab({required this.store, super.key});

  final AppStore store;

  Future<void> _share(BuildContext context, String name, String content) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              utf8.encode(content),
              mimeType: 'text/plain',
              name: name,
            ),
          ],
          fileNameOverrides: [name],
        ),
      );
    } on Exception {
      // No share sheet on this device: the clipboard always works.
      await Clipboard.setData(ClipboardData(text: content));
      messenger.showSnackBar(
        SnackBar(
          content: Text('Sharing is not available here. $name copied instead.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final s = store.settings;
    final sawt = store.sawt;
    final dupes = duplicateIds(countable(store.certificates, s)).length;
    final own = parseTin(s.tin);

    return PageBody(
      children: [
        Text('SAWT for BIR Form ${s.form}', style: t.textTheme.titleLarge),
        Text(
          '${s.displayName.isEmpty ? 'Name not set' : s.displayName} · '
          '${own?.display ?? 'TIN not set'} · ${s.period.label}',
          style: t.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final b in sawt.blocking)
          Note(b, icon: Icons.error_outline, color: AppTheme.bad(scheme)),
        if (dupes > 0)
          Note(
            '$dupes counted certificates look like duplicates of each other. '
            'Check the Certificates tab before filing.',
            icon: Icons.copy_all_outlined,
            color: AppTheme.bad(scheme),
          ),
        Figure('Total income payments', formatCentavos(sawt.totalIncome)),
        Figure(
          'Total tax withheld (credit)',
          formatCentavos(sawt.totalWithheld),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: sawt.canExport
                  ? () => _share(context, sawtDatFileName(s), sawtDat(sawt, s))
                  : null,
              icon: const Icon(Icons.ios_share),
              label: const Text('Share DAT file'),
            ),
            OutlinedButton.icon(
              onPressed: sawt.rows.isEmpty
                  ? null
                  : () =>
                        _share(context, 'SAWT-${s.form}.csv', sawtCsv(sawt, s)),
              icon: const Icon(Icons.table_chart_outlined),
              label: const Text('Share CSV'),
            ),
            OutlinedButton.icon(
              onPressed: sawt.canExport
                  ? () async {
                      await Clipboard.setData(
                        ClipboardData(text: sawtDat(sawt, s)),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('DAT text copied.')),
                      );
                    }
                  : null,
              icon: const Icon(Icons.copy),
              label: const Text('Copy DAT text'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Open the DAT in the BIR Alphalist Data Entry and Validation Module '
          'before you attach or email it. The module is the authority on the '
          'layout; this app is not.',
          style: t.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        if (sawt.rows.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No rows yet. A certificate enters the SAWT once you have '
              'confirmed it and it has no errors.',
              textAlign: TextAlign.center,
            ),
          ),
        for (final r in sawt.rows)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${r.seq}. ${r.name}', style: t.textTheme.titleMedium),
                  Text(
                    '${Tin(r.tin, r.branch).display} · ${r.atc} · '
                    '${formatRate(r.rateBp)}%',
                    style: t.textTheme.bodySmall,
                  ),
                  Figure('Income payment', formatCentavos(r.income)),
                  Figure('Tax withheld', formatCentavos(r.withheld)),
                  if (!r.rateListed)
                    Note(
                      'Rate is tax divided by income, not one of your listed '
                      'rates. Check the certificate.',
                      icon: Icons.warning_amber,
                      color: AppTheme.caution(scheme),
                    ),
                ],
              ),
            ),
          ),
        if (sawt.excluded.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Left out (${sawt.excluded.length})',
            style: t.textTheme.titleSmall,
          ),
          for (final e in sawt.excluded)
            Note(
              '${e.certificate.payorName.isEmpty ? 'Unnamed payor' : e.certificate.payorName}, '
              '${formatCentavos(e.certificate.withheld)} withheld: ${e.reason}',
              icon: Icons.remove_circle_outline,
              color: AppTheme.caution(scheme),
            ),
        ],
      ],
    );
  }
}
