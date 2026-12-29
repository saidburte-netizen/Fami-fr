import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../data/local/catalog_repository.dart';
import '../../state/core_providers.dart';
import '../../state/data_providers.dart';
import '../../state/sync_controller.dart';
import '../../widgets/common.dart';

/// Library tab: offline knowledge base, firmware records, workstation workflows, drivers and fault codes.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  String _query = '';
  List<SearchHit>? _hits;
  bool _searching = false;
  int _searchToken = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String value) async {
    setState(() => _query = value);
    final q = value.trim();
    if (q.length < 2) {
      setState(() {
        _hits = null;
        _searching = false;
      });
      return;
    }
    final token = ++_searchToken;
    setState(() => _searching = true);
    try {
      final hits = await ref.read(catalogRepositoryProvider).search(q);
      if (!mounted || token != _searchToken) return;
      setState(() {
        _hits = hits;
        _searching = false;
      });
    } catch (_) {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _hits = const [];
        _searching = false;
      });
    }
  }

  void _openHit(SearchHit hit) {
    switch (hit.type) {
      case 'processor':
        context.push(Routes.processorDetail(hit.id));
        break;
      case 'device':
        context.push(Routes.deviceDetail(hit.id));
        break;
      case 'firmware':
        context.push(Routes.firmwareDetail(hit.id));
        break;
      case 'guide':
        context.push(Routes.guideDetail(hit.id));
        break;
      case 'diagnostic':
        context.push(Routes.recovery(hit.id));
        break;
      case 'fault':
        context.push(Routes.faultCodes);
        break;
    }
  }

  IconData _hitIcon(String type) {
    switch (type) {
      case 'processor':
        return Icons.memory_rounded;
      case 'device':
        return Icons.smartphone_rounded;
      case 'firmware':
        return Icons.system_update_alt_rounded;
      case 'guide':
        return Icons.menu_book_rounded;
      case 'diagnostic':
        return Icons.troubleshoot_rounded;
      case 'fault':
        return Icons.report_problem_outlined;
      default:
        return Icons.search_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final counts = ref.watch(catalogCountsProvider).valueOrNull;
    final sync = ref.watch(syncStatusProvider);
    final favorites = ref.watch(resolvedFavoritesProvider).valueOrNull ??
        const <ResolvedFavorite>[];
    final theme = Theme.of(context);

    final sections = <_LibrarySection>[
      _LibrarySection(
          'Repair guides',
          'Step-by-step procedures with warnings and tools',
          Icons.menu_book_rounded,
          'primary',
          counts == null
              ? null
              : '${counts.guides} guides - ${counts.procedures} diagnostics',
          () => context.push(Routes.knowledge)),
      _LibrarySection(
          'Firmware center',
          'Official-source firmware records, checksums and notes',
          Icons.system_update_alt_rounded,
          'info',
          counts == null ? null : '${counts.firmware} firmware records',
          () => context.push(Routes.firmware)),
      _LibrarySection(
          'Flashing center',
          'How flashing works on a workstation - never from this phone',
          Icons.desktop_windows_rounded,
          'warning',
          'Rules, firmware picker & workflow',
          () => context.push(Routes.flashing)),
      _LibrarySection(
          'Unlocking center',
          'Official carrier, bootloader and account-owner routes',
          Icons.lock_open_rounded,
          'success',
          counts == null ? null : '${counts.unlocking} official workflows',
          () => context.push(Routes.unlocking)),
      _LibrarySection(
          'Driver library',
          'USB, ADB, fastboot and vendor drivers with official links',
          Icons.usb_rounded,
          'info',
          counts == null ? null : '${counts.drivers} drivers & tools',
          () => context.push(Routes.drivers)),
      _LibrarySection(
          'Fault codes',
          'Error codes and their real-world causes',
          Icons.report_problem_outlined,
          'error',
          counts == null ? null : '${counts.faultCodes} documented codes',
          () => context.push(Routes.faultCodes)),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: const [
          Padding(padding: EdgeInsets.only(right: 8), child: SyncStatusChip())
        ],
      ),
      body: ListView(
        children: [
          PageBody(
            maxWidth: 1040,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchInput(
                  controller: _search,
                  hint:
                      'Search processors, phones, firmware, guides, diagnostics...',
                  onChanged: _runSearch,
                ),
                const SizedBox(height: 12),
                if (_query.trim().isNotEmpty) ...[
                  if (_searching)
                    const Padding(
                        padding: EdgeInsets.all(24),
                        child: LoadingView(
                            label: 'Searching the offline catalog...'))
                  else if ((_hits ?? const []).isEmpty)
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No results for "${_query.trim()}"',
                      message:
                          'Search covers processor names and model numbers, phone models and codenames, firmware records, guide titles and symptoms, diagnostic procedures and fault codes.',
                      actionLabel: 'Clear search',
                      onAction: () {
                        _search.clear();
                        _runSearch('');
                      },
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                          '${_hits!.length} result(s) for "${_query.trim()}"',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ),
                    for (final h in _hits!)
                      AppCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        onTap: () => _openHit(h),
                        child: Row(
                          children: [
                            IconBadge(icon: _hitIcon(h.type), size: 36),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(h.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 2),
                                  Text(h.subtitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                  ],
                ] else ...[
                  ResponsiveWrap(
                    minItemWidth: 330,
                    children: [
                      for (final s in sections)
                        AppCard(
                          onTap: s.onTap,
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              IconBadge(
                                  icon: s.icon,
                                  color: toneColor(context, s.tone),
                                  size: 42),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(s.title,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 2),
                                    Text(s.subtitle,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                                height: 1.35)),
                                    if (s.meta != null) ...[
                                      const SizedBox(height: 8),
                                      Pill(s.meta!, tone: s.tone),
                                    ],
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Callout(
                    tone: 'warning',
                    icon: Icons.gpp_maybe_outlined,
                    title: 'Safety boundary',
                    text:
                        'Reference material here is for qualified repair technicians. Phone Master Pro never flashes, erases, unlocks or bypasses FRP / carrier locks from the phone. Firmware and tools link to official sources for use on a workstation.',
                  ),
                  const SectionHeader(
                      title: 'Saved offline',
                      subtitle:
                          'Guides, processors, phones, firmware, drivers and diagnostics you bookmarked'),
                  if (favorites.isEmpty)
                    AppCard(
                      child: Text(
                        'Nothing saved yet. Tap the bookmark icon on any guide, processor, phone, firmware record or diagnostic to pin it here for quick offline access.',
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45),
                      ),
                    )
                  else
                    for (final f in favorites) ...[
                      AppCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        onTap: f.route == null
                            ? null
                            : () => context.push(f.route!),
                        child: Row(
                          children: [
                            IconBadge(
                                icon: Icons.bookmark_rounded,
                                color: toneColor(context, 'warning'),
                                size: 34),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(f.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  Text(f.subtitle,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)),
                                ],
                              ),
                            ),
                            if (f.route != null)
                              const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    ],
                  const SizedBox(height: 8),
                  Text(
                    'Offline catalog: ${counts == null ? 'loading...' : '${counts.processors} processors, ${counts.devices} phones, ${counts.guides} guides, ${counts.procedures} diagnostics, ${counts.faultCodes} fault codes'}'
                    '${sync.lastSyncAt == null ? '' : ' - catalog last synced ${sync.lastSyncAt!.substring(0, 16).replaceAll('T', ' ')} UTC'}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LibrarySection {
  const _LibrarySection(
      this.title, this.subtitle, this.icon, this.tone, this.meta, this.onTap);
  final String title;
  final String subtitle;
  final IconData icon;
  final String tone;
  final String? meta;
  final VoidCallback onTap;
}
