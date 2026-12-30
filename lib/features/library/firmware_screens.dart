import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/formatters.dart';
import '../../core/ids.dart';
import '../../core/validators.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/common.dart';
import '../../data/models/workshop_models.dart';
import '../../state/auth_controller.dart';
import '../../state/core_providers.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';
import 'downloads_screen.dart';

String verificationTone(String status, bool verified) {
  if (verified && status == 'official_source') return 'verified';
  if (verified || status == 'checksum_verified') return 'success';
  return 'unverified';
}

String verificationLabel(String status, bool verified) {
  if (verified) {
    return status == 'official_source' ? 'Official source' : 'Verified';
  }
  switch (status) {
    case 'checksum_verified':
      return 'Checksum verified';
    case 'official_source':
      return 'Official source - unconfirmed';
    default:
      return 'Unverified - check before use';
  }
}

String sourceTypeLabel(String type) {
  switch (type) {
    case 'official_page':
      return 'Official web page';
    case 'direct_file':
      return 'Direct file link';
    case 'official_tool':
      return 'Official flash tool';
    case 'official_support':
      return 'Official support page';
    default:
      return type.replaceAll('_', ' ');
  }
}

// --------------------------------------------------------------------------- firmware center

class FirmwareCenterScreen extends ConsumerWidget {
  const FirmwareCenterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final firmware = ref.watch(firmwareListProvider);
    final all =
        ref.watch(allFirmwareProvider).valueOrNull ?? const <Firmware>[];
    final sources = ref.watch(firmwareSourcesProvider).valueOrNull ??
        const <FirmwareSource>[];
    final auth = ref.watch(authControllerProvider);
    final favoriteKeys =
        ref.watch(favoriteKeysProvider).valueOrNull ?? const <String>{};
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Firmware center'),
        actions: [
          if (auth.isOnline)
            IconButton(
                tooltip: 'Re-check administrator access',
                onPressed: () =>
                    ref.read(authControllerProvider.notifier).refreshProfile(),
                icon: const Icon(Icons.verified_user_outlined)),
          if (auth.isAdmin)
            IconButton(
                tooltip: 'Add firmware record',
                onPressed: () => context.push(Routes.firmwareEditFor()),
                icon: const Icon(Icons.add_rounded)),
        ],
      ),
      body: AsyncView(
        value: firmware,
        onRetry: () => ref.invalidate(firmwareListProvider),
        builder: (list) {
          final byBrand = <String, List<Firmware>>{};
          for (final f in list) {
            byBrand.putIfAbsent(f.brandName, () => []).add(f);
          }
          final brands = byBrand.keys.toList()..sort();
          final deleted = all.where((f) => f.isDeleted).toList();
          return ListView(
            children: [
              PageBody(
                maxWidth: 1040,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Callout(
                      tone: 'warning',
                      icon: Icons.system_update_alt_rounded,
                      title: 'Reference records, not downloads',
                      text:
                          'Each record points to the manufacturer\'s official source for an exact model and codename. Phone Master Pro never downloads or flashes firmware; flashing is done by a technician on a workstation. Checksums are shown only when the source publishes them.',
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => context.push(Routes.flashing),
                      icon: const Icon(Icons.desktop_windows_rounded, size: 18),
                      label:
                          const Text('Open the workstation flashing workflow'),
                    ),
                    const SizedBox(height: 8),
                    if (list.isEmpty)
                      EmptyState(
                        icon: Icons.system_update_alt_rounded,
                        title: 'No firmware records yet',
                        message: auth.isAdmin
                            ? 'Add the first firmware record from an official manufacturer source. Records are saved locally first and pushed to Supabase.'
                            : 'Firmware records are maintained by administrators. Sync with your account or ask an administrator to add official-source records.',
                        actionLabel:
                            auth.isAdmin ? 'Add firmware record' : null,
                        onAction: auth.isAdmin
                            ? () => context.push(Routes.firmwareEditFor())
                            : null,
                      )
                    else
                      for (final brand in brands) ...[
                        SectionHeader(
                          title: brand,
                          subtitle:
                              '${byBrand[brand]!.length} firmware record(s)',
                          padding: const EdgeInsets.only(top: 16, bottom: 8),
                        ),
                        ResponsiveWrap(
                          minItemWidth: 340,
                          children: [
                            for (final f in byBrand[brand]!)
                              AppCard(
                                onTap: () =>
                                    context.push(Routes.firmwareDetail(f.id)),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        IconBadge(
                                            icon:
                                                Icons.system_update_alt_rounded,
                                            color:
                                                toneColor(context, 'warning'),
                                            size: 38),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                  '${f.modelName} (${f.codename})',
                                                  style: theme
                                                      .textTheme.titleSmall
                                                      ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w800)),
                                              const SizedBox(height: 2),
                                              Text(
                                                  f.firmwareVersion ??
                                                      f.sourceName ??
                                                      'Firmware record',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant)),
                                            ],
                                          ),
                                        ),
                                        if (favoriteKeys
                                            .contains('firmware|${f.id}'))
                                          Icon(Icons.bookmark_rounded,
                                              size: 16,
                                              color:
                                                  theme.colorScheme.secondary),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if ((f.androidVersion ?? '').isNotEmpty)
                                          Pill('Android ${f.androidVersion}',
                                              tone: 'info'),
                                        if ((f.region ?? '').isNotEmpty)
                                          Pill(f.region!, tone: 'neutral'),
                                        Pill(
                                            verificationLabel(
                                                f.verificationStatus,
                                                f.verified),
                                            tone: verificationTone(
                                                f.verificationStatus,
                                                f.verified)),
                                        if (f.dirty)
                                          const Pill(
                                              'Edited locally - sync pending',
                                              tone: 'warning'),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    const SizedBox(height: 8),
                    const SectionHeader(
                        title: 'Official brand download & support sources',
                        subtitle:
                            'Use these official portals for models not listed above'),
                    if (sources.isEmpty)
                      const AppCard(
                          child: Text(
                              'No source links are recorded in the catalog.'))
                    else
                      for (final s in sources) ...[
                        AppCard(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                      child: Text(s.title,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                  fontWeight:
                                                      FontWeight.w800))),
                                  Pill(s.verified ? 'Official' : 'Unverified',
                                      tone: s.verified
                                          ? 'verified'
                                          : 'unverified'),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                  [
                                    if (s.brandName.isNotEmpty) s.brandName,
                                    if ((s.sourceType ?? '').isNotEmpty)
                                      sourceTypeLabel(s.sourceType!)
                                  ].join(' - '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant)),
                              if ((s.description ?? '').trim().isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(s.description!.trim(),
                                    style: theme.textTheme.bodySmall
                                        ?.copyWith(height: 1.45)),
                              ],
                              const SizedBox(height: 8),
                              ExternalLinkButton(
                                  url: s.url, label: 'Open official source'),
                            ],
                          ),
                        ),
                      ],
                    if (auth.isAdmin && deleted.isNotEmpty) ...[
                      const SectionHeader(
                          title: 'Archived firmware records (admin)',
                          subtitle:
                              'Soft-deleted records kept for sync history'),
                      for (final f in deleted)
                        AppCard(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              IconBadge(
                                  icon: Icons.archive_outlined,
                                  size: 32,
                                  color: toneColor(context, 'neutral')),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text(
                                      '${f.brandName} ${f.modelName} (${f.codename})',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600))),
                              TextButton(
                                onPressed: () async {
                                  await ref
                                      .read(catalogRepositoryProvider)
                                      .restoreFirmware(f.id);
                                  ref
                                      .read(refreshTickProvider.notifier)
                                      .state++;
                                  if (context.mounted) {
                                    showAppSnack(context,
                                        'Firmware record restored and queued for sync.');
                                  }
                                },
                                child: const Text('Restore'),
                              ),
                            ],
                          ),
                        ),
                    ],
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

