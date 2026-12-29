import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/formatters.dart';
import '../../data/models/workshop_models.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

/// Jobs tab: repair jobs, customers and the repair history timeline.
class JobsHubScreen extends ConsumerStatefulWidget {
  const JobsHubScreen({super.key});

  @override
  ConsumerState<JobsHubScreen> createState() => _JobsHubScreenState();
}

class _JobsHubScreenState extends ConsumerState<JobsHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this)
      ..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = _tabs.index;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jobs'),
        actions: const [
          Padding(padding: EdgeInsets.only(right: 8), child: SyncStatusChip())
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(icon: Icon(Icons.assignment_outlined), text: 'Repair jobs'),
            Tab(icon: Icon(Icons.people_outline_rounded), text: 'Customers'),
            Tab(icon: Icon(Icons.history_rounded), text: 'History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [_JobsTab(), _CustomersTab(), _HistoryTab()],
      ),
      floatingActionButton: index == 0
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.jobEditFor()),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New job'),
            )
          : index == 1
              ? FloatingActionButton.extended(
                  onPressed: () => context.push(Routes.customerEdit),
                  icon: const Icon(Icons.person_add_alt_rounded),
                  label: const Text('New customer'),
                )
              : null,
    );
  }
}

// --------------------------------------------------------------------------- jobs

class _JobsTab extends ConsumerStatefulWidget {
  const _JobsTab();

  @override
  ConsumerState<_JobsTab> createState() => _JobsTabState();
}

