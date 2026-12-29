import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/auth_controller.dart';
import '../state/core_providers.dart';
import '../state/data_providers.dart';
import '../state/sync_controller.dart';

/// Centered, width-constrained scroll/page body used by every screen.
class PageBody extends StatelessWidget {
  const PageBody(
      {super.key, required this.child, this.maxWidth = 1040, this.padding});

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding ?? const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: child,
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(
      {super.key,
      required this.title,
      this.subtitle,
      this.action,
      this.padding});

  final String title;
  final String? subtitle;
  final Widget? action;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding ?? const EdgeInsets.only(top: 8, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800, letterSpacing: -0.2)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                ],
              ],
            ),
          ),
          if (action != null)
            Padding(padding: const EdgeInsets.only(left: 8), child: action!),
        ],
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
    this.margin = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = Padding(padding: padding, child: child);
    return Padding(
      padding: margin,
      child: Material(
        color: color ?? scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
              color: borderColor ?? scheme.outlineVariant.withOpacity(0.7)),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}

Color toneColor(BuildContext context, String tone) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final t = tone.toLowerCase();
  if (t == 'success' ||
      t == 'verified' ||
      t == 'low' ||
      t == 'safe' ||
      t == 'done' ||
      t == 'stable') {
    return dark ? const Color(0xFF34D399) : const Color(0xFF047857);
  }
  if (t == 'warning' || t == 'medium' || t == 'unverified' || t == 'caution') {
    return dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  }
  if (t == 'error' ||
      t == 'critical' ||
      t == 'high' ||
      t == 'blocked' ||
      t == 'unsafe') {
    return dark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
  }
  if (t == 'info' || t == 'notice') {
    return dark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1);
  }
  if (t == 'primary') {
    return Theme.of(context).colorScheme.primary;
  }
  return dark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
}

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.tone, this.color, this.icon});

  final String label;
  final String? tone;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = color ?? toneColor(context, tone ?? 'neutral');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withOpacity(0.14),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: c.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: c),
            const SizedBox(width: 4)
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: c,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1),
            ),
          ),
        ],
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.6)),
            if (label != null) ...[
              const SizedBox(height: 12),
              Text(label!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView(
      {super.key,
      required this.message,
      this.onRetry,
      this.title = 'Something went wrong'});

  final String message;
  final VoidCallback? onRetry;
  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 40, color: scheme.error),
              const SizedBox(height: 10),
              Text(title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(message,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant)),
              if (onRetry != null) ...[
                const SizedBox(height: 14),
                OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(
      {super.key,
      required this.icon,
      required this.title,
      required this.message,
      this.actionLabel,
      this.onAction});

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: scheme.primary.withOpacity(0.12),
                    shape: BoxShape.circle),
                child: Icon(icon, size: 30, color: scheme.primary),
              ),
              const SizedBox(height: 12),
              Text(title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(message,
                  textAlign: TextAlign.center,
                  style:
                      TextStyle(color: scheme.onSurfaceVariant, height: 1.4)),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                    onPressed: onAction,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Standard loading / error / data switch for an [AsyncValue].
class AsyncView<T> extends StatelessWidget {
  const AsyncView(
      {super.key,
      required this.value,
      required this.builder,
      this.onRetry,
      this.loadingLabel});

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  final String? loadingLabel;

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () => LoadingView(label: loadingLabel),
      error: (e, _) => ErrorView(message: '$e', onRetry: onRetry),
      data: builder,
    );
  }
}

/// One column on phones, two or more when there is room. Children keep their natural height.
class ResponsiveWrap extends StatelessWidget {
  const ResponsiveWrap(
      {super.key,
      required this.children,
      this.minItemWidth = 330,
      this.spacing = 10});

  final List<Widget> children;
  final double minItemWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final columns = maxW >= minItemWidth * 2 + spacing
            ? (maxW / (minItemWidth + spacing)).floor().clamp(1, 3)
            : 1;
        final w = (maxW - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final c in children) SizedBox(width: w, child: c)],
        );
      },
    );
  }
}

