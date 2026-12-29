import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../data/models/catalog_models.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

class KnowledgeBaseScreen extends ConsumerStatefulWidget {
  const KnowledgeBaseScreen({super.key});

  @override
  ConsumerState<KnowledgeBaseScreen> createState() =>
      _KnowledgeBaseScreenState();
}

class _KnowledgeBaseScreenState extends ConsumerState<KnowledgeBaseScreen> {
  final _search = TextEditingController();
  String _query = '';
  String _category = 'All';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final guides = ref.watch(guidesProvider);
    final categories =
        ref.watch(guideCategoriesProvider).valueOrNull ?? const <String>[];
    final favoriteKeys =
        ref.watch(favoriteKeysProvider).valueOrNull ?? const <String>{};
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Repair guides')),
      body: AsyncView(
        value: guides,
        onRetry: () => ref.invalidate(guidesProvider),
        builder: (all) {
          final q = _query.trim().toLowerCase();
          final filtered = all.where((g) {
            if (_category != 'All' && g.category != _category) return false;
            if (q.isEmpty) return true;
            return g.title.toLowerCase().contains(q) ||
                (g.overview ?? '').toLowerCase().contains(q) ||
                g.brandName.toLowerCase().contains(q) ||
                g.modelName.toLowerCase().contains(q) ||
                g.processor.toLowerCase().contains(q) ||
                g.tags.any((t) => t.toLowerCase().contains(q)) ||
                g.symptoms.any((s) => s.toLowerCase().contains(q));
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
                          hint: 'Search guide, symptom, model, tag...',
                          onChanged: (v) => setState(() => _query = v)),
                      const SizedBox(height: 10),
                      FilterStrip(
                        options: ['All', ...categories],
                        selected: _category,
                        labelOf: _categoryLabel,
                        onSelected: (v) => setState(() => _category = v),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                            '${filtered.length} of ${all.length} guides',
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant)),
                      ),
                      if (filtered.isEmpty)
                        EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'No guides match',
                          message:
                              'Try a symptom such as bootloop, charging or no display, or clear the category filter.',
                          actionLabel: 'Clear filters',
                          onAction: () {
                            _search.clear();
                            setState(() {
                              _query = '';
                              _category = 'All';
                            });
                          },
                        )
                      else
                        ResponsiveWrap(
                          minItemWidth: 340,
                          children: [
                            for (final g in filtered)
                              AppCard(
                                onTap: () =>
                                    context.push(Routes.guideDetail(g.slug)),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const IconBadge(
                                            icon: Icons.menu_book_rounded,
                                            size: 38),
                                        const SizedBox(width: 10),
                                        Expanded(
                                            child: Text(g.title,
                                                style: theme
                                                    .textTheme.titleSmall
                                                    ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        height: 1.3))),
                                        if (favoriteKeys
                                            .contains('guide|${g.slug}'))
                                          Icon(Icons.bookmark_rounded,
                                              size: 16,
                                              color:
                                                  theme.colorScheme.secondary),
                                      ],
                                    ),
                                    if ((g.overview ?? '')
                                        .trim()
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(g.overview!.trim(),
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
                                      children: [
                                        Pill(_categoryLabel(g.category),
                                            tone: 'info'),
                                        Pill(
                                            '${g.brandName} ${g.modelName == 'Generic procedure' ? '' : g.modelName}'
                                                .trim(),
                                            tone: 'neutral'),
                                        Pill(
                                            g.difficulty.isEmpty
                                                ? 'standard'
                                                : g.difficulty,
                                            tone: difficultyTone(g.difficulty)),
                                        if (g.warnings.isNotEmpty)
                                          Pill(
                                              '${g.warnings.length} warning(s)',
                                              tone: 'warning',
                                              icon:
                                                  Icons.warning_amber_rounded),
                                      ],
                                    ),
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
      ),
    );
  }
}

String _categoryLabel(String category) {
  switch (category) {
    case 'All':
      return 'All';
    case 'boot_problems':
      return 'Boot problems';
    case 'software_repair':
      return 'Software repair';
    case 'charging':
      return 'Charging';
    case 'battery':
      return 'Battery';
    case 'display_problems':
      return 'Display';
    case 'motherboard':
      return 'Motherboard';
    case 'storage_problems':
      return 'Storage';
    case 'network':
      return 'Network';
    case 'usb_connection':
      return 'USB';
    case 'firmware_repair':
      return 'Firmware';
    case 'processor_identification':
      return 'Processor ID';
    default:
      return category.replaceAll('_', ' ');
  }
}

