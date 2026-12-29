import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/formatters.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/workshop_models.dart';
import '../../state/data_providers.dart';
import '../../state/recovery_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/workstation_workflow.dart';

String outcomeTone(String? level) {
  switch ((level ?? '').toLowerCase()) {
    case 'destructive':
    case 'critical':
    case 'danger':
      return 'error';
    case 'caution':
    case 'warning':
      return 'warning';
    case 'success':
    case 'ok':
      return 'success';
    default:
      return 'info';
  }
}

// --------------------------------------------------------------------------- assistant (procedure overview)

class RecoveryAssistantScreen extends ConsumerWidget {
  const RecoveryAssistantScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(procedureBySlugProvider(slug));
    final categories = ref.watch(diagnosticCategoriesProvider).valueOrNull ??
        const <DiagnosticCategory>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recovery assistant'),
        actions: [FavoriteButton(entityType: 'diagnostic', entityId: slug)],
      ),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(procedureBySlugProvider(slug)),
        builder: (p) {
          if (p == null) {
            return const EmptyState(
              icon: Icons.troubleshoot_rounded,
              title: 'Procedure not found',
              message:
                  'This diagnostic procedure is not in the local catalog. Go back and choose another symptom, or sync to refresh the catalog.',
            );
          }
          final theme = Theme.of(context);
          final category =
              categories.where((c) => c.id == p.categoryId).toList();
          final flashOutcomes = p.decisionTree.nodes.values
              .where((n) => n.isOutcome && n.requiresFlash)
              .length;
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
                          if (category.isNotEmpty)
                            Text(category.first.name.toUpperCase(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8)),
                          const SizedBox(height: 4),
                          Text(p.title,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Pill(
                                  '${p.difficulty.isEmpty ? 'standard' : p.difficulty} difficulty',
                                  tone: difficultyTone(p.difficulty),
                                  icon: Icons.speed_rounded),
                              Pill(
                                  '${p.decisionTree.nodes.length} decision nodes',
                                  tone: 'neutral',
                                  icon: Icons.account_tree_outlined),
                              if (flashOutcomes > 0)
                                Pill(
                                    '$flashOutcomes workstation-flash outcome(s), gated',
                                    tone: 'warning',
                                    icon: Icons.gpp_maybe_outlined),
                            ],
                          ),
                          if ((p.summary ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(p.summary!.trim(),
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(height: 1.5)),
                          ],
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () =>
                                context.push(Routes.recoverySession(p.slug)),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Start guided diagnosis'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Callout(
                      tone: 'info',
                      icon: Icons.health_and_safety_outlined,
                      title: 'How the assistant keeps the diagnosis safe',
                      text:
                          'It asks about symptoms one step at a time. Advice to flash or reinstall firmware is only reachable after the basic-checks safety checkpoint has been confirmed, and flashing itself is a workstation workflow - never an action in this app.',
                    ),
                    if (p.redFlags.isNotEmpty) ...[
                      const SectionHeader(
                          title: 'Red flags - escalate or stop'),
                      Callout(
                          tone: 'error',
                          icon: Icons.report_outlined,
                          title: 'Seek specialist service if you see',
                          text: p.redFlags.join('\n')),
                    ],
                    if (p.possibleCauses.isNotEmpty) ...[
                      const SectionHeader(title: 'Possible causes'),
                      AppCard(
                          child: BulletList(
                              items: p.possibleCauses,
                              icon: Icons.help_outline_rounded,
                              color: toneColor(context, 'info'))),
                    ],
                    if (p.initialChecks.isNotEmpty) ...[
                      const SectionHeader(
                          title: 'Initial checks before anything invasive'),
                      AppCard(
                          child: BulletList(
                              items: p.initialChecks, numbered: true)),
                    ],
                    if (p.risks.isNotEmpty) ...[
                      const SectionHeader(title: 'Risks to respect'),
                      AppCard(
                          child: BulletList(
                              items: p.risks,
                              icon: Icons.warning_amber_rounded,
                              color: toneColor(context, 'warning'))),
                    ],
                    if (p.requiredTools.isNotEmpty) ...[
                      const SectionHeader(title: 'Tools you may need'),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in p.requiredTools)
                            Pill(t,
                                tone: 'neutral', icon: Icons.handyman_outlined)
                        ],
                      ),
                    ],
                    if (p.diagnosticSteps.isNotEmpty) ...[
                      const SectionHeader(title: 'Diagnostic steps'),
                      AppCard(
                          child: BulletList(
                              items: p.diagnosticSteps, numbered: true)),
                    ],
                    if (p.softwareSteps.isNotEmpty) ...[
                      const SectionHeader(title: 'Software-side steps'),
                      AppCard(
                          child: BulletList(
                              items: p.softwareSteps,
                              numbered: true,
                              icon: Icons.code_rounded,
                              color: toneColor(context, 'info'))),
                    ],
                    if (p.hardwareSteps.isNotEmpty) ...[
                      const SectionHeader(title: 'Hardware-side steps'),
                      AppCard(
                          child: BulletList(
                              items: p.hardwareSteps,
                              numbered: true,
                              icon: Icons.build_outlined,
                              color: toneColor(context, 'warning'))),
                    ],
                    if (p.nextSteps.isNotEmpty) ...[
                      const SectionHeader(title: 'Next steps after diagnosis'),
                      AppCard(
                          child: BulletList(
                              items: p.nextSteps,
                              icon: Icons.arrow_forward_rounded,
                              color: toneColor(context, 'success'))),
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

// --------------------------------------------------------------------------- live session

class RecoverySessionScreen extends ConsumerWidget {
  const RecoverySessionScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(recoveryControllerProvider(slug));
    final controller = ref.read(recoveryControllerProvider(slug).notifier);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Guided diagnosis'),
        actions: [
          if (state.procedure != null)
            IconButton(
              tooltip: 'Restart session',
              onPressed: state.finished
                  ? controller.restart
                  : () async {
                      final ok = await showConfirmDialog(context,
                          title: 'Restart this session?',
                          message: 'Your answers so far will be discarded.',
                          confirmLabel: 'Restart',
                          destructive: true);
                      if (ok) controller.restart();
                    },
              icon: const Icon(Icons.restart_alt_rounded),
            ),
        ],
      ),
      body: state.loading
          ? const LoadingView(label: 'Preparing decision tree...')
          : state.loadError != null
              ? ErrorView(
                  title: 'Cannot run this procedure',
                  message: state.loadError!,
                  onRetry: () {
                    ref.invalidate(procedureBySlugProvider(slug));
                    ref.invalidate(recoveryControllerProvider(slug));
                  },
                )
              : _SessionBody(
                  slug: slug,
                  state: state,
                  controller: controller,
                  theme: theme),
    );
  }
}