String difficultyTone(String difficulty) {
  switch (difficulty.toLowerCase()) {
    case 'easy':
    case 'beginner':
      return 'success';
    case 'medium':
    case 'moderate':
      return 'warning';
    case 'hard':
    case 'advanced':
    case 'expert':
      return 'error';
    default:
      return 'info';
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(
      {super.key,
      required this.label,
      required this.value,
      this.selectable = false,
      this.valueColor});

  final String label;
  final String value;
  final bool selectable;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 128,
            child: Text(label,
                style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: selectable
                ? SelectableText(value,
                    style:
                        theme.textTheme.bodyMedium?.copyWith(color: valueColor))
                : Text(value,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: valueColor, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

class BulletList extends StatelessWidget {
  const BulletList(
      {super.key,
      required this.items,
      this.icon = Icons.check_circle_outline_rounded,
      this.color,
      this.numbered = false});

  final List<String> items;
  final IconData icon;
  final Color? color;
  final bool numbered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.primary;
    if (items.isEmpty) {
      return Text('None recorded.',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (numbered)
                  Container(
                    width: 22,
                    height: 22,
                    margin: const EdgeInsets.only(top: 1, right: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: c.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(6)),
                    child: Text('${i + 1}',
                        style: TextStyle(
                            color: c,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800)),
                  )
                else
                  Padding(
                      padding: const EdgeInsets.only(top: 2, right: 8),
                      child: Icon(icon, size: 17, color: c)),
                Expanded(
                    child: Text(items[i],
                        style:
                            theme.textTheme.bodyMedium?.copyWith(height: 1.4))),
              ],
            ),
          ),
      ],
    );
  }
}

class Callout extends StatelessWidget {
  const Callout(
      {super.key,
      required this.text,
      this.tone = 'info',
      this.icon,
      this.title});

  final String text;
  final String tone;
  final IconData? icon;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final c = toneColor(context, tone);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withOpacity(0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? Icons.info_outline_rounded, size: 19, color: c),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(title!,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w800, color: c)),
                  const SizedBox(height: 2),
                ],
                Text(text,
                    style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.45, color: theme.colorScheme.onSurface)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, this.color, this.size = 42});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          color: c.withOpacity(0.14),
          borderRadius: BorderRadius.circular(size * 0.3)),
      child: Icon(icon, color: c, size: size * 0.52),
    );
  }
}

/// Settings / navigation row with a leading icon, title, optional subtitle and trailing widget.
class ActionTile extends StatelessWidget {
  const ActionTile(
      {super.key,
      required this.icon,
      required this.title,
      this.subtitle,
      this.trailing,
      this.onTap,
      this.iconColor});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            IconBadge(icon: icon, color: iconColor, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                (onTap == null
                    ? const SizedBox.shrink()
                    : Icon(Icons.chevron_right_rounded,
                        color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

class SearchInput extends StatelessWidget {
  const SearchInput(
      {super.key,
      required this.controller,
      required this.hint,
      required this.onChanged,
      this.onClear});

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  controller.clear();
                  onChanged('');
                  onClear?.call();
                },
              ),
      ),
    );
  }
}

/// Horizontal single-choice filter chip strip.
class FilterStrip extends StatelessWidget {
  const FilterStrip(
      {super.key,
      required this.options,
      required this.selected,
      required this.onSelected,
      this.labelOf});

  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;
  final String Function(String)? labelOf;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(labelOf?.call(o) ?? o),
                selected: selected == o,
                onSelected: (_) => onSelected(o),
              ),
            ),
        ],
      ),
    );
  }
}

void showAppSnack(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: error ? const Color(0xFF7F1D1D) : null,
      content: Row(
        children: [
          Icon(
              error
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 18,
              color: Colors.white),
          const SizedBox(width: 8),
          Expanded(child: Text(message)),
        ],
      ),
    ));
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel')),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error)
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return res ?? false;
}

/// Opens an http(s) link in the external browser. Never throws; returns an error message on failure.
Future<String?> launchExternalUrl(String? url) async {
  final text = url?.trim() ?? '';
  final uri = Uri.tryParse(text);
  if (uri == null ||
      !(uri.scheme == 'http' || uri.scheme == 'https') ||
      uri.host.isEmpty) {
    return 'This record has no valid web link.';
  }
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) return 'No browser is available to open the link.';
    return null;
  } catch (e) {
    return 'Could not open the link: $e';
  }
}

