import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../data/photo_reader.dart';
import '../domain/certificate.dart';
import '../domain/dates.dart';
import '../domain/money.dart';
import '../domain/ocr_parser.dart';
import 'certificate_screen.dart';
import 'theme.dart';

class CertificatesTab extends StatefulWidget {
  const CertificatesTab({required this.store, super.key});

  final AppStore store;

  @override
  State<CertificatesTab> createState() => _CertificatesTabState();
}

class _CertificatesTabState extends State<CertificatesTab> {
  bool _reading = false;

  AppStore get store => widget.store;

  void _open(Certificate c, {required bool isNew}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            CertificateScreen(store: store, certificate: c, isNew: isNew),
      ),
    );
  }

  Certificate _read(String text, String source) => parse2307Text(
    text,
    id: store.newId(),
    ownTin: store.settings.tin,
    ratesBp: store.settings.ratesBp,
    source: source,
  );

  Future<void> _photo({required bool camera}) async {
    setState(() => _reading = true);
    try {
      final text = await readCertificatePhoto(camera: camera);
      if (!mounted || text == null) return;
      _open(_read(text, 'photo'), isNew: true);
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('The photo could not be read: $e')),
      );
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _paste() async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Paste the certificate text'),
        content: SizedBox(
          width: 560,
          child: TextField(
            controller: controller,
            autofocus: true,
            minLines: 8,
            maxLines: 14,
            decoration: const InputDecoration(
              labelText: 'Text of one 2307',
              helperText:
                  'From a PDF, an email, or another scanner. One certificate at a time.',
              helperMaxLines: 2,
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
            child: const Text('Read it'),
          ),
        ],
      ),
    );
    if (!mounted || text == null || text.trim().isEmpty) return;
    _open(_read(text, 'text'), isNew: true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = store.settings;
    final certs = store.certificates;
    final dupes = duplicateIds(certs);

    return PageBody(
      children: [
        if (s.ownBase.isEmpty)
          Note(
            'Set your own TIN and the return period in Settings first. '
            'The reader uses your TIN to tell payee from payor.',
            icon: Icons.info_outline,
            color: AppTheme.caution(scheme),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (photoReadingSupported) ...[
              FilledButton.icon(
                onPressed: _reading ? null : () => _photo(camera: true),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Photograph a 2307'),
              ),
              OutlinedButton.icon(
                onPressed: _reading ? null : () => _photo(camera: false),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('From gallery'),
              ),
            ],
            if (photoReadingSupported)
              OutlinedButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste),
                label: const Text('Paste text'),
              )
            else
              FilledButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste),
                label: const Text('Paste text'),
              ),
            OutlinedButton.icon(
              onPressed: () => _open(
                Certificate(id: store.newId(), payeeTin: s.tin),
                isNew: true,
              ),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Type one in'),
            ),
          ],
        ),
        if (_reading)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(),
          ),
        if (!photoReadingSupported)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Photo reading runs in the Android app. Here, paste the '
              'certificate text or type it in.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 12),
        if (certs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Text(
              'No certificates yet. Capture each BIR Form 2307 your customers '
              'gave you for this period; every reading waits for you to '
              'confirm it against the paper.',
              textAlign: TextAlign.center,
            ),
          )
        else
          Text(
            '${certs.length} certificate${certs.length == 1 ? '' : 's'} · '
            '${certs.where((c) => !c.confirmed).length} to confirm',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        for (final c in certs.reversed)
          _CertificateCard(
            certificate: c,
            issues: checkCertificate(c, s),
            duplicate: dupes.contains(c.id),
            onTap: () => _open(c, isNew: false),
          ),
      ],
    );
  }
}

class _CertificateCard extends StatelessWidget {
  const _CertificateCard({
    required this.certificate,
    required this.issues,
    required this.duplicate,
    required this.onTap,
  });

  final Certificate certificate;
  final List<Issue> issues;
  final bool duplicate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = certificate;
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final errors = issues.where((i) => i.severity == Severity.error).toList();
    final warnings = issues.length - errors.length;

    final Widget status;
    if (errors.isNotEmpty) {
      status = Note(
        'Left out: ${errors.first.message}',
        icon: Icons.error_outline,
        color: AppTheme.bad(scheme),
      );
    } else if (!c.confirmed) {
      status = Note(
        'To confirm against the paper',
        icon: Icons.pending_outlined,
        color: AppTheme.caution(scheme),
      );
    } else if (warnings > 0) {
      status = Note(
        'Counted · $warnings thing${warnings == 1 ? '' : 's'} to check',
        icon: Icons.warning_amber,
        color: AppTheme.caution(scheme),
      );
    } else {
      status = Note(
        'Counted',
        icon: Icons.check_circle_outline,
        color: AppTheme.good(scheme),
      );
    }

    final period = c.from == null || c.to == null
        ? 'period not set'
        : '${formatDate(c.from!)} – ${formatDate(c.to!)}';
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                c.payorName.isEmpty ? 'Payor not read' : c.payorName,
                style: t.textTheme.titleMedium,
              ),
              Text(
                '${c.payorTin.isEmpty ? 'no TIN' : c.payorTin} · $period',
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Figure('Income payment', formatCentavos(c.income)),
              Figure('Tax withheld', formatCentavos(c.withheld)),
              status,
              if (duplicate)
                Note(
                  'Looks like the same certificate as another one here. '
                  'Delete one, or the credit is counted twice.',
                  icon: Icons.copy_all_outlined,
                  color: AppTheme.bad(scheme),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
