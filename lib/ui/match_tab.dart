import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../domain/matcher.dart';
import '../domain/money.dart';
import '../domain/tin.dart';
import 'theme.dart';

/// Certificates against booked income, customer by customer.
class MatchTab extends StatelessWidget {
  const MatchTab({required this.store, super.key});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final r = store.reconciliation;
    final waiting = store.sawt.excluded.length;

    return PageBody(
      children: [
        Figure('Income on certificates', formatCentavos(r.certIncome)),
        Figure(
          'Booked income, same customers',
          formatCentavos(r.bookedWithCertificate),
        ),
        Figure('Tax credit on certificates', formatCentavos(r.certWithheld)),
        Figure(
          'Credit resting on income not in the books',
          formatCentavos(r.creditAtRisk),
          color: r.creditAtRisk > 0
              ? AppTheme.bad(scheme)
              : AppTheme.good(scheme),
        ),
        Text(
          'A creditable withholding tax is claimed against tax on income you '
          'declare. Agreement is judged within '
          '${formatCentavos(store.settings.tolerance)} per customer (Settings).',
          style: t.textTheme.bodySmall,
        ),
        if (waiting > 0)
          Note(
            '$waiting certificate${waiting == 1 ? ' is' : 's are'} not counted '
            'here yet (unconfirmed or with errors). See the SAWT tab.',
            icon: Icons.pending_outlined,
            color: AppTheme.caution(scheme),
          ),
        const SizedBox(height: 8),
        if (r.payors.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Nothing to match yet. Confirm at least one certificate and '
              'bring in your booked income.',
              textAlign: TextAlign.center,
            ),
          ),
        for (final p in r.payors) _PayorCard(p),
      ],
    );
  }
}

class _PayorCard extends StatelessWidget {
  const _PayorCard(this.p);

  final PayorMatch p;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final (String text, IconData icon, Color color) = switch (p.status) {
      MatchStatus.matched => (
        'Agrees with the books.',
        Icons.check_circle_outline,
        AppTheme.good(scheme),
      ),
      MatchStatus.certificateOverBooks => (
        'Certificate shows ${formatCentavos(p.difference)} more income than '
            'the books. Book the missing sales, or '
            '${formatCentavos(p.creditAtRisk)} of this credit is at risk.',
        Icons.error_outline,
        AppTheme.bad(scheme),
      ),
      MatchStatus.certificateNotInBooks => (
        'No booked income from this customer in the period. The whole '
            'credit of ${formatCentavos(p.creditAtRisk)} is at risk until '
            'the income is in the books.',
        Icons.error_outline,
        AppTheme.bad(scheme),
      ),
      MatchStatus.booksOverCertificate => (
        'Books show ${formatCentavos(-p.difference)} more than the '
            'certificates. A 2307 may be missing: ask the customer.',
        Icons.warning_amber,
        AppTheme.caution(scheme),
      ),
      MatchStatus.bookedNoCertificate => (
        'Booked income but no certificate. If this customer withholds, '
            'ask for the 2307.',
        Icons.help_outline,
        AppTheme.caution(scheme),
      ),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p.name.isEmpty ? 'TIN ${p.tin}' : p.name,
              style: t.textTheme.titleMedium,
            ),
            Text(
              '${Tin(p.tin, '').display} · ${p.certificates} '
              'certificate${p.certificates == 1 ? '' : 's'}',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Figure('On certificates', formatCentavos(p.certIncome)),
            Figure('In the books', formatCentavos(p.booked)),
            Figure('Tax withheld', formatCentavos(p.certWithheld)),
            Note(text, icon: icon, color: color),
          ],
        ),
      ),
    );
  }
}
