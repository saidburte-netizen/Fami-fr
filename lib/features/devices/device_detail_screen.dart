import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

class DeviceDetailScreen extends ConsumerWidget {
  const DeviceDetailScreen({super.key, required this.deviceId});

  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(deviceByIdProvider(deviceId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Phone model'),
        actions: [FavoriteButton(entityType: 'device', entityId: deviceId)],
      ),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(deviceByIdProvider(deviceId)),
        builder: (d) {
          if (d == null) {
            return const EmptyState(
              icon: Icons.smartphone_rounded,
              title: 'Phone model not found',
              message:
                  'This model is not in the local catalog. Sync with your Supabase project to refresh the catalog.',
            );
          }
          final theme = Theme.of(context);
          final processors =
              ref.watch(processorsForDeviceProvider(d.id)).valueOrNull ??
                  const [];
          final firmware =
              ref.watch(firmwareListProvider).valueOrNull ?? const [];
          final guides = ref.watch(guidesProvider).valueOrNull ?? const [];
          final brands = ref.watch(brandsProvider).valueOrNull ?? const [];
          final tools = ref.watch(toolsProvider).valueOrNull ?? const [];
          final compat =
              ref.watch(toolCompatibilityProvider).valueOrNull ?? const [];

          final brand = brands.where((b) => b.id == d.brandId).toList();
          final brandSite = brand.isEmpty ? null : brand.first.website;
          final modelLower = d.modelName.toLowerCase();
          final codenameLower = (d.codename ?? '').toLowerCase();
          final fw = firmware.where((f) {
            if (f.deviceId != null && f.deviceId == d.id) return true;
            if (codenameLower.isNotEmpty &&
                f.codename.toLowerCase() == codenameLower) return true;
            return false;
          }).toList();
          final specificGuides = guides.where((g) {
            final m = g.modelName.toLowerCase();
            final t = g.title.toLowerCase();
            return m.contains(modelLower) ||
                t.contains(modelLower) ||
                (codenameLower.isNotEmpty &&
                    (m.contains(codenameLower) || t.contains(codenameLower)));
          }).toList();
          final genericGuides = guides
              .where((g) => g.brandName.toLowerCase() == 'all brands')
              .take(3)
              .toList();
          final processorIds = processors.map((p) => p.id).toSet();
          final toolIds = compat
              .where((c) => processorIds.contains(c.processorId))
              .map((c) => c.toolId)
              .toSet();
          final compatibleTools =
              tools.where((t) => toolIds.contains(t.id)).toList();

          return ListView(
            children: [
              PageBody(
                maxWidth: 960,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const IconBadge(
                                  icon: Icons.smartphone_rounded, size: 50),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        '${d.brandName ?? ''} ${d.modelName}'
                                            .trim(),
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.3)),
                                    const SizedBox(height: 3),
                                    Text(
                                      [
                                        if ((d.codename ?? '').isNotEmpty)
                                          'codename ${d.codename}',
                                        if (d.releaseYear != null)
                                          'released ${d.releaseYear}',
                                        if ((d.launchOs ?? '').isNotEmpty)
                                          'launched with ${d.launchOs}'
                                      ].join(' - '),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant),
                                    ),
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
                              if (d.verified)
                                const Pill('Verified catalog entry',
                                    tone: 'verified',
                                    icon: Icons.verified_rounded)
                              else
                                const Pill(
                                    'Community entry - verify before use',
                                    tone: 'unverified'),
                              for (final n in d.modelNumbers)
                                Pill(n,
                                    tone: 'neutral', icon: Icons.tag_rounded),
                            ],
                          ),
                          if ((d.notes ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(d.notes!.trim(),
                                style: theme.textTheme.bodySmall?.copyWith(
                                    height: 1.5,
                                    color: theme.colorScheme.onSurfaceVariant)),
                          ],
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () => context.push(Routes.jobEditFor(
                                device: '${d.brandName ?? ''} ${d.modelName}'
                                    .trim(),
                                brand: d.brandName,
                                model: d.modelName)),
                            icon: const Icon(Icons.assignment_add),
                            label:
                                const Text('Create repair job for this phone'),
                          ),
                          if ((brandSite ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            ExternalLinkButton(
                                url: brandSite, label: 'Brand website'),
                          ],
                        ],
                      ),
                    ),
                    const SectionHeader(title: 'Processors used in this model'),
                    if (processors.isEmpty)
                      const AppCard(
                          child: Text(
                              'No processor link is recorded for this model yet.'))
                    else
                      for (var i = 0; i < processors.length; i++) ...[
                        AppCard(
                          onTap: () => context
                              .push(Routes.processorDetail(processors[i].id)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              IconBadge(
                                  icon: Icons.memory_rounded,
                                  color: toneColor(
                                      context, i == 0 ? 'primary' : 'neutral'),
                                  size: 38),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(processors[i].marketingName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    Text(
                                      [
                                        processors[i].vendorGroup,
                                        processors[i].modelNumber ?? '',
                                        if (i == 0) 'primary'
                                      ].where((s) => s.isNotEmpty).join(' - '),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    const SectionHeader(
                        title: 'Firmware records for this model',
                        subtitle:
                            'Reference records only - flashing is done on a workstation with official tools'),
                    if (fw.isEmpty)
                      Callout(
                        tone: 'info',
                        icon: Icons.system_update_alt_rounded,
                        title: 'No firmware record in the catalog yet',
                        text:
                            'Phone Master Pro only lists firmware from official manufacturer sources. Open the firmware center for brand sources, or ask an administrator to add a record.',
                      )
                    else
                      for (final f in fw) ...[
                        AppCard(
                          onTap: () =>
                              context.push(Routes.firmwareDetail(f.id)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              IconBadge(
                                  icon: Icons.system_update_alt_rounded,
                                  color: toneColor(context, 'warning'),
                                  size: 38),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${f.brandName} ${f.modelName}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    Text(
                                      [
                                        if ((f.androidVersion ?? '').isNotEmpty)
                                          'Android ${f.androidVersion}',
                                        if ((f.firmwareVersion ?? '')
                                            .isNotEmpty)
                                          f.firmwareVersion!,
                                        if ((f.sourceName ?? '').isNotEmpty)
                                          f.sourceName!
                                      ].join(' - '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              Pill(
                                  f.verified ? 'Official source' : 'Unverified',
                                  tone: f.verified ? 'verified' : 'unverified'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    const SectionHeader(title: 'Repair guides'),
                    if (specificGuides.isNotEmpty)
                      for (final g in specificGuides) ...[
                        AppCard(
                          onTap: () => context.push(Routes.guideDetail(g.slug)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              const IconBadge(
                                  icon: Icons.menu_book_rounded, size: 36),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text(g.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700))),
                              Pill(
                                  g.difficulty.isEmpty
                                      ? 'standard'
                                      : g.difficulty,
                                  tone: difficultyTone(g.difficulty)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ]
                    else
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                'No model-specific guide yet. These general guides apply to most Android phones:',
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    height: 1.4)),
                            const SizedBox(height: 6),
                            for (final g in genericGuides)
                              InkWell(
                                onTap: () =>
                                    context.push(Routes.guideDetail(g.slug)),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.article_outlined,
                                          size: 18),
                                      const SizedBox(width: 8),
                                      Expanded(
                                          child: Text(g.title,
                                              style: const TextStyle(
                                                  fontWeight:
                                                      FontWeight.w600))),
                                      const Icon(Icons.chevron_right_rounded,
                                          size: 18),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (compatibleTools.isNotEmpty) ...[
                      const SectionHeader(
                          title: 'Servicing tools for this phone\'s platform',
                          subtitle:
                              'Official links and compatibility notes only'),
                      for (final t in compatibleTools) ...[
                        AppCard(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              const IconBadge(
                                  icon: Icons.handyman_outlined, size: 36),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(t.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    if ((t.description ?? '').trim().isNotEmpty)
                                      Text(t.description!.trim(),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant)),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Open official page',
                                onPressed: () async {
                                  final err =
                                      await launchExternalUrl(t.officialUrl);
                                  if (err != null && context.mounted) {
                                    showAppSnack(context, err, error: true);
                                  }
                                },
                                icon: const Icon(Icons.open_in_new_rounded),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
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
