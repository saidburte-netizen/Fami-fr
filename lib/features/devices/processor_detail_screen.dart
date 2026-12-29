import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

class ProcessorDetailScreen extends ConsumerWidget {
  const ProcessorDetailScreen({super.key, required this.processorId});

  final String processorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(processorByIdProvider(processorId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Processor'),
        actions: [
          FavoriteButton(entityType: 'processor', entityId: processorId)
        ],
      ),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(processorByIdProvider(processorId)),
        builder: (p) {
          if (p == null) {
            return const EmptyState(
              icon: Icons.memory_rounded,
              title: 'Processor not found',
              message:
                  'This processor is not in the local catalog. Sync with your Supabase project to refresh the catalog.',
            );
          }
          final theme = Theme.of(context);
          final devices =
              ref.watch(devicesForProcessorProvider(p.id)).valueOrNull ??
                  const [];
          final tools = ref.watch(toolsProvider).valueOrNull ?? const [];
          final compat =
              ref.watch(toolCompatibilityProvider).valueOrNull ?? const [];
          final guides = ref.watch(guidesProvider).valueOrNull ?? const [];
          final processorTools =
              compat.where((c) => c.processorId == p.id).toList();
          final toolById = {for (final t in tools) t.id: t};

          final tokens = <String>{
            ...p.marketingName
                .toLowerCase()
                .split(RegExp(r'[\s-]+'))
                .where((t) => t.length >= 4 && t != 'gen'),
            if ((p.family ?? '').toLowerCase().contains('snapdragon'))
              'snapdragon',
            if ((p.family ?? '').toLowerCase().contains('dimensity'))
              'dimensity',
            if ((p.family ?? '').toLowerCase().contains('exynos')) 'exynos',
            if ((p.family ?? '').toLowerCase().contains('tensor')) 'tensor',
            if ((p.family ?? '').toLowerCase().contains('helio')) 'helio',
          };
          final relatedGuides = guides
              .where((g) {
                final hay =
                    '${g.title} ${g.processor} ${g.tags.join(' ')} ${g.overview ?? ''}'
                        .toLowerCase();
                return tokens.any((t) => hay.contains(t));
              })
              .take(4)
              .toList();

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
                                  icon: Icons.memory_rounded, size: 50),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(p.marketingName,
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.3)),
                                    const SizedBox(height: 3),
                                    Text(
                                      [
                                        p.vendorGroup,
                                        p.vendor,
                                        if ((p.modelNumber ?? '').isNotEmpty)
                                          p.modelNumber!
                                      ]
                                          .whereType<String>()
                                          .where((s) => s.isNotEmpty)
                                          .join(' - '),
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if ((p.processNm ?? '').isNotEmpty)
                                Pill('${p.processNm} process', tone: 'info'),
                              if (p.releaseYear != null)
                                Pill('Released ${p.releaseYear}',
                                    tone: 'neutral'),
                              if ((p.family ?? '').isNotEmpty)
                                Pill(p.family!, tone: 'neutral'),
                              if ((p.gpu ?? '').isNotEmpty)
                                Pill(p.gpu!,
                                    tone: 'neutral',
                                    icon: Icons.videocam_outlined),
                            ],
                          ),
                          if ((p.summary ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(p.summary!.trim(),
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(height: 1.5)),
                          ],
                          if ((p.architecture ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            InfoRow(
                                label: 'CPU architecture',
                                value: p.architecture!.trim()),
                          ],
                          if ((p.docsUrl ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            ExternalLinkButton(
                                url: p.docsUrl, label: 'Official product page'),
                          ],
                        ],
                      ),
                    ),
                    if ((p.identificationProcedure ?? '')
                        .trim()
                        .isNotEmpty) ...[
                      const SectionHeader(
                          title: 'How to identify this platform',
                          subtitle:
                              'Confirm the SoC before choosing firmware or tools'),
                      AppCard(
                          child: Text(p.identificationProcedure!.trim(),
                              style: const TextStyle(height: 1.5))),
                    ],
                    if (p.usbModes.isNotEmpty) ...[
                      const SectionHeader(
                          title: 'USB & connection modes',
                          subtitle: 'What this platform can expose over USB'),
                      AppCard(
                        child: BulletList(
                            items: p.usbModes,
                            icon: Icons.usb_rounded,
                            color: toneColor(context, 'info')),
                      ),
                    ],
                    if (p.knownErrors.isNotEmpty) ...[
                      const SectionHeader(
                          title: 'Known errors and what they mean'),
                      for (final e in p.knownErrors) ...[
                        AppCard(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.report_problem_outlined,
                                  color: toneColor(context, 'warning'),
                                  size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text((e['title'] ?? 'Error').toString(),
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800)),
                                    if ((e['description'] ?? '')
                                        .toString()
                                        .trim()
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(e['description'].toString(),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                  height: 1.45,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant)),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                    if ((p.compatibilityWarnings ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Callout(
                        tone: 'warning',
                        icon: Icons.warning_amber_rounded,
                        title: 'Compatibility & safety warnings',
                        text: p.compatibilityWarnings!.trim(),
                      ),
                    ],
                    if ((p.diagnosticProcedure ?? '').trim().isNotEmpty) ...[
                      const SectionHeader(title: 'Diagnostic approach'),
                      AppCard(
                          child: Text(p.diagnosticProcedure!.trim(),
                              style: const TextStyle(height: 1.5))),
                    ],
                    if ((p.recoveryProcedure ?? '').trim().isNotEmpty) ...[
                      const SectionHeader(title: 'Recovery notes'),
                      AppCard(
                          child: Text(p.recoveryProcedure!.trim(),
                              style: const TextStyle(height: 1.5))),
                    ],
                    if (processorTools.isNotEmpty) ...[
                      const SectionHeader(
                          title: 'Servicing tools for this platform',
                          subtitle:
                              'Compatibility notes only - Phone Master Pro does not bundle or run these tools'),
                      for (final c in processorTools) ...[
                        Builder(builder: (context) {
                          final t = toolById[c.toolId];
                          if (t == null) return const SizedBox.shrink();
                          return AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                        child: Text(t.name,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w800))),
                                    if (t.authorizedChannelsOnly)
                                      const Pill('Authorized channels',
                                          tone: 'warning'),
                                  ],
                                ),
                                if ((t.vendor ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                      [t.vendor, t.category]
                                          .whereType<String>()
                                          .join(' - '),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)),
                                ],
                                if ((c.notes ?? '').trim().isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(c.notes!.trim(),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(height: 1.45)),
                                ],
                                const SizedBox(height: 10),
                                ExternalLinkButton(
                                    url: t.officialUrl,
                                    label: 'Official tool page',
                                    icon: Icons.open_in_new_rounded),
                              ],
                            ),
                          );
                        }),
                        const SizedBox(height: 8),
                      ],
                    ],
                    if (devices.isNotEmpty) ...[
                      const SectionHeader(title: 'Phones using this processor'),
                      for (final d in devices) ...[
                        AppCard(
                          onTap: () => context.push(Routes.deviceDetail(d.id)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              const IconBadge(
                                  icon: Icons.smartphone_rounded, size: 36),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        '${d.brandName ?? ''} ${d.modelName}'
                                            .trim(),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    Text(
                                      [
                                        if ((d.codename ?? '').isNotEmpty)
                                          d.codename!,
                                        if (d.modelNumbers.isNotEmpty)
                                          d.modelNumbers.first
                                      ].join(' - '),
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
                    ],
                    if (relatedGuides.isNotEmpty) ...[
                      const SectionHeader(title: 'Related repair guides'),
                      for (final g in relatedGuides) ...[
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
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700))),
                              const Icon(Icons.chevron_right_rounded),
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
