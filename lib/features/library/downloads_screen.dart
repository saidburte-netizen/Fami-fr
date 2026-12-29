import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/formatters.dart';
import '../../core/ids.dart';
import '../../core/validators.dart';
import '../../data/models/common.dart';
import '../../data/models/workshop_models.dart';
import '../../state/auth_controller.dart';
import '../../state/core_providers.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

String downloadStatusTone(String status) {
  switch (status) {
    case 'completed':
      return 'success';
    case 'failed':
      return 'error';
    case 'downloading':
    case 'verifying':
      return 'warning';
    case 'queued':
      return 'info';
    default:
      return 'neutral';
  }
}

IconData downloadStatusIcon(String status) {
  switch (status) {
    case 'downloading':
      return Icons.downloading_rounded;
    case 'verifying':
      return Icons.fact_check_outlined;
    case 'completed':
      return Icons.task_alt_rounded;
    case 'failed':
      return Icons.error_outline_rounded;
    case 'cancelled':
      return Icons.block_rounded;
    default:
      return Icons.schedule_rounded;
  }
}

IconData downloadKindIcon(String kind) {
  switch (kind) {
    case 'firmware':
      return Icons.system_update_alt_rounded;
    case 'document':
      return Icons.description_outlined;
    default:
      return Icons.menu_book_outlined;
  }
}

String _checksumPillLabel(bool? verified) {
  if (verified == true) return 'Checksum matched';
  if (verified == false) return 'Checksum mismatch';
  return 'Checksum not checked';
}

String _checksumTone(bool? verified) {
  if (verified == true) return 'verified';
  if (verified == false) return 'error';
  return 'unverified';
}

bool _isOpenStatus(String status) =>
    status == 'queued' || status == 'downloading' || status == 'verifying';

// --------------------------------------------------------------------------- tracker