/// Compact metric tile used on dashboards and detail pages.
class StatTile extends StatelessWidget {
  const StatTile(
      {super.key,
      required this.label,
      required this.value,
      this.icon,
      this.tone,
      this.onTap});

  final String label;
  final String value;
  final IconData? icon;
  final String? tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        tone == null ? theme.colorScheme.primary : toneColor(context, tone!);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          if (icon != null) ...[
            IconBadge(icon: icon!, color: color, size: 36),
            const SizedBox(width: 10)
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(value,
                    style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: color,
                        height: 1.1)),
                const SizedBox(height: 2),
                Text(label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Small "open in browser" button with snack feedback.
class ExternalLinkButton extends StatelessWidget {
  const ExternalLinkButton(
      {super.key,
      required this.url,
      this.label = 'Open official page',
      this.icon = Icons.open_in_new_rounded});

  final String? url;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () async {
        final err = await launchExternalUrl(url);
        if (err != null && context.mounted) {
          showAppSnack(context, err, error: true);
        }
      },
      icon: Icon(icon, size: 18),
      label: Text(label, overflow: TextOverflow.ellipsis),
    );
  }
}

/// App mark: gradient tile with a phone and diagnostic pulse.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF22D3EE), Color(0xFF0E7490), Color(0xFF1E1B4B)],
        ),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF22D3EE).withOpacity(0.25),
              blurRadius: size * 0.3,
              offset: Offset(0, size * 0.08))
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.smartphone_rounded,
              color: Colors.white.withOpacity(0.92), size: size * 0.5),
          Positioned(
            right: size * 0.16,
            bottom: size * 0.16,
            child: Container(
              width: size * 0.26,
              height: size * 0.26,
              decoration: const BoxDecoration(
                  color: Color(0xFFF59E0B), shape: BoxShape.circle),
              child: Icon(Icons.bolt_rounded,
                  size: size * 0.18, color: const Color(0xFF1F1300)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Toggle star backed by the favorites table.
class FavoriteButton extends ConsumerWidget {
  const FavoriteButton(
      {super.key,
      required this.entityType,
      required this.entityId,
      this.compact = false});

  final String entityType;
  final String entityId;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keys =
        ref.watch(favoriteKeysProvider).valueOrNull ?? const <String>{};
    final active = keys.contains('$entityType|$entityId');
    return IconButton(
      tooltip: active ? 'Remove from saved items' : 'Save offline',
      onPressed: () async {
        final auth = ref.read(authControllerProvider);
        final repo = ref.read(workshopRepositoryProvider);
        final added = await repo.toggleFavorite(
            auth.effectiveUserId, entityType, entityId);
        await repo.addAudit(
            auth.effectiveUserId, added ? 'favorite.add' : 'favorite.remove',
            entityType: entityType, entityId: entityId);
        refreshData(ref);
        if (context.mounted) {
          showAppSnack(
              context,
              added
                  ? 'Saved to your offline library.'
                  : 'Removed from saved items.');
        }
      },
      icon: Icon(
        active ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
        color: active ? Theme.of(context).colorScheme.secondary : null,
      ),
    );
  }
}

/// Offline/online + pending changes indicator shown in app bars.
class SyncStatusChip extends ConsumerWidget {
  const SyncStatusChip({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncStatusProvider);
    final scheme = Theme.of(context).colorScheme;
    final Color color;
    final String label;
    final IconData icon;
    if (sync.syncing) {
      color = scheme.primary;
      label = 'Syncing';
      icon = Icons.sync_rounded;
    } else if (sync.pendingCount > 0) {
      color = toneColor(context, 'warning');
      label = sync.online
          ? '${sync.pendingCount} pending'
          : 'Offline - ${sync.pendingCount} pending';
      icon =
          sync.online ? Icons.cloud_upload_outlined : Icons.cloud_off_rounded;
    } else if (sync.online) {
      color = toneColor(context, 'success');
      label = 'Up to date';
      icon = Icons.cloud_done_outlined;
    } else {
      color = toneColor(context, 'neutral');
      label = 'Offline';
      icon = Icons.cloud_off_rounded;
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withOpacity(0.3))),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(label,
                style: TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      ),
    );
  }
}
