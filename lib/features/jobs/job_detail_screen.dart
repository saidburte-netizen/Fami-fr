import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/formatters.dart';
import '../../data/models/common.dart';
import '../../data/models/workshop_models.dart';
import '../../state/auth_controller.dart';
import '../../state/core_providers.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

class JobDetailScreen extends ConsumerWidget {
  const JobDetailScreen({super.key, required this.jobId});

  final String jobId;

  static String? suggestedNext(String status) {
    switch (status) {
      case 'intake':
        return 'diagnosing';
      case 'diagnosing':
        return 'awaiting_parts';
      case 'awaiting_parts':
        return 'in_repair';
      case 'in_repair':
        return 'testing';
      case 'testing':
        return 'ready';
      case 'ready':
        return 'delivered';
      default:
        return null;
    }
  }

  static String suggestionLabel(String status) {
    switch (status) {
      case 'intake':
        return 'Start diagnosis';
      case 'diagnosing':
        return 'Awaiting parts';
      case 'awaiting_parts':
        return 'Parts arrived - start repair';
      case 'in_repair':
        return 'Send to testing';
      case 'testing':
        return 'Mark ready for pickup';
      case 'ready':
        return 'Mark delivered to customer';
      default:
        return '';
    }
  }

  Future<void> _changeStatus(BuildContext context, WidgetRef ref, RepairJob job,
      String newStatus) async {
    if (newStatus == job.status) return;
    final auth = ref.read(authControllerProvider);
    final repo = ref.read(workshopRepositoryProvider);
    final now = nowIso();
    await repo.saveJob(RepairJob(
      id: job.id,
      userId: job.userId,
      customerId: job.customerId,
      deviceLabel: job.deviceLabel,
      brand: job.brand,
      model: job.model,
      imeiTail: job.imeiTail,
      reportedIssue: job.reportedIssue,
      diagnosis: job.diagnosis,
      status: newStatus,
      priority: job.priority,
      technicianNotes: job.technicianNotes,
      estimatedCost: job.estimatedCost,
      createdAt: job.createdAt,
      updatedAt: now,
      dirty: true,
    ));
    await repo.addHistory(auth.effectiveUserId, job.id, 'Status changed',
        '${jobStatusLabel(job.status)} -> ${jobStatusLabel(newStatus)}');
    refreshData(ref);
    if (context.mounted) {
      showAppSnack(context, 'Status updated to ${jobStatusLabel(newStatus)}.');
    }
  }

  Future<void> _changeCustomer(BuildContext context, WidgetRef ref,
      RepairJob job, String? customerId) async {
    if (customerId == job.customerId) return;
    final auth = ref.read(authControllerProvider);
    final repo = ref.read(workshopRepositoryProvider);
    await repo.saveJob(RepairJob(
      id: job.id,
      userId: job.userId,
      customerId: customerId,
      deviceLabel: job.deviceLabel,
      brand: job.brand,
      model: job.model,
      imeiTail: job.imeiTail,
      reportedIssue: job.reportedIssue,
      diagnosis: job.diagnosis,
      status: job.status,
      priority: job.priority,
      technicianNotes: job.technicianNotes,
      estimatedCost: job.estimatedCost,
      createdAt: job.createdAt,
      updatedAt: nowIso(),
      dirty: true,
    ));
    await repo.addHistory(
        auth.effectiveUserId,
        job.id,
        'Customer changed',
        customerId == null
            ? 'Unlinked customer (walk-in)'
            : 'Linked to a customer record');
    refreshData(ref);
    if (context.mounted) showAppSnack(context, 'Customer link updated.');
  }