class GuideDetailScreen extends ConsumerWidget {
  const GuideDetailScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(guideBySlugProvider(slug));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Repair guide'),
        actions: [FavoriteButton(entityType: 'guide', entityId: slug)],
      ),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(guideBySlugProvider(slug)),
        builder: (g) {
          if (g == null) {
            return const EmptyState(
              icon: Icons.menu_book_rounded,
              title: 'Guide not found',
              message:
                  'This guide is not in the local catalog. Sync with your Supabase project or pick another guide.',
            );
          }
          final theme = Theme.of(context);
          final steps = ref.watch(stepsForGuideProvider(g.id)).valueOrNull;
          final allGuides =
              ref.watch(guidesProvider).valueOrNull ?? const <RepairGuide>[];
          final related =
              allGuides.where((x) => g.relatedSlugs.contains(x.slug)).toList();
          return ListView(
            children: [
              PageBody(
                maxWidth: 900,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_categoryLabel(g.category).toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8)),
                          const SizedBox(height: 4),
                          Text(g.title,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  height: 1.25,
                                  letterSpacing: -0.3)),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Pill(
                                  g.difficulty.isEmpty
                                      ? 'standard'
                                      : g.difficulty,
                                  tone: difficultyTone(g.difficulty),
                                  icon: Icons.speed_rounded),
                              Pill('${g.brandName} - ${g.modelName}',
                                  tone: 'info', icon: Icons.smartphone_rounded),
                              Pill('Platform: ${g.processor}',
                                  tone: 'neutral', icon: Icons.memory_rounded),
                            ],
                          ),
                          if ((g.overview ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(g.overview!.trim(),
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(height: 1.55)),
                          ],
                          if (g.tags.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final t in g.tags.take(8))
                                  Pill('#$t', tone: 'neutral')
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (g.warnings.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Callout(
                        tone: 'warning',
                        icon: Icons.warning_amber_rounded,
                        title: 'Read before you start',
                        text: g.warnings.join('\n'),
                      ),
                    ],
                    if (g.symptoms.isNotEmpty) ...[
                      const SectionHeader(title: 'Symptoms this guide covers'),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final s in g.symptoms)
                            Pill(s, tone: 'info', icon: Icons.healing_rounded)
                        ],
                      ),
                    ],
                    if (g.toolsRequired.isNotEmpty) ...[
                      const SectionHeader(title: 'Tools required'),
                      AppCard(
                          child: BulletList(
                              items: g.toolsRequired,
                              icon: Icons.handyman_outlined,
                              color: toneColor(context, 'warning'))),
                    ],
                    const SectionHeader(title: 'Step-by-step procedure'),
                    if (steps == null)
                      const AppCard(
                          child: LoadingView(label: 'Loading steps...'))
                    else if (steps.isEmpty)
                      const AppCard(
                          child:
                              Text('No steps are recorded for this guide yet.'))
                    else
                      for (final s in steps) ...[
                        AppCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 30,
                                    height: 30,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                        color: theme.colorScheme.primary
                                            .withOpacity(0.16),
                                        borderRadius: BorderRadius.circular(9)),
                                    child: Text('${s.stepOrder}',
                                        style: TextStyle(
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.w800)),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Padding(
                                          padding:
                                              const EdgeInsets.only(top: 4),
                                          child: Text(s.title,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      height: 1.3)))),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(s.body,
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(height: 1.55)),
                              if ((s.warning ?? '').trim().isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Callout(
                                    tone: 'warning',
                                    icon: Icons.warning_amber_rounded,
                                    text: s.warning!.trim()),
                              ],
                            ],
                          ),
                        ),
                      ],
                    const SizedBox(height: 8),
                    Callout(
                      tone: 'warning',
                      icon: Icons.desktop_windows_rounded,
                      title: 'Flashing or resetting? Do it on a workstation',
                      text:
                          'If any step needs firmware flashing, FRP or account recovery, use the official workstation procedure and the owner\'s own credentials. Phone Master Pro does not flash or bypass locks from the phone.',
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: () => context.push(Routes.jobEditFor(
                          issue: g.title,
                          diagnosis: (g.overview ?? '').trim().isEmpty
                              ? null
                              : g.overview!.trim())),
                      icon: const Icon(Icons.assignment_add),
                      label: const Text('Create repair job from this guide'),
                    ),
                    if (related.isNotEmpty) ...[
                      const SectionHeader(title: 'Related guides'),
                      for (final r in related) ...[
                        AppCard(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          onTap: () => context.push(Routes.guideDetail(r.slug)),
                          child: Row(
                            children: [
                              const IconBadge(
                                  icon: Icons.menu_book_rounded, size: 34),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text(r.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700))),
                              const Icon(Icons.chevron_right_rounded),
                            ],
                          ),
                        ),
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
