import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../data/models/catalog_models.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

/// Devices tab: phone models, processors (Processor Center) and the diagnostic library.
class DeviceHubScreen extends StatelessWidget {
  const DeviceHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Devices & diagnostics'),
          actions: const [
            Padding(
                padding: EdgeInsets.only(right: 8), child: SyncStatusChip()),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.smartphone_rounded), text: 'Phones'),
              Tab(icon: Icon(Icons.memory_rounded), text: 'Processors'),
              Tab(icon: Icon(Icons.troubleshoot_rounded), text: 'Recovery'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _PhonesTab(),
            ProcessorCenterView(),
            _RecoveryTab(),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------- phones

class _PhonesTab extends ConsumerStatefulWidget {
  const _PhonesTab();

  @override
  ConsumerState<_PhonesTab> createState() => _PhonesTabState();
}

class _PhonesTabState extends ConsumerState<_PhonesTab>
    with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  String _query = '';
  String _brand = 'All';

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final devices = ref.watch(devicesProvider);
    final processors =
        ref.watch(processorsProvider).valueOrNull ?? const <Processor>[];
    final links = ref.watch(deviceProcessorsProvider).valueOrNull ??
        const <DeviceProcessor>[];
    final processorById = {for (final p in processors) p.id: p};
    final favoriteKeys =
        ref.watch(favoriteKeysProvider).valueOrNull ?? const <String>{};
    final theme = Theme.of(context);

    return AsyncView(
      value: devices,
      onRetry: () => ref.invalidate(devicesProvider),
      builder: (all) {
        final brands = <String>{
          for (final d in all)
            if ((d.brandName ?? '').isNotEmpty) d.brandName!
        }.toList()
          ..sort();
        final q = _query.trim().toLowerCase();
        final filtered = all.where((d) {
          if (_brand != 'All' && d.brandName != _brand) return false;
          if (q.isEmpty) return true;
          final procs = links
              .where((l) => l.deviceId == d.id)
              .map((l) => processorById[l.processorId]?.marketingName ?? '')
              .join(' ');
          return d.modelName.toLowerCase().contains(q) ||
              (d.codename ?? '').toLowerCase().contains(q) ||
              d.modelNumbers.any((n) => n.toLowerCase().contains(q)) ||
              (d.brandName ?? '').toLowerCase().contains(q) ||
              procs.toLowerCase().contains(q);
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SearchInput(
                      controller: _search,
                      hint: 'Search model, codename, model number...',
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    const SizedBox(height: 10),
                    FilterStrip(
                        options: ['All', ...brands],
                        selected: _brand,
                        onSelected: (v) => setState(() => _brand = v)),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                          '${filtered.length} of ${all.length} phone models',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ),
                    if (filtered.isEmpty)
                      const EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No phones match',
                        message:
                            'Try a different model name, codename or clear the brand filter. The catalog is bundled with the app and updated by sync.',
                      )
                    else
                      ResponsiveWrap(
                        minItemWidth: 340,
                        children: [
                          for (final d in filtered)
                            AppCard(
                              onTap: () =>
                                  context.push(Routes.deviceDetail(d.id)),
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  IconBadge(
                                      icon: Icons.smartphone_rounded,
                                      color: toneColor(context,
                                          d.verified ? 'info' : 'neutral')),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                  '${d.brandName ?? ''} ${d.modelName}'
                                                      .trim(),
                                                  style: theme
                                                      .textTheme.titleSmall
                                                      ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w800)),
                                            ),
                                            if (favoriteKeys
                                                .contains('device|${d.id}'))
                                              Icon(Icons.bookmark_rounded,
                                                  size: 16,
                                                  color: theme
                                                      .colorScheme.secondary),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          [
                                            if ((d.codename ?? '').isNotEmpty)
                                              'codename ${d.codename}',
                                            if (d.modelNumbers.isNotEmpty)
                                              d.modelNumbers.join(', '),
                                          ].join(' - '),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant),
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            for (final l in links.where(
                                                (l) => l.deviceId == d.id))
                                              Pill(
                                                processorById[l.processorId]
                                                        ?.marketingName ??
                                                    'Processor',
                                                tone: l.isPrimary
                                                    ? 'primary'
                                                    : 'neutral',
                                                icon: Icons.memory_rounded,
                                              ),
                                            if (d.releaseYear != null)
                                              Pill('${d.releaseYear}',
                                                  tone: 'neutral'),
                                            if (d.verified)
                                              const Pill('Verified',
                                                  tone: 'verified',
                                                  icon: Icons.verified_rounded),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right_rounded),
                                ],
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// --------------------------------------------------------------------------- processors (Processor Center)

class ProcessorCenterView extends ConsumerStatefulWidget {
  const ProcessorCenterView({super.key});

  @override
  ConsumerState<ProcessorCenterView> createState() =>
      _ProcessorCenterViewState();
}

class _ProcessorCenterViewState extends ConsumerState<ProcessorCenterView>
    with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  String _query = '';
  String _group = 'All';

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final processors = ref.watch(processorsProvider);
    final favoriteKeys =
        ref.watch(favoriteKeysProvider).valueOrNull ?? const <String>{};
    final theme = Theme.of(context);
    return AsyncView(
      value: processors,
      onRetry: () => ref.invalidate(processorsProvider),
      builder: (all) {
        final groups = <String>[];
        for (final p in all) {
          if (!groups.contains(p.vendorGroup)) groups.add(p.vendorGroup);
        }
        final q = _query.trim().toLowerCase();
        final filtered = all.where((p) {
          if (_group != 'All' && p.vendorGroup != _group) return false;
          if (q.isEmpty) return true;
          return p.marketingName.toLowerCase().contains(q) ||
              (p.modelNumber ?? '').toLowerCase().contains(q) ||
              (p.family ?? '').toLowerCase().contains(q) ||
              p.vendorGroup.toLowerCase().contains(q);
        }).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SearchInput(
                      controller: _search,
                      hint: 'Search processor, model number, family...',
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    const SizedBox(height: 10),
                    FilterStrip(
                        options: ['All', ...groups],
                        selected: _group,
                        onSelected: (v) => setState(() => _group = v)),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                          '${filtered.length} of ${all.length} processors',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ),
                    if (filtered.isEmpty)
                      const EmptyState(
                        icon: Icons.memory_rounded,
                        title: 'No processors match',
                        message:
                            'Try another name or model number such as SM8550 or Dimensity.',
                      )
                    else
                      ResponsiveWrap(
                        minItemWidth: 340,
                        children: [
                          for (final p in filtered)
                            AppCard(
                              onTap: () =>
                                  context.push(Routes.processorDetail(p.id)),
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      IconBadge(
                                          icon: Icons.memory_rounded,
                                          color: toneColor(context, 'primary')),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(p.marketingName,
                                                style: theme
                                                    .textTheme.titleSmall
                                                    ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w800)),
                                            const SizedBox(height: 2),
                                            Text(
                                              [
                                                p.vendorGroup,
                                                if ((p.modelNumber ?? '')
                                                    .isNotEmpty)
                                                  p.modelNumber!
                                              ].join(' - '),
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                      color: theme.colorScheme
                                                          .onSurfaceVariant),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (favoriteKeys
                                          .contains('processor|${p.id}'))
                                        Icon(Icons.bookmark_rounded,
                                            size: 16,
                                            color: theme.colorScheme.secondary),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      if ((p.processNm ?? '').isNotEmpty)
                                        Pill(p.processNm!, tone: 'info'),
                                      if (p.releaseYear != null)
                                        Pill('${p.releaseYear}',
                                            tone: 'neutral'),
                                      if ((p.family ?? '').isNotEmpty)
                                        Pill(p.family!, tone: 'neutral'),
                                      Pill('${p.usbModes.length} USB mode(s)',
                                          tone: 'neutral',
                                          icon: Icons.usb_rounded),
                                    ],
                                  ),
                                  if ((p.summary ?? '').trim().isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Text(p.summary!.trim(),
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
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
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// --------------------------------------------------------------------------- recovery assistant library

class _RecoveryTab extends ConsumerStatefulWidget {
  const _RecoveryTab();

  @override
  ConsumerState<_RecoveryTab> createState() => _RecoveryTabState();
}

class _RecoveryTabState extends ConsumerState<_RecoveryTab>
    with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  String _query = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final procedures = ref.watch(diagnosticProceduresProvider);
    final categories = ref.watch(diagnosticCategoriesProvider).valueOrNull ??
        const <DiagnosticCategory>[];
    final theme = Theme.of(context);
    return AsyncView(
      value: procedures,
      onRetry: () {
        ref.invalidate(diagnosticProceduresProvider);
        ref.invalidate(diagnosticCategoriesProvider);
      },
      builder: (all) {
        final q = _query.trim().toLowerCase();
        final filtered = all.where((p) {
          if (q.isEmpty) return true;
          return p.title.toLowerCase().contains(q) ||
              (p.summary ?? '').toLowerCase().contains(q) ||
              p.possibleCauses.any((c) => c.toLowerCase().contains(q));
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppCard(
                      onTap: () => context.push(Routes.connectedDevices),
                      child: Row(
                        children: [
                          IconBadge(
                              icon: Icons.usb_rounded,
                              color: toneColor(context, 'success')),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Phone plugged in?',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w800)),
                                const SizedBox(height: 2),
                                Text(
                                    'Inspect USB modes and probe your own phone with ADB to read model, build and SoC hints.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                        height: 1.4)),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SearchInput(
                      controller: _search,
                      hint: 'Search symptoms, e.g. bootloop, charging, EDL...',
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      const EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No diagnostic matches',
                        message:
                            'Try a symptom such as dead, charging, bootloop, black screen, USB or storage.',
                      ),
                    for (final c in categories)
                      if (filtered.any((p) => p.categoryId == c.id)) ...[
                        SectionHeader(
                          title: c.name,
                          subtitle: c.description,
                          padding: const EdgeInsets.only(top: 14, bottom: 8),
                        ),
                        ResponsiveWrap(
                          minItemWidth: 340,
                          children: [
                            for (final p
                                in filtered.where((p) => p.categoryId == c.id))
                              AppCard(
                                onTap: () =>
                                    context.push(Routes.recovery(p.slug)),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        IconBadge(
                                            icon: _iconFor(c.icon),
                                            color: toneColor(context, 'info'),
                                            size: 38),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(p.title,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w800)),
                                        ),
                                      ],
                                    ),
                                    if ((p.summary ?? '')
                                        .trim()
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(p.summary!.trim(),
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                  height: 1.45,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant)),
                                    ],
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Pill(
                                            '${p.difficulty.isEmpty ? 'standard' : p.difficulty} difficulty',
                                            tone: difficultyTone(p.difficulty)),
                                        Pill(
                                            '${p.decisionTree.nodes.length} steps',
                                            tone: 'neutral',
                                            icon: Icons.account_tree_outlined),
                                        const Pill('Start',
                                            tone: 'primary',
                                            icon: Icons.play_arrow_rounded),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

IconData _iconFor(String? name) {
  switch (name) {
    case 'power':
      return Icons.power_rounded;
    case 'battery_charging_full':
      return Icons.battery_charging_full_rounded;
    case 'smartphone':
      return Icons.smartphone_rounded;
    case 'developer_board':
      return Icons.developer_board_rounded;
    case 'sd_storage':
      return Icons.sd_storage_rounded;
    case 'restart_alt':
      return Icons.restart_alt_rounded;
    case 'system_update':
      return Icons.system_update_alt_rounded;
    case 'signal_cellular_alt':
      return Icons.signal_cellular_alt_rounded;
    case 'usb':
      return Icons.usb_rounded;
    case 'memory':
      return Icons.memory_rounded;
    default:
      return Icons.build_circle_outlined;
  }
}