// --------------------------------------------------------------------------- firmware detail

class FirmwareDetailScreen extends ConsumerWidget {
  const FirmwareDetailScreen({super.key, required this.firmwareId});

  final String firmwareId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(firmwareByIdProvider(firmwareId));
    final auth = ref.watch(authControllerProvider);
    final theme = Theme.of(context);
    final tracked = (ref.watch(downloadsProvider).valueOrNull ??
            const <DownloadRecord>[])
        .where((d) => d.kind == 'firmware' && d.entityId == firmwareId)
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Firmware record'),
        actions: [
          FavoriteButton(entityType: 'firmware', entityId: firmwareId),
          if (auth.isAdmin &&
              async.valueOrNull != null &&
              !async.valueOrNull!.isDeleted)
            IconButton(
                tooltip: 'Edit firmware record',
                onPressed: () =>
                    context.push(Routes.firmwareEditFor(id: firmwareId)),
                icon: const Icon(Icons.edit_outlined)),
        ],
      ),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(firmwareByIdProvider(firmwareId)),
        builder: (f) {
          if (f == null) {
            return const EmptyState(
                icon: Icons.system_update_alt_rounded,
                title: 'Firmware record not found',
                message:
                    'This record is not on this phone. Sync with your account or return to the firmware center.');
          }
          final tone = verificationTone(f.verificationStatus, f.verified);
          return ListView(
            children: [
              PageBody(
                maxWidth: 860,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (f.isDeleted)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Callout(
                            tone: 'warning',
                            icon: Icons.archive_outlined,
                            title: 'Archived record',
                            text:
                                'An administrator deleted this firmware record. It is hidden from the catalog and will be removed from other devices on their next sync.'),
                      ),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const IconBadge(
                                  icon: Icons.system_update_alt_rounded,
                                  size: 50,
                                  color: Color(0xFFF59E0B)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${f.brandName} ${f.modelName}',
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.3)),
                                    const SizedBox(height: 3),
                                    Text('Codename ${f.codename}',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Pill(
                                  verificationLabel(
                                      f.verificationStatus, f.verified),
                                  tone: tone,
                                  icon: f.verified
                                      ? Icons.verified_rounded
                                      : Icons.help_outline_rounded),
                              Pill(sourceTypeLabel(f.sourceType), tone: 'info'),
                              Pill('Updated ${Fmt.relative(f.updatedAt)}',
                                  tone: 'neutral'),
                              if (f.dirty)
                                const Pill('Local edit waiting to sync',
                                    tone: 'warning',
                                    icon: Icons.cloud_upload_outlined),
                            ],
                          ),
                          const SizedBox(height: 12),
                          InfoRow(
                              label: 'Firmware version',
                              value: f.firmwareVersion ?? '-'),
                          InfoRow(
                              label: 'Android version',
                              value: f.androidVersion ?? '-'),
                          InfoRow(
                              label: 'Build number',
                              value: f.buildNumber ?? '-'),
                          InfoRow(
                              label: 'Region / variant',
                              value: f.region ?? '-'),
                          InfoRow(
                              label: 'Source name', value: f.sourceName ?? '-'),
                          InfoRow(
                              label: 'File size',
                              value: f.fileSizeBytes == null
                                  ? 'Not published on source page'
                                  : Fmt.bytes(f.fileSizeBytes)),
                          InfoRow(
                              label: 'Checksum',
                              value: f.checksum ??
                                  'Not published on source page - check the official source before flashing',
                              selectable: f.checksum != null),
                          if ((f.checksumAlgorithm ?? '').isNotEmpty)
                            InfoRow(
                                label: 'Checksum algorithm',
                                value: f.checksumAlgorithm!),
                          InfoRow(
                              label: 'Published at',
                              value: f.publishedAt == null
                                  ? '-'
                                  : Fmt.date(f.publishedAt)),
                          InfoRow(
                              label: 'Record updated',
                              value: Fmt.dateTime(f.updatedAt)),
                          const SizedBox(height: 10),
                          ExternalLinkButton(
                              url: f.sourceUrl,
                              label: 'Open official source page'),
                          const SizedBox(height: 8),
                          _TrackFirmwareButton(firmware: f, tracked: tracked),
                        ],
                      ),
                    ),
                    if ((f.compatibilityNotes ?? '').trim().isNotEmpty) ...[
                      const SectionHeader(title: 'Compatibility notes'),
                      AppCard(
                          child: Text(f.compatibilityNotes!.trim(),
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(height: 1.5))),
                    ],
                    if ((f.releaseNotes ?? '').trim().isNotEmpty) ...[
                      const SectionHeader(title: 'Release notes'),
                      AppCard(
                          child: Text(f.releaseNotes!.trim(),
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(height: 1.5))),
                    ],
                    const SectionHeader(title: 'Using this record'),
                    const Callout(
                      tone: 'warning',
                      icon: Icons.desktop_windows_rounded,
                      title: 'Flash only on a workstation with official tools',
                      text:
                          'Match the exact model and codename, verify the published checksum, back up customer data and follow the manufacturer\'s official instructions. Phone Master Pro does not download, flash or bypass locks.',
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => context.push(Routes.flashing),
                      icon: const Icon(Icons.menu_book_outlined, size: 18),
                      label: const Text('Open flashing center workflow'),
                    ),
                    if (auth.isAdmin) ...[
                      const SectionHeader(title: 'Administrator actions'),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => context
                                  .push(Routes.firmwareEditFor(id: f.id)),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Edit record'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                if (f.isDeleted) {
                                  await ref
                                      .read(catalogRepositoryProvider)
                                      .restoreFirmware(f.id);
                                  ref
                                      .read(refreshTickProvider.notifier)
                                      .state++;
                                  if (context.mounted) {
                                    showAppSnack(context,
                                        'Firmware record restored and queued for sync.');
                                  }
                                  return;
                                }
                                final ok = await showConfirmDialog(
                                  context,
                                  title: 'Archive this firmware record?',
                                  message:
                                      'It is removed from the catalog on this phone immediately and soft-deleted on the server at the next sync. Other devices hide it after they sync.',
                                  confirmLabel: 'Archive',
                                  destructive: true,
                                );
                                if (!ok) return;
                                await ref
                                    .read(catalogRepositoryProvider)
                                    .softDeleteFirmware(f.id);
                                ref.read(refreshTickProvider.notifier).state++;
                                if (context.mounted) {
                                  showAppSnack(context,
                                      'Firmware record archived and queued for sync.');
                                }
                              },
                              icon: Icon(
                                  f.isDeleted
                                      ? Icons.restore_rounded
                                      : Icons.delete_outline_rounded,
                                  size: 18),
                              label: Text(f.isDeleted
                                  ? 'Restore record'
                                  : 'Archive record'),
                            ),
                          ),
                        ],
                      ),
                    ],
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