class _SessionBody extends StatelessWidget {
  const _SessionBody(
      {required this.slug,
      required this.state,
      required this.controller,
      required this.theme});

  final String slug;
  final RecoveryState state;
  final RecoveryController controller;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final procedure = state.procedure!;
    final node = state.currentNode;
    if (node == null) {
      return const EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Decision node missing',
          message:
              'The decision tree references a node that does not exist. Restart the session or pick another procedure.');
    }
    final isGate = node.isQuestion && (node.checkpoint ?? '').isNotEmpty;
    return ListView(
      children: [
        PageBody(
          maxWidth: 860,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                      child: Text(procedure.title,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800))),
                  Pill(
                      state.finished
                          ? 'Result'
                          : 'Step ${state.answers.length + 1}',
                      tone: state.finished ? 'success' : 'primary'),
                ],
              ),
              const SizedBox(height: 8),
              // Only a determinate bar once the walk is complete: no animated "fake progress"
              // while the app is simply waiting for the technician to choose an answer.
              if (state.finished) ...[
                LinearProgressIndicator(
                  value: 1,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              if (state.passedCheckpoint)
                Callout(
                  tone: 'success',
                  icon: Icons.health_and_safety_outlined,
                  title: state.answers.isEmpty && isGate
                      ? 'Safety checkpoint'
                      : 'Basic checks checkpoint passed',
                  text: state.answers.isEmpty && isGate
                      ? 'This procedure starts with a safety checkpoint: confirm the non-destructive checks before the assistant continues. Software or flashing advice is only offered after you confirm.'
                      : 'Software or firmware recommendations below were reached only after the safety checkpoint was confirmed.',
                )
              else
                const Callout(
                  tone: 'warning',
                  icon: Icons.health_and_safety_outlined,
                  title: 'Safety checkpoint pending',
                  text:
                      'Flashing or destructive recommendations stay locked until the basic checks checkpoint is completed.',
                ),
              const SizedBox(height: 12),
              if (!state.finished && node.isQuestion) ...[
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isGate)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Pill('Safety checkpoint: ${node.checkpoint}',
                              tone: 'warning',
                              icon: Icons.verified_user_outlined),
                        ),
                      Text(
                          node.text ??
                              'Choose the option that matches what you observe:',
                          style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              height: 1.3,
                              letterSpacing: -0.2)),
                      if ((node.help ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Callout(
                            tone: 'info',
                            icon: Icons.lightbulb_outline_rounded,
                            text: node.help!.trim()),
                      ],
                      const SizedBox(height: 14),
                      for (var i = 0; i < node.options.length; i++) ...[
                        _OptionButton(
                            label: node.options[i].label,
                            index: i,
                            onTap: () => controller.answer(i)),
                        if (i != node.options.length - 1)
                          const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
              ] else if (state.finished) ...[
                _InlineOutcome(
                    slug: slug,
                    state: state,
                    controller: controller,
                    node: node),
              ],
              if (state.answers.isNotEmpty) ...[
                const SizedBox(height: 12),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    leading: const Icon(Icons.history_rounded),
                    title: Text('Your answers (${state.answers.length})',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    children: [
                      for (var i = 0; i < state.answers.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  '${i + 1}. ${state.answers[i].question.isEmpty ? state.answers[i].nodeId : state.answers[i].question}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant)),
                              const SizedBox(height: 2),
                              Text(state.answers[i].option,
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                            ],
                          ),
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
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton(
      {required this.label, required this.index, required this.onTap});

  final String label;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primary.withOpacity(index == 0 ? 0.12 : 0.05),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: scheme.primary.withOpacity(index == 0 ? 0.5 : 0.22)),
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: scheme.primary.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(8)),
                child: Text(String.fromCharCode(65 + index),
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                        fontSize: 12.5)),
              ),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(label,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, height: 1.35))),
              Icon(Icons.chevron_right_rounded, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineOutcome extends StatelessWidget {
  const _InlineOutcome(
      {required this.slug,
      required this.state,
      required this.controller,
      required this.node});

  final String slug;
  final RecoveryState state;
  final RecoveryController controller;
  final DecisionNode node;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = state.flashBlocked ? 'error' : outcomeTone(node.level);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.flashBlocked)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Callout(
              tone: 'error',
              icon: Icons.gpp_bad_outlined,
              title: 'Blocked by the safety checkpoint',
              text:
                  'This outcome would normally recommend flashing, but the basic-checks checkpoint was not confirmed. The recommendation is withheld. Restart the session and complete the checkpoint first.',
            ),
          )
        else ...[
          AppCard(
            borderColor: toneColor(context, tone).withOpacity(0.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconBadge(
                      icon: node.requiresFlash
                          ? Icons.desktop_windows_rounded
                          : Icons.task_alt_rounded,
                      color: toneColor(context, tone),
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('DIAGNOSTIC OUTCOME',
                              style: theme.textTheme.labelSmall?.copyWith(
                                  color: toneColor(context, tone),
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8)),
                          const SizedBox(height: 2),
                          Text(node.title ?? 'Outcome',
                              style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800, height: 1.25)),
                        ],
                      ),
                    ),
                  ],
                ),
                if ((node.summary ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(node.summary!.trim(),
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.5)),
                ],
                if (node.actions.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text('What to do next',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  BulletList(items: node.actions, numbered: true),
                ],
                if (node.warnings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final w in node.warnings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Callout(
                          tone: 'warning',
                          icon: Icons.warning_amber_rounded,
                          text: w),
                    ),
                ],
                if (node.nextSteps.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Then',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  BulletList(
                      items: node.nextSteps,
                      icon: Icons.arrow_forward_rounded,
                      color: toneColor(context, 'success')),
                ],
              ],
            ),
          ),
          if (node.requiresFlash) ...[
            const SizedBox(height: 12),
            const Callout(
              tone: 'warning',
              icon: Icons.desktop_windows_rounded,
              title: 'Firmware restore is a workstation workflow',
              text:
                  'This outcome points to a firmware restore. Open the result screen for the step-by-step workstation procedure; Phone Master Pro will not flash the phone.',
            ),
          ],
        ],
        const SizedBox(height: 14),
        if (state.savedSessionId != null)
          FilledButton.icon(
            onPressed: () => context
                .pushReplacement(Routes.recoveryResult(state.savedSessionId!)),
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('View result & next steps'),
          )
        else
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('Saving this session to local history...',
                textAlign: TextAlign.center),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: controller.restart,
          icon: const Icon(Icons.restart_alt_rounded),
          label: const Text('Run this diagnosis again'),
        ),
        TextButton.icon(
          onPressed: () => context.pushReplacement(Routes.recovery(slug)),
          icon: const Icon(Icons.article_outlined),
          label: const Text('Back to procedure overview'),
        ),
      ],
    );
  }
}