/// A checklist of files to fetch from official sources on the workstation.
/// Phone Master Pro never downloads, flashes or executes anything itself.
class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(downloadsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Download tracker'),
        actions: [
          IconButton(
            tooltip: 'Track a new download',
            onPressed: () => context.push(Routes.downloadEdit),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(downloadsProvider),
        builder: (all) {
          final records = List<DownloadRecord>.from(all)
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          final open = records.where((r) => _isOpenStatus(r.status)).toList();
          final finished =
              records.where((r) => !_isOpenStatus(r.status)).toList();
          final problems = finished.where((r) => r.status == 'failed').length;
          return ListView(
            children: [
              PageBody(
                maxWidth: 900,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Callout(
                      tone: 'info',
                      icon: Icons.checklist_rounded,
                      title: 'A checklist for workstation downloads',
                      text:
                          'Phone Master Pro does not download, flash or execute files. Record the firmware packages, schematics and guides you fetch from official sources so you can track what is still needed, what arrived and whether its checksum matched. Entries sync with your account like other workshop data.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => context.push(Routes.downloadEdit),
                      icon: const Icon(Icons.playlist_add_rounded),
                      label: const Text('Track a download'),
                    ),
                    if (records.isEmpty) ...[
                      const SizedBox(height: 16),
                      EmptyState(
                        icon: Icons.download_for_offline_outlined,
                        title: 'Nothing on the download list',
                        message:
                            'Open a firmware record and choose "Track this firmware" to add it here, or add a document or guide you need to fetch from an official source.',
                        actionLabel: 'Track a download',
                        onAction: () => context.push(Routes.downloadEdit),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          Pill('${open.length} open', tone: 'info'),
                          Pill('${finished.length} finished', tone: 'neutral'),
                          if (problems > 0)
                            Pill('$problems with a problem', tone: 'error'),
                        ],
                      ),
                      if (open.isNotEmpty) ...[
                        SectionHeader(
                          title: 'Open items',
                          subtitle:
                              'Still to fetch, fetching on the workstation, or waiting for a checksum check',
                        ),
                        for (final r in open) _DownloadCard(record: r),
                      ],
                      if (finished.isNotEmpty) ...[
                        SectionHeader(
                          title: 'Finished',
                          subtitle:
                              'Fetched, cancelled, or set aside because of a problem',
                        ),
                        for (final r in finished) _DownloadCard(record: r),
                      ],
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'Checksum results are recorded from your own comparison on the workstation (for example with certutil, sha256sum or Get-FileHash). The app cannot verify a file it never sees.',
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.45),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DownloadCard extends ConsumerWidget {
  const _DownloadCard({required this.record});

  final DownloadRecord record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final r = record;
    final tone = downloadStatusTone(r.status);
    final checksum = (r.checksum ?? '').trim();
    final hasChecksum = checksum.isNotEmpty;
    final source = (r.sourceUrl ?? '').trim();
    final linkedFirmware =
        r.kind == 'firmware' && (r.entityId ?? '').trim().isNotEmpty;

    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(
                  icon: downloadKindIcon(r.kind),
                  color: toneColor(context, tone),
                  size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.title,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${downloadKindLabel(r.kind)} - updated ${Fmt.relative(r.updatedAt)}',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Pill(
                downloadStatusLabel(r.status),
                tone: tone,
                icon: downloadStatusIcon(r.status),
              ),
              if (hasChecksum)
                Pill(
                  _checksumPillLabel(r.checksumVerified),
                  tone: _checksumTone(r.checksumVerified),
                  icon: r.checksumVerified == true
                      ? Icons.verified_rounded
                      : (r.checksumVerified == false
                          ? Icons.gpp_bad_outlined
                          : Icons.help_outline_rounded),
                ),
              if (r.totalBytes != null)
                Pill('Size ${Fmt.bytes(r.totalBytes)}', tone: 'neutral'),
              if (r.dirty)
                const Pill('Local change waiting to sync', tone: 'warning'),
            ],
          ),
          if (hasChecksum) ...[
            const SizedBox(height: 8),
            SelectableText(
              '${(r.checksumAlgorithm ?? '').trim().isEmpty ? 'Checksum' : r.checksumAlgorithm!.trim()}: $checksum',
              style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => _pickAndSetStatus(context, ref, r),
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: const Text('Update status'),
              ),
              if (hasChecksum)
                OutlinedButton.icon(
                  onPressed: () => _pickAndSetChecksum(context, ref, r),
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Checksum result'),
                ),
              if (source.isNotEmpty)
                ExternalLinkButton(url: source, label: 'Open official source'),
              if (linkedFirmware)
                OutlinedButton.icon(
                  onPressed: () =>
                      context.go(Routes.firmwareDetail(r.entityId!)),
                  icon: const Icon(Icons.system_update_alt_rounded, size: 18),
                  label: const Text('Firmware record'),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: () => context.push(Routes.downloadEditFor(id: r.id)),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error),
                onPressed: () => _confirmAndDelete(context, ref, r),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Remove'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------------- actions

Future<T?> _pickOption<T>(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<({T value, String label, String description, IconData icon})>
      options,
}) {
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(subtitle,
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    height: 1.4)),
            const SizedBox(height: 8),
            for (final o in options)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(o.icon),
                title: Text(o.label),
                subtitle: Text(o.description),
                onTap: () => Navigator.of(ctx).pop(o.value),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _pickAndSetStatus(
    BuildContext context, WidgetRef ref, DownloadRecord r) async {
  const descriptions = {
    'queued': 'On the list, not fetched yet.',
    'downloading':
        'You are fetching it from the official source on a workstation.',
    'verifying':
        'The file is on the workstation and its checksum is being compared.',
    'completed': 'The file was fetched and stored on the workstation.',
    'failed':
        'The fetch failed or the checksum did not match. Check the source.',
    'cancelled': 'No longer needed for this job.',
  };
  final picked = await _pickOption<String>(
    context,
    title: 'Update download status',
    subtitle: r.title,
    options: [
      for (final s in kDownloadStatuses)
        (
          value: s.value,
          label: s.label,
          description: descriptions[s.value] ?? '',
          icon: downloadStatusIcon(s.value),
        ),
    ],
  );
  if (picked == null || picked == r.status || !context.mounted) return;
  try {
    final updated =
        r.copyWith(status: picked, updatedAt: nowIso(), dirty: true);
    final repo = ref.read(workshopRepositoryProvider);
    await repo.saveDownload(updated);
    await repo.addAudit(
      r.userId,
      'download.status',
      entityType: 'download',
      entityId: r.id,
      details: {'from': r.status, 'to': picked, 'title': r.title},
    );
    refreshData(ref);
    if (context.mounted) {
      showAppSnack(
          context, 'Marked "${r.title}" as ${downloadStatusLabel(picked)}.');
    }
  } catch (e) {
    if (context.mounted) {
      showAppSnack(context, 'Could not update the download status: $e',
          error: true);
    }
  }
}

Future<void> _pickAndSetChecksum(
    BuildContext context, WidgetRef ref, DownloadRecord r) async {
  final picked = await _pickOption<String>(
    context,
    title: 'Checksum result',
    subtitle:
        'Compare the official checksum with the file on your workstation before recording the result.',
    options: const [
      (
        value: 'matched',
        label: 'Matches the official checksum',
        description: 'The workstation file matched the published checksum.',
        icon: Icons.verified_rounded
      ),
      (
        value: 'mismatch',
        label: 'Does not match',
        description:
            'Do not use the file. Re-download from the official source.',
        icon: Icons.gpp_bad_outlined
      ),
      (
        value: 'unchecked',
        label: 'Not checked yet',
        description: 'Clear the recorded checksum result.',
        icon: Icons.help_outline_rounded
      ),
    ],
  );
  if (picked == null || !context.mounted) return;
  final bool? value =
      picked == 'matched' ? true : (picked == 'mismatch' ? false : null);
  if (value == r.checksumVerified) return;
  try {
    final updated = r.copyWith(
      checksumVerified: value,
      clearChecksumVerified: value == null,
      updatedAt: nowIso(),
      dirty: true,
    );
    final repo = ref.read(workshopRepositoryProvider);
    await repo.saveDownload(updated);
    await repo.addAudit(
      r.userId,
      'download.checksum',
      entityType: 'download',
      entityId: r.id,
      details: {'result': picked, 'title': r.title},
    );
    refreshData(ref);
    if (context.mounted) {
      showAppSnack(
          context, 'Checksum result saved: ${_checksumPillLabel(value)}.');
    }
  } catch (e) {
    if (context.mounted) {
      showAppSnack(context, 'Could not save the checksum result: $e',
          error: true);
    }
  }
}

Future<void> _confirmAndDelete(
    BuildContext context, WidgetRef ref, DownloadRecord r) async {
  final ok = await showConfirmDialog(
    context,
    title: 'Remove from the download tracker?',
    message:
        '"${r.title}" is removed from this phone and from your account at the next sync. Files already saved on your workstation are not touched.',
    confirmLabel: 'Remove',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  try {
    final userId = ref.read(authControllerProvider).effectiveUserId;
    final repo = ref.read(workshopRepositoryProvider);
    await repo.deleteDownload(r.id, r.userId);
    await repo.addAudit(
      userId,
      'download.delete',
      entityType: 'download',
      entityId: r.id,
      details: {'title': r.title},
    );
    refreshData(ref);
    if (context.mounted) {
      showAppSnack(context, 'Removed "${r.title}" from the download tracker.');
    }
  } catch (e) {
    if (context.mounted) {
      showAppSnack(context, 'Could not remove the entry: $e', error: true);
    }
  }
}

// --------------------------------------------------------------------------- editor

class DownloadEditScreen extends ConsumerStatefulWidget {
  const DownloadEditScreen({super.key, this.recordId});

  final String? recordId;

  @override
  ConsumerState<DownloadEditScreen> createState() => _DownloadEditScreenState();
}

class _DownloadEditScreenState extends ConsumerState<DownloadEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _sourceUrl = TextEditingController();
  final _checksum = TextEditingController();
  final _checksumAlgo = TextEditingController(text: 'SHA-256');

  String _kind = 'firmware';
  bool _loading = false;
  bool _saving = false;
  String? _loadError;
  DownloadRecord? _existing;

  bool get _isEdit => widget.recordId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final userId = ref.read(authControllerProvider).effectiveUserId;
      final all = await ref.read(workshopRepositoryProvider).downloads(userId);
      DownloadRecord? found;
      for (final d in all) {
        if (d.id == widget.recordId) found = d;
      }
      if (!mounted) return;
      if (found == null) {
        setState(() {
          _loading = false;
          _loadError = 'This download entry no longer exists on this phone.';
        });
        return;
      }
      setState(() {
        _existing = found;
        _kind = found!.kind;
        _title.text = found.title;
        _sourceUrl.text = found.sourceUrl ?? '';
        _checksum.text = found.checksum ?? '';
        _checksumAlgo.text = (found.checksumAlgorithm ?? '').trim().isEmpty
            ? 'SHA-256'
            : found.checksumAlgorithm!.trim();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = 'Could not load the download entry: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _sourceUrl.dispose();
    _checksum.dispose();
    _checksumAlgo.dispose();
    super.dispose();
  }

  String? _orNull(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final auth = ref.read(authControllerProvider);
      final userId = auth.effectiveUserId;
      final now = nowIso();
      final previous = _existing;
      final checksum = _orNull(_checksum);
      final algorithm = checksum == null ? null : _orNull(_checksumAlgo);
      final previousChecksum = (previous?.checksum ?? '').trim();
      final previousAlgorithm = (previous?.checksumAlgorithm ?? '').trim();
      final checksumUnchanged = checksum ==
              (previousChecksum.isEmpty ? null : previousChecksum) &&
          algorithm == (previousAlgorithm.isEmpty ? null : previousAlgorithm);
      final record = DownloadRecord(
        id: previous?.id ?? newId(),
        userId: previous?.userId ?? userId,
        kind: _kind,
        entityId: previous?.entityId,
        title: _title.text.trim(),
        sourceUrl: _orNull(_sourceUrl),
        status: previous?.status ?? 'queued',
        bytesReceived: previous?.bytesReceived ?? 0,
        totalBytes: previous?.totalBytes,
        checksum: checksum,
        checksumAlgorithm: algorithm,
        // A changed checksum or algorithm invalidates any earlier comparison.
        checksumVerified: checksum == null || !checksumUnchanged
            ? null
            : previous?.checksumVerified,
        error: previous?.error,
        createdAt: previous?.createdAt ?? now,
        updatedAt: now,
        dirty: true,
      );
      final repo = ref.read(workshopRepositoryProvider);
      await repo.saveDownload(record);
      await repo.addAudit(
        userId,
        _isEdit ? 'download.update' : 'download.track',
        entityType: 'download',
        entityId: record.id,
        details: {'title': record.title, 'kind': record.kind},
      );
      refreshData(ref);
      if (!mounted) return;
      showAppSnack(
          context,
          _isEdit
              ? 'Download entry updated and queued for sync.'
              : 'Added to the download tracker. Fetch it from the official source on your workstation.');
      context.pop();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnack(context, 'Could not save the download entry: $e',
            error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Download entry')),
        body: const LoadingView(label: 'Loading download entry...'),
      );
    }
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Download entry')),
        body: ErrorView(
            title: 'Entry unavailable', message: _loadError!, onRetry: _load),
      );
    }
    final previous = _existing;
    return Scaffold(
      appBar: AppBar(
          title: Text(_isEdit ? 'Edit download entry' : 'Track a download')),
      body: ListView(
        children: [
          PageBody(
            maxWidth: 680,
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'What do you need to fetch?'),
                  AppCard(
                    child: Column(
                      children: [
                        DropdownButtonFormField<String>(
                          value: _kind,
                          decoration: const InputDecoration(
                              labelText: 'Kind of file',
                              prefixIcon: Icon(Icons.category_outlined)),
                          items: [
                            for (final k in kDownloadKinds)
                              DropdownMenuItem(
                                value: k.value,
                                child: Text(k.label),
                              ),
                          ],
                          onChanged: (v) => setState(() => _kind = v ?? _kind),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _title,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                              labelText: 'Title *',
                              hintText:
                                  'e.g. Pixel 6 factory image - Android 14',
                              prefixIcon: Icon(Icons.title_rounded)),
                          validator: (v) => Validators.name(v, 'Title'),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _sourceUrl,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          decoration: const InputDecoration(
                              labelText: 'Official source URL',
                              hintText: 'https://...',
                              prefixIcon: Icon(Icons.link_rounded)),
                          validator: (v) =>
                              Validators.httpsUrl(v, required: false),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _checksum,
                          autocorrect: false,
                          decoration: const InputDecoration(
                              labelText: 'Expected checksum (optional)',
                              hintText: 'Published by the official source',
                              prefixIcon: Icon(Icons.fingerprint_rounded)),
                          validator: (v) => Validators.checksum(
                              v, _orNull(_checksumAlgo) ?? 'SHA-256'),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _checksumAlgo,
                          autocorrect: false,
                          decoration: const InputDecoration(
                              labelText: 'Checksum algorithm',
                              hintText: 'SHA-256 or MD5',
                              prefixIcon: Icon(Icons.tag_rounded)),
                          validator: (v) {
                            if (_orNull(_checksum) == null) return null;
                            return (v == null || v.trim().isEmpty)
                                ? 'Algorithm is required when a checksum is set'
                                : null;
                          },
                        ),
                      ],
                    ),
                  ),
                  if (previous != null) ...[
                    const SizedBox(height: 10),
                    AppCard(
                      child: Column(
                        children: [
                          InfoRow(
                              label: 'Status',
                              value: downloadStatusLabel(previous.status)),
                          if ((previous.entityId ?? '').isNotEmpty)
                            InfoRow(
                                label: 'Linked firmware record',
                                value: previous.entityId!,
                                selectable: true),
                          InfoRow(
                              label: 'Created',
                              value: Fmt.dateTime(previous.createdAt)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  const Callout(
                    tone: 'warning',
                    icon: Icons.desktop_windows_rounded,
                    text:
                        'This only records the item on your list. Fetch the file yourself from the official source on a workstation, check its published checksum, and never use a mirror or re-upload you cannot verify.',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Status is changed from the tracker after you save; new entries start as "To fetch". Changing the checksum or its algorithm clears any recorded checksum result.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.save_outlined),
                    label: Text(_saving
                        ? 'Saving...'
                        : (_isEdit
                            ? 'Save changes'
                            : 'Add to download tracker')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