/// Adds the firmware record to the local download tracker (a checklist of
/// files to fetch on the workstation) or opens the tracker if already listed.
/// The app never downloads the file itself.
class _TrackFirmwareButton extends ConsumerWidget {
  const _TrackFirmwareButton({required this.firmware, required this.tracked});

  final Firmware firmware;
  final List<DownloadRecord> tracked;

  Future<void> _track(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authControllerProvider);
    final userId = auth.effectiveUserId;
    final now = nowIso();
    final record = DownloadRecord(
      // Deterministic so the same firmware tracked from two devices converges
      // on one row instead of creating duplicates during sync.
      id: deterministicId('download', '$userId|firmware|${firmware.id}'),
      userId: userId,
      kind: 'firmware',
      entityId: firmware.id,
      title:
          '${firmware.brandName} ${firmware.modelName} (${firmware.codename}) firmware',
      sourceUrl: firmware.sourceUrl,
      status: 'queued',
      totalBytes: firmware.fileSizeBytes,
      checksum: firmware.checksum,
      checksumAlgorithm: firmware.checksumAlgorithm,
      createdAt: now,
      updatedAt: now,
    );
    try {
      final repo = ref.read(workshopRepositoryProvider);
      await repo.saveDownload(record);
      await repo.addAudit(
        userId,
        'download.track',
        entityType: 'download',
        entityId: record.id,
        details: {'firmware_id': firmware.id, 'title': record.title},
      );
      refreshData(ref);
      if (!context.mounted) return;
      showAppSnack(context,
          'Added to the download tracker. Fetch it from the official source on your workstation.');
      context.go(Routes.downloads);
    } catch (e) {
      if (context.mounted) {
        showAppSnack(context, 'Could not add to the download tracker: $e',
            error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = tracked.isEmpty ? null : tracked.first;
    if (latest != null) {
      return OutlinedButton.icon(
        onPressed: () => context.go(Routes.downloads),
        icon: Icon(downloadStatusIcon(latest.status), size: 18),
        label: Text('Download list: ${downloadStatusLabel(latest.status)}'),
      );
    }
    return FilledButton.tonalIcon(
      onPressed: () => _track(context, ref),
      icon: const Icon(Icons.playlist_add_rounded, size: 18),
      label: const Text('Track this firmware'),
    );
  }
}

// --------------------------------------------------------------------------- firmware editor (admin)

class FirmwareEditScreen extends ConsumerStatefulWidget {
  const FirmwareEditScreen({super.key, this.firmwareId});

  final String? firmwareId;

  @override
  ConsumerState<FirmwareEditScreen> createState() => _FirmwareEditScreenState();
}

class _FirmwareEditScreenState extends ConsumerState<FirmwareEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _codename = TextEditingController();
  final _region = TextEditingController();
  final _android = TextEditingController();
  final _build = TextEditingController();
  final _version = TextEditingController();
  final _sourceName = TextEditingController();
  final _sourceUrl = TextEditingController();
  final _fileSize = TextEditingController();
  final _checksum = TextEditingController();
  final _checksumAlgo = TextEditingController(text: 'SHA-256');
  final _compat = TextEditingController();
  final _release = TextEditingController();

  String _sourceType = 'official_page';
  String _verification = 'community_unverified';
  bool _verified = false;
  bool _loading = false;
  bool _saving = false;
  String? _loadError;
  Firmware? _existing;

  bool get _isEdit => widget.firmwareId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final f = await ref
        .read(catalogRepositoryProvider)
        .firmwareById(widget.firmwareId!);
    if (!mounted) return;
    if (f == null) {
      setState(() {
        _loading = false;
        _loadError = 'Firmware record not found.';
      });
      return;
    }
    _existing = f;
    _brand.text = f.brandName;
    _model.text = f.modelName;
    _codename.text = f.codename;
    _region.text = f.region ?? '';
    _android.text = f.androidVersion ?? '';
    _build.text = f.buildNumber ?? '';
    _version.text = f.firmwareVersion ?? '';
    _sourceName.text = f.sourceName ?? '';
    _sourceUrl.text = f.sourceUrl;
    _fileSize.text = f.fileSizeBytes?.toString() ?? '';
    _checksum.text = f.checksum ?? '';
    _checksumAlgo.text = f.checksumAlgorithm ?? 'SHA-256';
    _compat.text = f.compatibilityNotes ?? '';
    _release.text = f.releaseNotes ?? '';
    _sourceType = f.sourceType;
    _verification = f.verificationStatus;
    _verified = f.verified;
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [
      _brand,
      _model,
      _codename,
      _region,
      _android,
      _build,
      _version,
      _sourceName,
      _sourceUrl,
      _fileSize,
      _checksum,
      _checksumAlgo,
      _compat,
      _release
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _orNull(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_verified && _verification == 'community_unverified') {
      final ok = await showConfirmDialog(
        context,
        title: 'Mark as verified?',
        message:
            'Only mark a record verified when you have checked the official source page yourself (model, codename, version, checksum). Verified records are shown to technicians as trusted.',
        confirmLabel: 'Yes, I checked the source',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      final auth = ref.read(authControllerProvider);
      final now = nowIso();
      final previous = _existing;
      final checksum = _orNull(_checksum);
      final size = int.tryParse(_fileSize.text.trim());
      final firmware = Firmware(
        id: previous?.id ?? newId(),
        brandId: previous?.brandId,
        brandName: _brand.text.trim(),
        deviceId: previous?.deviceId,
        modelName: _model.text.trim(),
        codename: _codename.text.trim(),
        region: _orNull(_region),
        androidVersion: _orNull(_android),
        buildNumber: _orNull(_build),
        firmwareVersion: _orNull(_version),
        sourceType: _sourceType,
        sourceName: _orNull(_sourceName),
        sourceUrl: _sourceUrl.text.trim(),
        fileSizeBytes: size,
        checksum: checksum,
        checksumAlgorithm:
            checksum == null ? _orNull(_checksumAlgo) : _orNull(_checksumAlgo),
        compatibilityNotes: _orNull(_compat),
        releaseNotes: _orNull(_release),
        publishedAt: previous?.publishedAt,
        verificationStatus: _verified && _verification == 'community_unverified'
            ? 'checksum_verified'
            : _verification,
        verified: _verified,
        createdBy: previous?.createdBy ?? auth.userId,
        createdAt: previous?.createdAt ?? now,
        updatedAt: now,
        deletedAt: previous?.deletedAt,
        dirty: true,
      );
      await ref
          .read(catalogRepositoryProvider)
          .saveFirmware(firmware, queue: true);
      await ref.read(workshopRepositoryProvider).addAudit(
        auth.effectiveUserId,
        _isEdit ? 'firmware.update' : 'firmware.create',
        entityType: 'firmware',
        entityId: firmware.id,
        details: {
          'model': '${firmware.brandName} ${firmware.modelName}',
          'codename': firmware.codename
        },
      );
      refreshData(ref);
      if (!mounted) return;
      showAppSnack(
          context, 'Firmware record saved locally and queued for sync.');
      context.pop();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnack(context, 'Could not save the firmware record: $e',
            error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Firmware editor')),
        body: EmptyState(
          icon: Icons.admin_panel_settings_outlined,
          title: 'Administrator access required',
          message: auth.isGuest
              ? 'Firmware records are shared catalog data. Sign in with an account created by the project administrator to add or edit them; row-level security on the server enforces the same rule.'
              : 'Firmware records are shared catalog data. Admin access is verified against the database (public.user_roles), and row-level security on the server enforces the same rule for every change. If your role was just granted, check again.',
          actionLabel: auth.isOnline ? 'Re-check access' : null,
          onAction: auth.isOnline
              ? () => ref.read(authControllerProvider.notifier).refreshProfile()
              : null,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
          title:
              Text(_isEdit ? 'Edit firmware record' : 'New firmware record')),
      body: _loading
          ? const LoadingView()
          : _loadError != null
              ? ErrorView(message: _loadError!, onRetry: _load)
              : ListView(
                  children: [
                    PageBody(
                      maxWidth: 820,
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Callout(
                              tone: 'warning',
                              icon: Icons.verified_user_outlined,
                              title: 'Admin catalog editing',
                              text:
                                  'Only publish firmware information you have confirmed on the manufacturer\'s official page for this exact model and codename. Never invent checksums, file sizes or download links. Leave unknown fields blank.',
                            ),
                            const SectionHeader(title: 'Device identity'),
                            AppCard(
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _brand,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          decoration: const InputDecoration(
                                              labelText: 'Brand *'),
                                          validator: (v) =>
                                              Validators.required(v, 'Brand'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _codename,
                                          decoration: const InputDecoration(
                                              labelText: 'Codename *',
                                              hintText: 'e.g. oriole'),
                                          validator: (v) => Validators.required(
                                              v, 'Codename'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _model,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: const InputDecoration(
                                        labelText: 'Model name *',
                                        hintText: 'e.g. Pixel 6'),
                                    validator: (v) =>
                                        Validators.required(v, 'Model name'),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _android,
                                          decoration: const InputDecoration(
                                              labelText: 'Android version',
                                              hintText: 'e.g. 14'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _version,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'Firmware version / package'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _region,
                                    decoration: const InputDecoration(
                                        labelText: 'Region / variant'),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _build,
                                    decoration: const InputDecoration(
                                        labelText: 'Build number',
                                        hintText:
                                            'Exact build or "varies by release"'),
                                  ),
                                ],
                              ),
                            ),
                            const SectionHeader(title: 'Official source'),
                            AppCard(
                              child: Column(
                                children: [
                                  DropdownButtonFormField<String>(
                                    value: _sourceType,
                                    decoration: const InputDecoration(
                                        labelText: 'Source type'),
                                    items: const [
                                      DropdownMenuItem(
                                          value: 'official_page',
                                          child: Text('Official web page')),
                                      DropdownMenuItem(
                                          value: 'direct_file',
                                          child: Text(
                                              'Direct file link (official CDN)')),
                                      DropdownMenuItem(
                                          value: 'official_tool',
                                          child: Text('Official flash tool')),
                                      DropdownMenuItem(
                                          value: 'official_support',
                                          child: Text('Official support page')),
                                    ],
                                    onChanged: (v) => setState(
                                        () => _sourceType = v ?? _sourceType),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _sourceName,
                                    decoration: const InputDecoration(
                                        labelText: 'Source name',
                                        hintText:
                                            'e.g. Google Pixel Factory Images'),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _sourceUrl,
                                    keyboardType: TextInputType.url,
                                    autocorrect: false,
                                    decoration: const InputDecoration(
                                        labelText: 'Source URL *',
                                        hintText: 'https://...'),
                                    validator: (v) =>
                                        Validators.httpsUrl(v, required: true),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _checksum,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'Checksum (if published)',
                                              hintText:
                                                  'Leave blank if not published'),
                                          validator: (v) => Validators.checksum(
                                              v, _checksumAlgo.text),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _checksumAlgo,
                                          decoration: const InputDecoration(
                                              labelText: 'Algorithm',
                                              hintText: 'SHA-256'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _fileSize,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'File size in bytes (if published)'),
                                    validator: (v) {
                                      final t = (v ?? '').trim();
                                      if (t.isEmpty) return null;
                                      final n = int.tryParse(t);
                                      if (n == null || n <= 0) {
                                        return 'Enter a positive whole number of bytes, or leave blank.';
                                      }
                                      return null;
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SectionHeader(title: 'Trust & notes'),
                            AppCard(
                              child: Column(
                                children: [
                                  DropdownButtonFormField<String>(
                                    value: _verification,
                                    decoration: const InputDecoration(
                                        labelText: 'Verification status'),
                                    items: const [
                                      DropdownMenuItem(
                                          value: 'community_unverified',
                                          child:
                                              Text('Community / unverified')),
                                      DropdownMenuItem(
                                          value: 'checksum_verified',
                                          child: Text(
                                              'Checksum verified against source')),
                                      DropdownMenuItem(
                                          value: 'official_source',
                                          child:
                                              Text('Official source checked')),
                                    ],
                                    onChanged: (v) => setState(() =>
                                        _verification = v ?? _verification),
                                  ),
                                  const SizedBox(height: 4),
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text(
                                        'Show as verified to technicians'),
                                    subtitle: const Text(
                                        'Only enable after checking the official source yourself.'),
                                    value: _verified,
                                    onChanged: (v) =>
                                        setState(() => _verified = v),
                                  ),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: _compat,
                                    minLines: 2,
                                    maxLines: 4,
                                    decoration: const InputDecoration(
                                        labelText: 'Compatibility notes',
                                        hintText:
                                            'Which exact model/variant this applies to, warnings...'),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _release,
                                    minLines: 2,
                                    maxLines: 4,
                                    decoration: const InputDecoration(
                                        labelText: 'Release notes',
                                        hintText:
                                            'What the official source says about this package'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Callout(
                              tone: 'info',
                              icon: Icons.sync_rounded,
                              text: auth.isOnline
                                  ? 'Saved locally first, then pushed to Supabase as this admin account when you are online (automatic sync or Sync center).'
                                  : 'You are not signed in with an admin account, so this record can be saved locally but cannot be pushed until you sign in as an administrator.',
                            ),
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: _saving ? null : _save,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.save_outlined),
                              label: Text(_saving
                                  ? 'Saving...'
                                  : (_isEdit
                                      ? 'Save firmware record'
                                      : 'Create firmware record')),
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