// --------------------------------------------------------------------------- saved result

class RecoveryResultScreen extends ConsumerWidget {
  const RecoveryResultScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(diagnosticSessionByIdProvider(sessionId));
    return Scaffold(
      appBar: AppBar(title: const Text('Diagnostic result')),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(diagnosticSessionByIdProvider(sessionId)),
        builder: (session) {
          if (session == null) {
            return EmptyState(
              icon: Icons.history_toggle_off_rounded,
              title: 'Session not found on this phone',
              message:
                  'Diagnostic sessions are saved locally on the device that ran them and are not uploaded to the server. The session may have been removed from this workspace.',
              actionLabel: 'Open devices & diagnostics',
              onAction: () => context.go(Routes.devices),
            );
          }
          return _ResultBody(session: session);
        },
      ),
    );
  }
}

class _ResultBody extends ConsumerWidget {
  const _ResultBody({required this.session});

  final DiagnosticSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tone = session.flashBlocked
        ? 'error'
        : (session.requiresFlash ? 'warning' : 'success');
    return ListView(
      children: [
        PageBody(
          maxWidth: 900,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                borderColor: toneColor(context, tone).withOpacity(0.5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: session.requiresFlash
                              ? Icons.desktop_windows_rounded
                              : Icons.task_alt_rounded,
                          color: toneColor(context, tone),
                          size: 46,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(session.procedureTitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(session.outcomeTitle ?? 'Outcome',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      height: 1.25)),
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
                        if (session.flashBlocked)
                          const Pill('Blocked by safety checkpoint',
                              tone: 'error', icon: Icons.gpp_bad_outlined)
                        else if (session.requiresFlash)
                          const Pill('Workstation firmware workflow',
                              tone: 'warning',
                              icon: Icons.desktop_windows_rounded)
                        else
                          const Pill('No flashing required',
                              tone: 'success',
                              icon: Icons.verified_user_outlined),
                        Pill(Fmt.dateTime(session.createdAt),
                            tone: 'neutral', icon: Icons.schedule_rounded),
                        const Pill('Saved on this phone only',
                            tone: 'neutral', icon: Icons.lock_outline_rounded),
                      ],
                    ),
                    if ((session.outcomeSummary ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(session.outcomeSummary!.trim(),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(height: 1.5)),
                    ],
                  ],
                ),
              ),
              if (session.flashBlocked) ...[
                const SizedBox(height: 12),
                const Callout(
                  tone: 'error',
                  icon: Icons.gpp_bad_outlined,
                  title: 'Firmware recommendation withheld',
                  text:
                      'This outcome requires flashing, but the basic-checks safety checkpoint was not confirmed, so the assistant blocked it. Run the procedure again and complete the checkpoint first.',
                ),
              ],
              if (session.requiresFlash && !session.flashBlocked) ...[
                const SizedBox(height: 12),
                const WorkstationWorkflowCard(),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => context.push(Routes.flashing),
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: const Text(
                      'Open flashing center for firmware records & rules'),
                ),
              ],
              if (!session.requiresFlash && !session.flashBlocked) ...[
                const SizedBox(height: 12),
                const Callout(
                  tone: 'success',
                  icon: Icons.task_alt_rounded,
                  title: 'No flashing needed for this path',
                  text:
                      'Follow the actions listed in the session. If the symptom changes or gets worse, run another diagnostic from the Recovery tab.',
                ),
              ],
              if (session.answers.isNotEmpty) ...[
                const SectionHeader(title: 'How this result was reached'),
                AppCard(
                  child: Column(
                    children: [
                      for (var i = 0; i < session.answers.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                    color: theme.colorScheme.primary
                                        .withOpacity(0.16),
                                    borderRadius: BorderRadius.circular(7)),
                                child: Text('${i + 1}',
                                    style: TextStyle(
                                        color: theme.colorScheme.primary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ((session.answers[i]['question'] ?? '')
                                                  as String)
                                              .isEmpty
                                          ? 'Question'
                                          : session.answers[i]['question']
                                              as String,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                        (session.answers[i]['answer'] ?? '')
                                            .toString(),
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => context.push(Routes.jobEditFor(
                    issue: session.procedureTitle,
                    diagnosis:
                        '${session.outcomeTitle ?? ''}${(session.outcomeSummary ?? '').isEmpty ? '' : '\n${session.outcomeSummary}'}')),
                icon: const Icon(Icons.assignment_add),
                label: const Text('Create repair job from this result'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () =>
                    context.push(Routes.recoverySession(session.procedureSlug)),
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text('Run this diagnosis again'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () =>
                    context.push(Routes.recovery(session.procedureSlug)),
                icon: const Icon(Icons.article_outlined),
                label: const Text('View procedure overview'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