  Future<void> _delete(
      BuildContext context, WidgetRef ref, RepairJob job) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete this job?',
      message:
          'The job and its place in the list disappear from this phone and from your account after sync. The delete is sent on the next sync so other devices remove it too.',
      confirmLabel: 'Delete job',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final auth = ref.read(authControllerProvider);
    await ref
        .read(workshopRepositoryProvider)
        .deleteJob(job.id, auth.effectiveUserId);
    refreshData(ref);
    if (context.mounted) {
      showAppSnack(context, 'Job deleted.');
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(jobByIdProvider(jobId));
    final customers =
        ref.watch(customersProvider).valueOrNull ?? const <Customer>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Repair job'),
        actions: [
          if (async.valueOrNull != null)
            IconButton(
                tooltip: 'Edit job',
                onPressed: () => context.push(Routes.jobEditFor(id: jobId)),
                icon: const Icon(Icons.edit_outlined)),
        ],
      ),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(jobByIdProvider(jobId)),
        builder: (job) {
          if (job == null || job.isDeleted) {
            return const EmptyState(
                icon: Icons.search_off_rounded,
                title: 'Job not found',
                message:
                    'This repair job is not on this phone. It may have been deleted here or on another synced device.');
          }
          final theme = Theme.of(context);
          final customer =
              customers.where((c) => c.id == job.customerId).toList();
          final history =
              ref.watch(historyForJobProvider(job.id)).valueOrNull ??
                  const <RepairHistoryEntry>[];
          final next = suggestedNext(job.status);
          final open = job.status != 'delivered' && job.status != 'cancelled';
          return ListView(
            children: [
              PageBody(
                maxWidth: 860,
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
                                  icon: Icons.phone_android_rounded, size: 48),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(job.deviceLabel,
                                        style: theme.textTheme.titleLarge
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 3),
                                    Text(
                                      [
                                        job.brand,
                                        job.model,
                                        if (job.imeiTail != null)
                                          'IMEI ...${job.imeiTail}'
                                      ]
                                          .whereType<String>()
                                          .where((s) => s.isNotEmpty)
                                          .join(' - ')
                                          .ifEmpty(
                                              'No brand or model recorded'),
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
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Pill(jobStatusLabel(job.status),
                                  tone: open
                                      ? 'info'
                                      : (job.status == 'delivered'
                                          ? 'success'
                                          : 'neutral')),
                              Pill('${jobPriorityLabel(job.priority)} priority',
                                  tone: job.priority == 'urgent' ||
                                          job.priority == 'high'
                                      ? 'warning'
                                      : 'neutral',
                                  icon: Icons.flag_outlined),
                              if (job.estimatedCost != null)
                                Pill('Estimate ${Fmt.money(job.estimatedCost)}',
                                    tone: 'neutral',
                                    icon: Icons.payments_outlined),
                              if (job.dirty)
                                const Pill('Waiting to sync',
                                    tone: 'warning',
                                    icon: Icons.cloud_upload_outlined),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (next != null) ...[
                            FilledButton.icon(
                              onPressed: () =>
                                  _changeStatus(context, ref, job, next),
                              icon: const Icon(Icons.arrow_forward_rounded),
                              label: Text(suggestionLabel(job.status)),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  value: job.status,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                      labelText: 'Set status manually'),
                                  items: [
                                    for (final s in kJobStatuses)
                                      DropdownMenuItem(
                                          value: s.value,
                                          child: Text(s.label,
                                              overflow: TextOverflow.ellipsis))
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      _changeStatus(context, ref, job, v);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: DropdownButtonFormField<String?>(
                                  value: customers
                                          .any((c) => c.id == job.customerId)
                                      ? job.customerId
                                      : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                      labelText: 'Customer'),
                                  items: [
                                    const DropdownMenuItem<String?>(
                                        value: null,
                                        child: Text('Walk-in / no customer')),
                                    for (final c in customers)
                                      DropdownMenuItem<String?>(
                                          value: c.id,
                                          child: Text(c.name,
                                              overflow: TextOverflow.ellipsis)),
                                  ],
                                  onChanged: (v) =>
                                      _changeCustomer(context, ref, job, v),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SectionHeader(title: 'Reported issue'),
                    AppCard(
                      child: Text(
                        (job.reportedIssue ?? '').trim().isEmpty
                            ? 'No issue description recorded. Tap Edit to add what the customer reported.'
                            : job.reportedIssue!.trim(),
                        style:
                            theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                      ),
                    ),
                    const SectionHeader(title: 'Diagnosis'),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (job.diagnosis ?? '').trim().isEmpty
                                ? 'No diagnosis recorded yet.'
                                : job.diagnosis!.trim(),
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(height: 1.5),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () =>
                                    context.push(Routes.jobEditFor(id: job.id)),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                label: const Text('Edit diagnosis'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => context.go(Routes.devices),
                                icon: const Icon(Icons.troubleshoot_rounded,
                                    size: 18),
                                label: const Text('Open diagnostics library'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => context.push(Routes.flashing),
                                icon: const Icon(Icons.desktop_windows_rounded,
                                    size: 18),
                                label: const Text('Flashing plan'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if ((job.technicianNotes ?? '').trim().isNotEmpty) ...[
                      const SectionHeader(title: 'Technician notes'),
                      AppCard(
                          child: Text(job.technicianNotes!.trim(),
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(height: 1.5))),
                    ],
                    const SectionHeader(title: 'Customer'),
                    if (customer.isEmpty)
                      AppCard(
                        child: Row(
                          children: [
                            const IconBadge(
                                icon: Icons.person_outline_rounded,
                                size: 36,
                                color: Color(0xFF94A3B8)),
                            const SizedBox(width: 10),
                            const Expanded(
                                child: Text(
                                    'Walk-in customer - no customer record linked.')),
                            TextButton(
                              onPressed: () => customers.isEmpty
                                  ? context.push(Routes.customerEdit)
                                  : null,
                              child: Text(customers.isEmpty
                                  ? 'Add customer'
                                  : 'Use dropdown above'),
                            ),
                          ],
                        ),
                      )
                    else
                      AppCard(
                        onTap: () => context
                            .push(Routes.customerEditFor(customer.first.id)),
                        child: Row(
                          children: [
                            IconBadge(
                                icon: Icons.person_outline_rounded,
                                color: theme.colorScheme.tertiary,
                                size: 38),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(customer.first.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  Text(
                                    [
                                      if ((customer.first.phone ?? '')
                                          .isNotEmpty)
                                        customer.first.phone!,
                                      if ((customer.first.email ?? '')
                                          .isNotEmpty)
                                        customer.first.email!
                                    ].join(' - ').ifEmpty('No contact details'),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    const SectionHeader(
                        title: 'Job history',
                        subtitle: 'Recorded automatically on every change'),
                    AppCard(
                      child: history.isEmpty
                          ? Text('No history entries yet.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant))
                          : Column(
                              children: [
                                for (var i = 0; i < history.length; i++)
                                  Padding(
                                    padding: EdgeInsets.only(
                                        bottom:
                                            i == history.length - 1 ? 0 : 12),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 3),
                                          child: Icon(Icons.circle,
                                              size: 9,
                                              color: i == 0
                                                  ? theme.colorScheme.primary
                                                  : theme.colorScheme.outline),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(history[i].action,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700)),
                                              if ((history[i].details ?? '')
                                                  .trim()
                                                  .isNotEmpty)
                                                Text(history[i].details!.trim(),
                                                    style: theme
                                                        .textTheme.bodySmall
                                                        ?.copyWith(
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant)),
                                              const SizedBox(height: 2),
                                              Text(
                                                  '${Fmt.dateTime(history[i].createdAt)} (${Fmt.relative(history[i].createdAt)})',
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                          fontSize: 11.5)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                        'Created ${Fmt.dateTime(job.createdAt)} - last updated ${Fmt.dateTime(job.updatedAt)}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: theme.colorScheme.error,
                          side: BorderSide(
                              color: theme.colorScheme.error.withOpacity(0.5))),
                      onPressed: () => _delete(context, ref, job),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Delete job'),
                    ),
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

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
