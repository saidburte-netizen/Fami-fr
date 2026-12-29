import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../data/models/catalog_models.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/workstation_workflow.dart';
import 'firmware_screens.dart';

// --------------------------------------------------------------------------- flashing center

class FlashingCenterScreen extends ConsumerStatefulWidget {
  const FlashingCenterScreen({super.key});

  @override
  ConsumerState<FlashingCenterScreen> createState() =>
      _FlashingCenterScreenState();
}

class _FlashingCenterScreenState extends ConsumerState<FlashingCenterScreen> {
  final _search = TextEditingController();
  final Set<int> _checked = {};
  String _query = '';
  String _brand = 'All';

  static const _preflight = [
    'Confirmed the exact model number, codename and current build of the phone.',
    'Backed up (or documented why it is impossible to back up) the customer\'s data and have written consent for possible data loss.',
    'Downloaded the firmware from the official source for this exact model/codename and verified the published checksum or signature.',
    'Have the official flash tool and correct USB drivers installed on the workstation.',
    'Phone charged above 50% with a known-good data cable; other phone tools are closed.',
    'Understand that bootloader, FRP and carrier locks are never bypassed - only the owner\'s official route is used.',
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final firmware = ref.watch(firmwareListProvider);
    final sources = ref.watch(firmwareSourcesProvider).valueOrNull ??
        const <FirmwareSource>[];
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Flashing center')),
      body: AsyncView(
        value: firmware,
        onRetry: () => ref.invalidate(firmwareListProvider),
        builder: (all) {
          final brands = <String>{for (final f in all) f.brandName}.toList()
            ..sort();
          final q = _query.trim().toLowerCase();
          final filtered = all.where((f) {
            if (_brand != 'All' && f.brandName != _brand) return false;
            if (q.isEmpty) return true;
            return f.modelName.toLowerCase().contains(q) ||
                f.codename.toLowerCase().contains(q) ||
                f.brandName.toLowerCase().contains(q) ||
                (f.firmwareVersion ?? '').toLowerCase().contains(q) ||
                (f.androidVersion ?? '').toLowerCase().contains(q);
          }).toList();
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              PageBody(
                maxWidth: 1000,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const WorkstationWorkflowCard(),
                    const SizedBox(height: 12),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconBadge(
                                  icon: Icons.rule_folder_outlined,
                                  color: toneColor(context, 'info')),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('What Phone Master Pro will not do',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 2),
                                    Text(
                                        '${_checked.length} of ${_preflight.length} preflight checks ticked - this checklist is for you, not a lock on any feature',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const BulletList(
                            items: [
                              'No on-device flashing, erasing or partition writing.',
                              'No Qualcomm EDL (9008), MediaTek BROM / SP Flash Tool or Samsung Odin automation from the phone.',
                              'No bootloader unlock, FRP bypass, carrier unlock or IMEI/account bypass.',
                              'No firmware file downloads, hosting or mirroring.',
                            ],
                            icon: Icons.block_rounded,
                            color: Color(0xFFF87171),
                          ),
                          const Divider(height: 26),
                          Text('Preflight checklist',
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          for (var i = 0; i < _preflight.length; i++)
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              value: _checked.contains(i),
                              onChanged: (v) => setState(() {
                                if (v == true) {
                                  _checked.add(i);
                                } else {
                                  _checked.remove(i);
                                }
                              }),
                              title: Text(_preflight[i],
                                  style: const TextStyle(
                                      height: 1.4,
                                      fontWeight: FontWeight.w600)),
                            ),
                          if (_checked.length == _preflight.length)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Callout(
                                tone: 'success',
                                icon: Icons.check_circle_outline_rounded,
                                title: 'Preflight complete',
                                text:
                                    'Proceed on the workstation with the official tool and instructions for this exact model. Record the firmware version and outcome in the repair job afterwards.',
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SectionHeader(
                        title: 'Firmware picker',
                        subtitle:
                            'Find the official-source record for the phone on your bench'),
                    SearchInput(
                        controller: _search,
                        hint: 'Search brand, model, codename, version...',
                        onChanged: (v) => setState(() => _query = v)),
                    const SizedBox(height: 10),
                    FilterStrip(
                        options: ['All', ...brands],
                        selected: _brand,
                        onSelected: (v) => setState(() => _brand = v)),
                    const SizedBox(height: 10),
                    if (filtered.isEmpty)
                      EmptyState(
                        icon: Icons.system_update_alt_rounded,
                        title: all.isEmpty
                            ? 'No firmware records in the catalog'
                            : 'No firmware matches',
                        message: all.isEmpty
                            ? 'Firmware records are added by administrators from official manufacturer sources. Use the official brand sources below meanwhile.'
                            : 'Try another model, codename or brand. Only official-source records are listed; for other models use the official brand sources below.',
                      )
                    else
                      for (final f in filtered) ...[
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
                                    Text(
                                        '${f.brandName} ${f.modelName} (${f.codename})',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        if ((f.firmwareVersion ?? '')
                                            .isNotEmpty)
                                          f.firmwareVersion!,
                                        if ((f.androidVersion ?? '').isNotEmpty)
                                          'Android ${f.androidVersion}',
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
                              const SizedBox(width: 8),
                              Pill(
                                  verificationLabel(
                                      f.verificationStatus, f.verified),
                                  tone: verificationTone(
                                      f.verificationStatus, f.verified)),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right_rounded),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    const SectionHeader(
                        title: 'Official brand sources',
                        subtitle:
                            'Download firmware only from the manufacturer'),
                    for (final s in sources) ...[
                      AppCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            IconBadge(
                                icon: Icons.verified_user_outlined,
                                color: toneColor(context,
                                    s.verified ? 'verified' : 'neutral'),
                                size: 36),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      if (s.brandName.isNotEmpty) s.brandName,
                                      if ((s.sourceType ?? '').isNotEmpty)
                                        sourceTypeLabel(s.sourceType!)
                                    ].join(' - '),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant),
                                  ),
                                  if ((s.description ?? '')
                                      .trim()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(s.description!.trim(),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(height: 1.4)),
                                  ],
                                  const SizedBox(height: 8),
                                  ExternalLinkButton(
                                      url: s.url,
                                      label: 'Open official source'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SectionHeader(
                        title: 'Firmware restore from a diagnostic result'),
                    const Callout(
                      tone: 'info',
                      icon: Icons.troubleshoot_rounded,
                      text:
                          'When the recovery assistant reaches a firmware-restore outcome after the safety checkpoint, the result screen opens this workflow with the matching firmware record.',
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.go(Routes.devices),
                      icon: const Icon(Icons.troubleshoot_rounded, size: 18),
                      label: const Text('Open diagnostic assistant'),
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

// --------------------------------------------------------------------------- unlocking center

class UnlockingCenterScreen extends ConsumerStatefulWidget {
  const UnlockingCenterScreen({super.key});

  @override
  ConsumerState<UnlockingCenterScreen> createState() =>
      _UnlockingCenterScreenState();
}

class _UnlockingCenterScreenState extends ConsumerState<UnlockingCenterScreen> {
  String _category = 'All';

  String _categoryLabel(String c) {
    switch (c) {
      case 'All':
        return 'All';
      case 'bootloader':
        return 'Bootloader';
      case 'frp_google_account':
        return 'Google / FRP';
      case 'carrier':
        return 'Carrier lock';
      case 'screen_lock':
        return 'Screen lock';
      default:
        return c.replaceAll('_', ' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final workflows = ref.watch(unlockingWorkflowsProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Unlocking center')),
      body: AsyncView(
        value: workflows,
        onRetry: () => ref.invalidate(unlockingWorkflowsProvider),
        builder: (all) {
          final categories = <String>[];
          for (final w in all) {
            if (!categories.contains(w.category)) categories.add(w.category);
          }
          final filtered = _category == 'All'
              ? all
              : all.where((w) => w.category == _category).toList();
          return ListView(
            children: [
              PageBody(
                maxWidth: 960,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Callout(
                      tone: 'warning',
                      icon: Icons.gavel_rounded,
                      title: 'Owner-authorised routes only',
                      text:
                          'Phone Master Pro documents legitimate, owner-authorised unlocking and account-recovery routes. It does not bypass FRP, carrier locks, screen locks or bootloaders, does not generate unlock codes and does not exploit service modes. Always verify the customer owns the device and record their consent.',
                    ),
                    const SizedBox(height: 12),
                    FilterStrip(
                        options: ['All', ...categories],
                        selected: _category,
                        labelOf: _categoryLabel,
                        onSelected: (v) => setState(() => _category = v)),
                    const SizedBox(height: 8),
                    if (filtered.isEmpty)
                      const EmptyState(
                          icon: Icons.lock_open_rounded,
                          title: 'No official workflows here',
                          message:
                              'Pick another category. Workflows are added to the local catalog and refreshed by sync.')
                    else
                      for (final w in filtered) ...[
                        _WorkflowCard(workflow: w),
                        const SizedBox(height: 10),
                      ],
                    const SizedBox(height: 8),
                    Callout(
                      tone: 'info',
                      icon: Icons.support_agent_rounded,
                      title: 'Not eligible for an official route?',
                      text:
                          'If the owner cannot prove ownership or the manufacturer does not offer a route for this model, explain the limitation to the customer and refer them to the manufacturer or an authorised service centre. Do not attempt a bypass.',
                    ),
                    const SizedBox(height: 12),
                    Text('${all.length} official workflows available offline',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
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

class _WorkflowCard extends StatelessWidget {
  const _WorkflowCard({required this.workflow});
  final UnlockingWorkflow workflow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.only(left: 4, right: 4),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        leading: IconBadge(
            icon: Icons.lock_open_rounded,
            color: toneColor(
                context,
                workflow.category == 'frp_google_account'
                    ? 'warning'
                    : 'success')),
        title: Text(workflow.title,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800, height: 1.3)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(workflow.summary,
              style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant, height: 1.4)),
        ),
        children: [
          if (workflow.warnings.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Callout(
                  tone: 'warning',
                  icon: Icons.warning_amber_rounded,
                  text: workflow.warnings.join('\n')),
            ),
          if (workflow.eligibility.isNotEmpty) ...[
            _MiniHeading(text: 'Who this applies to'),
            BulletList(
                items: workflow.eligibility,
                icon: Icons.how_to_reg_outlined,
                color: toneColor(context, 'info')),
            const SizedBox(height: 12),
          ],
          if (workflow.requirements.isNotEmpty) ...[
            _MiniHeading(text: 'What you need'),
            BulletList(
                items: workflow.requirements,
                icon: Icons.checklist_rounded,
                color: toneColor(context, 'success')),
            const SizedBox(height: 12),
          ],
          if (workflow.steps.isNotEmpty) ...[
            _MiniHeading(text: 'Official steps'),
            for (var i = 0; i < workflow.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(8)),
                      child: Text('${i + 1}',
                          style: TextStyle(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (workflow.steps[i].title.trim().isNotEmpty)
                            Text(workflow.steps[i].title.trim(),
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(workflow.steps[i].body.trim(),
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(height: 1.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if ((workflow.officialUrl ?? '').trim().isNotEmpty)
            ExternalLinkButton(
                url: workflow.officialUrl,
                label: workflow.officialLabel ?? 'Open official page'),
        ],
      ),
    );
  }
}

class _MiniHeading extends StatelessWidget {
  const _MiniHeading({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(fontWeight: FontWeight.w800)),
    );
  }
}

// --------------------------------------------------------------------------- driver library

class DriverLibraryScreen extends ConsumerStatefulWidget {
  const DriverLibraryScreen({super.key});

  @override
  ConsumerState<DriverLibraryScreen> createState() =>
      _DriverLibraryScreenState();
}

class _DriverLibraryScreenState extends ConsumerState<DriverLibraryScreen> {
  final _search = TextEditingController();
  String _query = '';
  int _segment = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drivers = ref.watch(driversProvider);
    final tools = ref.watch(toolsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Drivers & tools')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  children: [
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(
                            value: 0,
                            label: Text('USB & ADB drivers'),
                            icon: Icon(Icons.usb_rounded, size: 18)),
                        ButtonSegment(
                            value: 1,
                            label: Text('Servicing tools'),
                            icon: Icon(Icons.handyman_outlined, size: 18)),
                      ],
                      selected: {_segment},
                      onSelectionChanged: (s) =>
                          setState(() => _segment = s.first),
                    ),
                    const SizedBox(height: 10),
                    SearchInput(
                      controller: _search,
                      hint: _segment == 0
                          ? 'Search driver, vendor, OS...'
                          : 'Search servicing tool, vendor, platform...',
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _segment == 0
                ? AsyncView(
                    value: drivers,
                    onRetry: () => ref.invalidate(driversProvider),
                    builder: (all) {
                      final q = _query.trim().toLowerCase();
                      final filtered = all.where((d) {
                        if (q.isEmpty) return true;
                        return d.name.toLowerCase().contains(q) ||
                            d.category.toLowerCase().contains(q) ||
                            (d.vendor ?? '').toLowerCase().contains(q) ||
                            d.supportedOs
                                .any((o) => o.toLowerCase().contains(q));
                      }).toList();
                      final categories = <String>[];
                      for (final d in filtered) {
                        if (!categories.contains(d.category)) {
                          categories.add(d.category);
                        }
                      }
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 960),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Callout(
                                    tone: 'info',
                                    icon: Icons.info_outline_rounded,
                                    title:
                                        'Drivers are installed on the workstation',
                                    text:
                                        'Android phones do not install desktop USB drivers. Each entry explains what the driver is for and links to the vendor\'s official download page. Only use official vendor or Google USB Driver packages.',
                                  ),
                                  const SizedBox(height: 8),
                                  if (filtered.isEmpty)
                                    const EmptyState(
                                        icon: Icons.search_off_rounded,
                                        title: 'No drivers match',
                                        message:
                                            'Try Google, Qualcomm, MediaTek, Samsung or another vendor name.')
                                  else
                                    for (final c in categories) ...[
                                      SectionHeader(
                                          title: FmtTitle.of(c),
                                          subtitle:
                                              '${filtered.where((d) => d.category == c).length} driver(s)',
                                          padding: const EdgeInsets.only(
                                              top: 12, bottom: 6)),
                                      for (final d in filtered
                                          .where((x) => x.category == c)) ...[
                                        _DriverCard(driver: d),
                                        const SizedBox(height: 8),
                                      ],
                                    ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  )
                : AsyncView(
                    value: tools,
                    onRetry: () => ref.invalidate(toolsProvider),
                    builder: (all) {
                      final q = _query.trim().toLowerCase();
                      final filtered = all.where((t) {
                        if (q.isEmpty) return true;
                        return t.name.toLowerCase().contains(q) ||
                            (t.vendor ?? '').toLowerCase().contains(q) ||
                            (t.category ?? '').toLowerCase().contains(q) ||
                            t.platforms.any((p) => p.toLowerCase().contains(q));
                      }).toList();
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 960),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Callout(
                                    tone: 'warning',
                                    icon: Icons.gpp_maybe_outlined,
                                    title: 'Compatibility reference only',
                                    text:
                                        'Phone Master Pro does not bundle, download, run or automate these tools. Listings explain which platforms they target and link to the vendor\'s official page. Use only tools obtained through authorised channels.',
                                  ),
                                  const SizedBox(height: 8),
                                  if (filtered.isEmpty)
                                    const EmptyState(
                                        icon: Icons.search_off_rounded,
                                        title: 'No tools match',
                                        message:
                                            'Try Odin, SP Flash Tool, QFIL, EDL or a platform name.')
                                  else
                                    for (final t in filtered) ...[
                                      _ToolCard(tool: t),
                                      const SizedBox(height: 8),
                                    ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Tiny helper so section titles read naturally without pulling in extra state.
class FmtTitle {
  static String of(String raw) => raw
      .replaceAll('_', ' ')
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
}

class _DriverCard extends StatelessWidget {
  const _DriverCard({required this.driver});
  final Driver driver;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.only(left: 4, right: 4),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        leading: IconBadge(
            icon: Icons.usb_rounded, color: toneColor(context, 'info')),
        title: Text(driver.name,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
              [
                if ((driver.vendor ?? '').isNotEmpty) driver.vendor!,
                FmtTitle.of(driver.category)
              ].join(' - '),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ),
        children: [
          if (driver.supportedOs.isNotEmpty) ...[
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final os in driver.supportedOs)
                Pill(os, tone: 'neutral', icon: Icons.computer_rounded)
            ]),
            const SizedBox(height: 10),
          ],
          if ((driver.description ?? '').trim().isNotEmpty) ...[
            Text(driver.description!.trim(),
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.5)),
            const SizedBox(height: 10),
          ],
          if (driver.installationSteps.isNotEmpty) ...[
            _MiniHeading(text: 'Installation steps'),
            BulletList(items: driver.installationSteps, numbered: true),
            const SizedBox(height: 10),
          ],
          if ((driver.compatibility ?? '').trim().isNotEmpty) ...[
            _MiniHeading(text: 'Compatibility'),
            Text(driver.compatibility!.trim(),
                style: theme.textTheme.bodySmall?.copyWith(height: 1.5)),
            const SizedBox(height: 10),
          ],
          if (driver.troubleshooting.isNotEmpty) ...[
            _MiniHeading(text: 'Troubleshooting'),
            BulletList(
                items: driver.troubleshooting,
                icon: Icons.build_outlined,
                color: toneColor(context, 'warning')),
            const SizedBox(height: 10),
          ],
          if (driver.androidInstallable) ...[
            const Pill(
                'Has an Android-side companion app - optional, install from official store only',
                tone: 'info'),
            const SizedBox(height: 10),
          ],
          ExternalLinkButton(
              url: driver.officialUrl, label: 'Open official driver page'),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool});
  final ServicingTool tool;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconBadge(icon: Icons.handyman_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tool.name,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if ((tool.vendor ?? '').isNotEmpty) tool.vendor!,
                        if ((tool.category ?? '').isNotEmpty)
                          FmtTitle.of(tool.category!)
                      ].join(' - '),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (tool.authorizedChannelsOnly)
                const Pill('Authorised channels only', tone: 'warning'),
            ],
          ),
          if ((tool.description ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(tool.description!.trim(),
                style: theme.textTheme.bodySmall?.copyWith(height: 1.5)),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in tool.platforms)
                Pill(p, tone: 'neutral', icon: Icons.devices_other_rounded),
              if ((tool.license ?? '').isNotEmpty)
                Pill(tool.license!, tone: 'info'),
            ],
          ),
          if ((tool.notes ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Callout(
                tone: 'warning',
                icon: Icons.info_outline_rounded,
                text: tool.notes!.trim()),
          ],
          const SizedBox(height: 10),
          ExternalLinkButton(
              url: tool.officialUrl, label: 'Official tool page'),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------------- fault codes

class FaultCodesScreen extends ConsumerStatefulWidget {
  const FaultCodesScreen({super.key});

  @override
  ConsumerState<FaultCodesScreen> createState() => _FaultCodesScreenState();
}

class _FaultCodesScreenState extends ConsumerState<FaultCodesScreen> {
  final _search = TextEditingController();
  String _query = '';
  String _brand = 'All';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _severityLabel(String s) {
    switch (s) {
      case 'critical':
        return 'Critical';
      case 'high':
        return 'High';
      case 'medium':
        return 'Medium';
      case 'low':
        return 'Low';
      default:
        return s.isEmpty ? 'Info' : FmtTitle.of(s);
    }
  }

  String _severityTone(String s) {
    switch (s) {
      case 'critical':
      case 'high':
        return 'error';
      case 'medium':
        return 'warning';
      case 'low':
        return 'info';
      default:
        return 'neutral';
    }
  }

  @override
  Widget build(BuildContext context) {
    final codes = ref.watch(faultCodesProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Fault codes')),
      body: AsyncView(
        value: codes,
        onRetry: () => ref.invalidate(faultCodesProvider),
        builder: (all) {
          final brands = <String>{for (final c in all) c.brandName}.toList()
            ..sort();
          final q = _query.trim().toLowerCase();
          final filtered = all.where((c) {
            if (_brand != 'All' && c.brandName != _brand) return false;
            if (q.isEmpty) return true;
            return c.code.toLowerCase().contains(q) ||
                c.brandName.toLowerCase().contains(q) ||
                (c.description ?? '').toLowerCase().contains(q) ||
                c.causes.any((x) => x.toLowerCase().contains(q)) ||
                (c.resolution ?? '').toLowerCase().contains(q);
          }).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Callout(
                        tone: 'info',
                        icon: Icons.report_problem_outlined,
                        title: 'Codes are clues, not conclusions',
                        text:
                            'A fault code tells you where to look next. Confirm with measurements and known-good parts before replacing anything.',
                      ),
                      const SizedBox(height: 12),
                      SearchInput(
                          controller: _search,
                          hint: 'Search code, brand, cause or resolution...',
                          onChanged: (v) => setState(() => _query = v)),
                      const SizedBox(height: 10),
                      FilterStrip(
                          options: ['All', ...brands],
                          selected: _brand,
                          onSelected: (v) => setState(() => _brand = v)),
                      const SizedBox(height: 8),
                      if (filtered.isEmpty)
                        const EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No fault codes match',
                            message:
                                'Try another code such as AUTH, FRP, dm-verity or a brand filter.')
                      else
                        for (final c in filtered) ...[
                          AppCard(
                            padding: const EdgeInsets.only(left: 4, right: 4),
                            child: ExpansionTile(
                              shape: const Border(),
                              collapsedShape: const Border(),
                              tilePadding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              childrenPadding:
                                  const EdgeInsets.fromLTRB(16, 0, 16, 14),
                              leading: IconBadge(
                                  icon: Icons.error_outline_rounded,
                                  color: toneColor(
                                      context, _severityTone(c.severity)),
                                  size: 40),
                              title: Row(
                                children: [
                                  Expanded(
                                      child: Text(c.code,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  fontFamily: 'monospace'))),
                                  Pill(_severityLabel(c.severity),
                                      tone: _severityTone(c.severity)),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                    '${c.brandName}${(c.category ?? '').isNotEmpty ? ' - ${FmtTitle.of(c.category!)}' : ''}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme
                                            .colorScheme.onSurfaceVariant)),
                              ),
                              children: [
                                if ((c.description ?? '')
                                    .trim()
                                    .isNotEmpty) ...[
                                  Text(c.description!.trim(),
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(height: 1.5)),
                                  const SizedBox(height: 12),
                                ],
                                if (c.causes.isNotEmpty) ...[
                                  _MiniHeading(text: 'Likely causes'),
                                  BulletList(
                                      items: c.causes,
                                      icon: Icons.help_outline_rounded,
                                      color: toneColor(context, 'warning')),
                                  const SizedBox(height: 12),
                                ],
                                if ((c.resolution ?? '').trim().isNotEmpty) ...[
                                  _MiniHeading(text: 'Resolution path'),
                                  Text(c.resolution!.trim(),
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(height: 1.55)),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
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