class _JobsTabState extends ConsumerState<_JobsTab>
    with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  String _query = '';
  String _filter = 'all';

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matchesFilter(RepairJob j) {
    switch (_filter) {
      case 'active':
        return [
          'intake',
          'diagnosing',
          'awaiting_parts',
          'in_repair',
          'testing'
        ].contains(j.status);
      case 'ready':
        return j.status == 'ready';
      case 'closed':
        return j.status == 'delivered' || j.status == 'cancelled';
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final jobs = ref.watch(jobsProvider);
    final customers =
        ref.watch(customersProvider).valueOrNull ?? const <Customer>[];
    final counts =
        ref.watch(jobCountsProvider).valueOrNull ?? const <String, int>{};
    final customerById = {for (final c in customers) c.id: c};

    return AsyncView(
      value: jobs,
      onRetry: () => ref.invalidate(jobsProvider),
      builder: (all) {
        final q = _query.trim().toLowerCase();
        final filtered = all.where((j) {
          if (!_matchesFilter(j)) return false;
          if (q.isEmpty) return true;
          final customer =
              j.customerId == null ? null : customerById[j.customerId];
          return j.deviceLabel.toLowerCase().contains(q) ||
              (j.brand ?? '').toLowerCase().contains(q) ||
              (j.model ?? '').toLowerCase().contains(q) ||
              (j.reportedIssue ?? '').toLowerCase().contains(q) ||
              (j.diagnosis ?? '').toLowerCase().contains(q) ||
              (j.imeiTail ?? '').contains(q) ||
              (customer?.name.toLowerCase().contains(q) ?? false);
        }).toList();

        if (all.isEmpty) {
          return EmptyState(
            icon: Icons.assignment_add,
            title: 'No repair jobs yet',
            message:
                'Create a job at intake, track its status through the bench and keep a history of every change. Jobs work offline and sync later.',
            actionLabel: 'Create first job',
            onAction: () => context.push(Routes.jobEditFor()),
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SearchInput(
                        controller: _search,
                        hint: 'Search device, customer, issue, IMEI tail...',
                        onChanged: (v) => setState(() => _query = v)),
                    const SizedBox(height: 10),
                    FilterStrip(
                      options: const ['all', 'active', 'ready', 'closed'],
                      selected: _filter,
                      labelOf: (v) => switch (v) {
                        'all' => 'All (${all.length})',
                        'active' => 'Active (${[
                            'intake',
                            'diagnosing',
                            'awaiting_parts',
                            'in_repair',
                            'testing'
                          ].fold<int>(0, (s, k) => s + (counts[k] ?? 0))})',
                        'ready' => 'Ready (${counts['ready'] ?? 0})',
                        _ =>
                          'Closed (${(counts['delivered'] ?? 0) + (counts['cancelled'] ?? 0)})',
                      },
                      onSelected: (v) => setState(() => _filter = v),
                    ),
                    const SizedBox(height: 8),
                    if (filtered.isEmpty)
                      EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No jobs match',
                        message:
                            'Try another search or switch the status filter.',
                        actionLabel: 'Clear filters',
                        onAction: () {
                          _search.clear();
                          setState(() {
                            _query = '';
                            _filter = 'all';
                          });
                        },
                      )
                    else
                      ResponsiveWrap(
                        minItemWidth: 340,
                        children: [
                          for (final j in filtered)
                            _JobCard(
                                job: j,
                                customer: j.customerId == null
                                    ? null
                                    : customerById[j.customerId])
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

class _JobCard extends StatelessWidget {
  const _JobCard({required this.job, this.customer});
  final RepairJob job;
  final Customer? customer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final closed = job.status == 'delivered' || job.status == 'cancelled';
    final tone = job.status == 'ready'
        ? 'success'
        : job.status == 'cancelled'
            ? 'neutral'
            : job.status == 'delivered'
                ? 'info'
                : (job.priority == 'urgent' || job.priority == 'high'
                    ? 'warning'
                    : 'info');
    return AppCard(
      onTap: () => context.push(Routes.jobDetail(job.id)),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(
                  icon: Icons.phone_android_rounded,
                  color: toneColor(context, tone),
                  size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(job.deviceLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            decoration:
                                closed ? TextDecoration.lineThrough : null)),
                    const SizedBox(height: 2),
                    Text(
                      customer?.name ?? 'Walk-in customer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Pill(jobStatusLabel(job.status), tone: tone),
            ],
          ),
          if ((job.reportedIssue ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(job.reportedIssue!.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.4)),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (job.priority != 'normal')
                Pill('${jobPriorityLabel(job.priority)} priority',
                    tone: job.priority == 'urgent' || job.priority == 'high'
                        ? 'warning'
                        : 'neutral',
                    icon: Icons.flag_outlined),
              if (job.estimatedCost != null)
                Pill(Fmt.money(job.estimatedCost),
                    tone: 'neutral', icon: Icons.payments_outlined),
              if (job.imeiTail != null)
                Pill('IMEI ...${job.imeiTail}', tone: 'neutral'),
              Pill('Updated ${Fmt.relative(job.updatedAt)}', tone: 'neutral'),
            ],
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------------- customers

class _CustomersTab extends ConsumerStatefulWidget {
  const _CustomersTab();

  @override
  ConsumerState<_CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends ConsumerState<_CustomersTab>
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
    final customers = ref.watch(customersProvider);
    final jobs = ref.watch(jobsProvider).valueOrNull ?? const <RepairJob>[];
    final theme = Theme.of(context);
    return AsyncView(
      value: customers,
      onRetry: () => ref.invalidate(customersProvider),
      builder: (all) {
        final q = _query.trim().toLowerCase();
        final filtered = all.where((c) {
          if (q.isEmpty) return true;
          return c.name.toLowerCase().contains(q) ||
              (c.phone ?? '').toLowerCase().contains(q) ||
              (c.email ?? '').toLowerCase().contains(q);
        }).toList();
        if (all.isEmpty) {
          return EmptyState(
            icon: Icons.people_outline_rounded,
            title: 'No customers yet',
            message:
                'Add customer contact details once and link repair jobs to them for a clean intake and hand-over.',
            actionLabel: 'Add customer',
            onAction: () => context.push(Routes.customerEdit),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SearchInput(
                        controller: _search,
                        hint: 'Search name, phone or email...',
                        onChanged: (v) => setState(() => _query = v)),
                    const SizedBox(height: 10),
                    if (filtered.isEmpty)
                      const EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'No customers match',
                          message:
                              'Try a different name, phone number or email.')
                    else
                      ResponsiveWrap(
                        minItemWidth: 340,
                        children: [
                          for (final c in filtered)
                            Builder(builder: (context) {
                              final jobCount = jobs
                                  .where((j) => j.customerId == c.id)
                                  .length;
                              return AppCard(
                                onTap: () =>
                                    context.push(Routes.customerEditFor(c.id)),
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                          color: theme.colorScheme.tertiary
                                              .withOpacity(0.16),
                                          borderRadius:
                                              BorderRadius.circular(13)),
                                      child: Text(Fmt.initials(c.name),
                                          style: TextStyle(
                                              color: theme.colorScheme.tertiary,
                                              fontWeight: FontWeight.w800)),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(c.name,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w800)),
                                          const SizedBox(height: 2),
                                          Text(
                                            [
                                              if ((c.phone ?? '').isNotEmpty)
                                                c.phone!,
                                              if ((c.email ?? '').isNotEmpty)
                                                c.email!
                                            ]
                                                .join(' - ')
                                                .ifEmpty('No contact details'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                    color: theme.colorScheme
                                                        .onSurfaceVariant),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Pill(
                                        '$jobCount job${jobCount == 1 ? '' : 's'}',
                                        tone: 'neutral'),
                                    const Icon(Icons.chevron_right_rounded),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    if (all.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Callout(
                        tone: 'info',
                        icon: Icons.info_outline_rounded,
                        text:
                            'Tap a customer to edit their details. Customers with no jobs still sync; deleting a customer turns their jobs into walk-in jobs without deleting the jobs.',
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

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

// --------------------------------------------------------------------------- history tab

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(recentHistoryProvider);
    final jobs = ref.watch(jobsProvider).valueOrNull ?? const <RepairJob>[];
    final jobById = {for (final j in jobs) j.id: j};
    return AsyncView(
      value: history,
      onRetry: () => ref.invalidate(recentHistoryProvider),
      builder: (entries) {
        if (entries.isEmpty) {
          return EmptyState(
            icon: Icons.history_rounded,
            title: 'No repair history yet',
            message:
                'Every job you create or update adds a timestamped entry here, so you can show what was done and when.',
            actionLabel: 'Open full repair history',
            onAction: () => context.push(Routes.jobsHistory),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(
                      title: 'Latest activity',
                      subtitle: '${entries.length} most recent entries',
                      action: TextButton(
                          onPressed: () => context.push(Routes.jobsHistory),
                          child: const Text('Full history & audit log')),
                    ),
                    for (final e in entries.take(30))
                      _HistoryTile(
                          entry: e,
                          jobLabel: e.jobId == null
                              ? null
                              : jobById[e.jobId]?.deviceLabel),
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

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry, this.jobLabel});
  final RepairHistoryEntry entry;
  final String? jobLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: entry.jobId == null
          ? null
          : () => context.push(Routes.jobDetail(entry.jobId!)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(
              icon: Icons.history_rounded,
              size: 34,
              color: toneColor(context, 'info')),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.action,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                if ((entry.details ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(entry.details!.trim(),
                      style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.4,
                          color: theme.colorScheme.onSurfaceVariant)),
                ],
                const SizedBox(height: 4),
                Text(
                  [
                    if (jobLabel != null) jobLabel!,
                    Fmt.dateTime(entry.createdAt),
                    Fmt.relative(entry.createdAt)
                  ].join(' - '),
                  style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color:
                          theme.colorScheme.onSurfaceVariant.withOpacity(0.85)),
                ),
              ],
            ),
          ),
          if (entry.jobId != null)
            const Icon(Icons.chevron_right_rounded, size: 20),
        ],
      ),
    );
  }
}

/// Full repair history plus a compact audit trail (local first, synced with the account).
class RepairHistoryScreen extends ConsumerStatefulWidget {
  const RepairHistoryScreen({super.key});

  @override
  ConsumerState<RepairHistoryScreen> createState() =>
      _RepairHistoryScreenState();
}

class _RepairHistoryScreenState extends ConsumerState<RepairHistoryScreen> {
  bool _showAudit = false;

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(recentHistoryProvider);
    final jobs = ref.watch(jobsProvider).valueOrNull ?? const <RepairJob>[];
    final jobById = {for (final j in jobs) j.id: j};
    final audit =
        ref.watch(auditLogsProvider).valueOrNull ?? const <AuditLog>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Repair history')),
      body: RefreshIndicator(
        onRefresh: () async => ref.read(refreshTickProvider.notifier).state++,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            PageBody(
              maxWidth: 860,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                                value: false,
                                label: Text('Repair timeline'),
                                icon: Icon(Icons.history_rounded, size: 18)),
                            ButtonSegment(
                                value: true,
                                label: Text('Audit log'),
                                icon: Icon(Icons.security_rounded, size: 18)),
                          ],
                          selected: {_showAudit},
                          onSelectionChanged: (s) =>
                              setState(() => _showAudit = s.first),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!_showAudit)
                    history.when(
                      loading: () => const LoadingView(),
                      error: (e, _) => ErrorView(message: '$e'),
                      data: (entries) => entries.isEmpty
                          ? const EmptyState(
                              icon: Icons.history_rounded,
                              title: 'No history yet',
                              message:
                                  'Job changes are recorded here automatically. Diagnostic sessions also appear on the dashboard.')
                          : Column(children: [
                              for (final e in entries)
                                _HistoryTile(
                                    entry: e,
                                    jobLabel: e.jobId == null
                                        ? null
                                        : jobById[e.jobId]?.deviceLabel)
                            ]),
                    )
                  else if (audit.isEmpty)
                    const EmptyState(
                        icon: Icons.security_rounded,
                        title: 'No audit entries yet',
                        message:
                            'Sync runs, device probes, favourites and deletions are recorded in the audit log.')
                  else
                    Column(
                      children: [
                        for (final a in audit)
                          AppCard(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 11),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                IconBadge(
                                    icon: Icons.verified_user_outlined,
                                    size: 32,
                                    color: toneColor(context, 'neutral')),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(a.action,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                      if (a.details.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                            a.details.entries
                                                .map((e) =>
                                                    '${e.key}: ${e.value}')
                                                .join(', '),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .onSurfaceVariant)),
                                      ],
                                      const SizedBox(height: 3),
                                      Text(Fmt.dateTime(a.createdAt),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(fontSize: 11.5)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
