import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/formatters.dart';
import '../../data/models/workshop_models.dart';
import '../../state/auth_controller.dart';
import '../../state/data_providers.dart';
import '../../state/sync_controller.dart';
import '../../widgets/common.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final sync = ref.watch(syncStatusProvider);
    final theme = Theme.of(context);
    final jobs = ref.watch(jobsProvider).valueOrNull ?? const <RepairJob>[];
    final counts =
        ref.watch(jobCountsProvider).valueOrNull ?? const <String, int>{};
    final customers =
        ref.watch(customersProvider).valueOrNull ?? const <Customer>[];
    final catalog = ref.watch(catalogCountsProvider).valueOrNull;
    final announcements =
        ref.watch(announcementsProvider).valueOrNull ?? const [];
    final sessions = ref.watch(diagnosticSessionsProvider).valueOrNull ??
        const <DiagnosticSession>[];
    final favorites = ref.watch(resolvedFavoritesProvider).valueOrNull ??
        const <ResolvedFavorite>[];

    final activeStatuses = [
      'intake',
      'diagnosing',
      'awaiting_parts',
      'in_repair',
      'testing'
    ];
    final activeCount =
        activeStatuses.fold<int>(0, (sum, s) => sum + (counts[s] ?? 0));
    final readyCount = counts['ready'] ?? 0;
    final openJobs = jobs
        .where((j) => activeStatuses.contains(j.status) || j.status == 'ready')
        .take(4)
        .toList();

    final width = MediaQuery.sizeOf(context).width;
    final crossAxis = width >= 1000 ? 4 : (width >= 620 ? 3 : 2);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SyncStatusChip(onTap: () => context.push(Routes.syncCenter)),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (ref.read(authControllerProvider).isOnline) {
            await ref.read(syncControllerProvider.notifier).syncNow();
          } else {
            ref.read(refreshTickProvider.notifier).state++;
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            PageBody(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _GreetingCard(auth: auth, sync: sync),
                  const SizedBox(height: 14),
                  for (final a in announcements) ...[
                    Callout(
                      tone: a.severity,
                      title: a.title,
                      text: a.body,
                      icon: a.severity == 'warning'
                          ? Icons.warning_amber_rounded
                          : (a.severity == 'success'
                              ? Icons.verified_rounded
                              : Icons.campaign_outlined),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SectionHeader(title: 'Quick actions'),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final w = (constraints.maxWidth - 10 * (crossAxis - 1)) /
                          crossAxis;
                      final actions = <_QuickAction>[
                        _QuickAction(
                            'New job',
                            Icons.add_circle_outline_rounded,
                            'intake',
                            () => context.push(Routes.jobEditFor())),
                        _QuickAction('Diagnose', Icons.troubleshoot_rounded,
                            'info', () => context.go(Routes.devices)),
                        _QuickAction(
                            'Firmware',
                            Icons.system_update_alt_rounded,
                            'primary',
                            () => context.go(Routes.library)),
                        _QuickAction(
                            'Connected phones',
                            Icons.usb_rounded,
                            'success',
                            () => context.push(Routes.connectedDevices)),
                        _QuickAction(
                            'Flashing plan',
                            Icons.desktop_windows_rounded,
                            'warning',
                            () => context.push(Routes.flashing)),
                        _QuickAction('Sync center', Icons.sync_rounded, 'info',
                            () => context.push(Routes.syncCenter)),
                      ];
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final a in actions)
                            SizedBox(
                              width: w,
                              child: AppCard(
                                onTap: a.onTap,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 13),
                                child: Row(
                                  children: [
                                    IconBadge(
                                        icon: a.icon,
                                        color: toneColor(context, a.tone),
                                        size: 36),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: Text(a.label,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w700),
                                            maxLines: 2)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  const SectionHeader(title: 'Workshop at a glance'),
                  GridView.count(
                    crossAxisCount: crossAxis,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.05,
                    children: [
                      StatTile(
                          label: 'Active jobs',
                          value: '$activeCount',
                          icon: Icons.build_circle_outlined,
                          tone: 'info',
                          onTap: () => context.go(Routes.jobs)),
                      StatTile(
                          label: 'Ready for pickup',
                          value: '$readyCount',
                          icon: Icons.inventory_2_outlined,
                          tone: 'success',
                          onTap: () => context.go(Routes.jobs)),
                      StatTile(
                          label: 'Customers',
                          value: '${customers.length}',
                          icon: Icons.people_outline_rounded,
                          tone: 'primary',
                          onTap: () => context.go(Routes.jobs)),
                      StatTile(
                        label: 'Pending sync',
                        value: '${sync.pendingCount}',
                        icon: Icons.cloud_upload_outlined,
                        tone: sync.pendingCount > 0 ? 'warning' : 'success',
                        onTap: () => context.push(Routes.syncCenter),
                      ),
                      StatTile(
                          label: 'Repair guides',
                          value: '${catalog?.guides ?? '-'}',
                          icon: Icons.menu_book_outlined,
                          tone: 'primary',
                          onTap: () => context.go(Routes.library)),
                      StatTile(
                          label: 'Diagnostics',
                          value: '${catalog?.procedures ?? '-'}',
                          icon: Icons.account_tree_outlined,
                          tone: 'info',
                          onTap: () => context.go(Routes.devices)),
                      StatTile(
                          label: 'Processors',
                          value: '${catalog?.processors ?? '-'}',
                          icon: Icons.memory_rounded,
                          tone: 'primary',
                          onTap: () => context.go(Routes.devices)),
                      StatTile(
                          label: 'Firmware records',
                          value: '${catalog?.firmware ?? '-'}',
                          icon: Icons.system_update_alt_rounded,
                          tone: 'warning',
                          onTap: () => context.push(Routes.flashing)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SectionHeader(
                    title: 'Recent jobs',
                    subtitle: 'Latest activity on this workspace',
                    action: TextButton(
                        onPressed: () => context.go(Routes.jobs),
                        child: const Text('View all')),
                  ),
                  if (openJobs.isEmpty)
                    AppCard(
                      child: Column(
                        children: [
                          const Icon(Icons.assignment_add, size: 30),
                          const SizedBox(height: 8),
                          const Text('No jobs yet',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(
                              'Create your first repair job to start tracking intake, diagnosis and hand-over.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: theme.colorScheme.onSurfaceVariant)),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () => context.push(Routes.jobEditFor()),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('New repair job'),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final j in openJobs) ...[
                      _JobRow(job: j),
                      const SizedBox(height: 8),
                    ],
                  if (sessions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SectionHeader(
                      title: 'Recent diagnostics',
                      subtitle: 'Decision-tree sessions saved on this phone',
                      action: TextButton(
                          onPressed: () => context.go(Routes.devices),
                          child: const Text('Run another')),
                    ),
                    for (final s in sessions.take(4)) ...[
                      AppCard(
                        onTap: () => context.push(Routes.recoveryResult(s.id)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            IconBadge(
                              icon: s.flashBlocked
                                  ? Icons.gpp_bad_rounded
                                  : (s.requiresFlash
                                      ? Icons.desktop_windows_rounded
                                      : Icons.fact_check_outlined),
                              color: toneColor(
                                  context,
                                  s.flashBlocked
                                      ? 'error'
                                      : (s.requiresFlash
                                          ? 'warning'
                                          : 'success')),
                              size: 36,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.procedureTitle,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 2),
                                  Text(
                                      '${s.outcomeTitle ?? 'In progress'} - ${Fmt.relative(s.createdAt)}',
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
                      const SizedBox(height: 8),
                    ],
                  ],
                  if (favorites.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const SectionHeader(title: 'Saved offline'),
                    for (final f in favorites.take(5)) ...[
                      AppCard(
                        onTap: f.route == null
                            ? null
                            : () => context.push(f.route!),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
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
                      const SizedBox(height: 8),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GreetingCard extends StatelessWidget {
  const _GreetingCard({required this.auth, required this.sync});

  final AuthState auth;
  final SyncState sync;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : (hour < 18 ? 'Good afternoon' : 'Good evening');
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withOpacity(0.22),
            scheme.tertiary.withOpacity(0.10),
            scheme.surface
          ],
        ),
        border: Border.all(color: scheme.primary.withOpacity(0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(greeting,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(auth.displayName,
                        style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                    if ((auth.workshopName ?? '').trim().isNotEmpty &&
                        auth.isOnline) ...[
                      const SizedBox(height: 2),
                      Text(auth.workshopName!.trim(),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ],
                ),
              ),
              const AppLogo(size: 46),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (auth.isOnline)
                const Pill('Online account',
                    tone: 'success', icon: Icons.cloud_done_rounded)
              else
                const Pill('Offline workspace',
                    tone: 'warning', icon: Icons.offline_bolt_rounded),
              if (auth.isAdmin)
                const Pill('Admin',
                    tone: 'info', icon: Icons.admin_panel_settings_outlined),
              if (!sync.online)
                const Pill('No connection',
                    tone: 'neutral', icon: Icons.cloud_off_rounded),
              if (sync.pendingCount > 0)
                Pill('${sync.pendingCount} change(s) waiting to sync',
                    tone: 'warning', icon: Icons.pending_actions_rounded),
            ],
          ),
          if (auth.isGuest) ...[
            const SizedBox(height: 10),
            Text(
              'You are working offline. Jobs, customers and highlights are saved on this phone only. Sign in from Settings to claim them into an account and back them up.',
              style: theme.textTheme.bodySmall?.copyWith(
                  height: 1.4, color: scheme.onSurface.withOpacity(0.86)),
            ),
          ] else if ((sync.lastSyncAt ?? '').isEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Your account is connected. Run a sync to download catalog updates and back up this device.',
              style: theme.textTheme.bodySmall?.copyWith(
                  height: 1.4, color: scheme.onSurface.withOpacity(0.86)),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Text('Last synced ${Fmt.relative(sync.lastSyncAt)}.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow({required this.job});
  final RepairJob job;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = job.status == 'ready'
        ? 'success'
        : job.status == 'cancelled'
            ? 'neutral'
            : (job.priority == 'urgent' || job.priority == 'high'
                ? 'warning'
                : 'info');
    return AppCard(
      onTap: () => context.push(Routes.jobDetail(job.id)),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          IconBadge(
              icon: Icons.phone_android_rounded,
              color: toneColor(context, tone),
              size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(job.deviceLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  '${jobStatusLabel(job.status)} - ${job.reportedIssue?.trim().isNotEmpty == true ? job.reportedIssue!.trim() : 'No issue recorded'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pill(jobStatusLabel(job.status), tone: tone),
        ],
      ),
    );
  }
}

class _QuickAction {
  const _QuickAction(this.label, this.icon, this.tone, this.onTap);
  final String label;
  final IconData icon;
  final String tone;
  final VoidCallback onTap;
}
