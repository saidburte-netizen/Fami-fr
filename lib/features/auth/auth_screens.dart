import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/validators.dart';
import '../../state/auth_controller.dart';
import '../../state/core_providers.dart';
import '../../state/settings_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/server_config_card.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _navigated = false;

  void _route() {
    if (_navigated || !mounted) return;
    final boot = ref.read(bootstrapProvider);
    if (boot.database == null) return;
    final settings = ref.read(settingsControllerProvider);
    final auth = ref.read(authControllerProvider);
    if (!settings.initialized || !auth.restored) return;
    _navigated = true;
    if (!settings.onboardingSeen) {
      context.go(Routes.onboarding);
    } else if (auth.isAuthed) {
      context.go(Routes.home);
    } else {
      context.go(Routes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    final boot = ref.watch(bootstrapProvider);
    final settings = ref.watch(settingsControllerProvider);
    final auth = ref.watch(authControllerProvider);
    // Re-evaluate whenever any dependency flips to ready.
    WidgetsBinding.instance.addPostFrameCallback((_) => _route());
    final theme = Theme.of(context);
    final dbError = boot.databaseError;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppLogo(size: 84),
              const SizedBox(height: 20),
              Text('Phone Master Pro',
                  style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800, letterSpacing: -0.4)),
              const SizedBox(height: 6),
              Text(
                'Professional phone repair workspace',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 28),
              if (boot.database == null)
                Callout(
                  tone: 'error',
                  icon: Icons.storage_rounded,
                  title: 'Local database could not be opened',
                  text: dbError ??
                      'The on-device SQLite database is unavailable. Restart the app; if the problem persists, free up storage or reinstall.',
                )
              else ...[
                const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.6)),
                const SizedBox(height: 14),
                Text(
                  !settings.initialized || !auth.restored
                      ? 'Opening your offline workspace...'
                      : 'Ready',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (settings.supabaseError != null) ...[
                  const SizedBox(height: 14),
                  Callout(
                      tone: 'warning',
                      text:
                          'Online services are unavailable: ${settings.supabaseError}',
                      title: 'Running in offline mode'),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------- onboarding

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageController = PageController();
  int _page = 0;

  static const _pages = [
    _OnboardingPage(
      icon: Icons.offline_bolt_rounded,
      title: 'Your repair bench, fully offline',
      body:
          'Processors, phones, firmware records, drivers, fault codes, guides and every job you create live in an on-device database. No account or internet connection is required to work.',
    ),
    _OnboardingPage(
      icon: Icons.account_tree_rounded,
      title: 'Guided diagnostics that check first',
      body:
          'The Recovery Assistant walks through symptoms step by step. Software or flashing recommendations are only ever shown after the basic checks checkpoint has been completed.',
    ),
    _OnboardingPage(
      icon: Icons.desktop_windows_rounded,
      title: 'Flashing belongs on the workstation',
      body:
          'Phone Master Pro plans and documents the job: it never flashes, erases, bypasses locks or sends EDL / BROM / download-mode commands from the phone. Firmware links open the official source for use on a PC.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref.read(settingsControllerProvider.notifier).completeOnboarding();
    if (!mounted) return;
    context.go(Routes.login);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLast = _page == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 12, 0),
                child:
                    TextButton(onPressed: _finish, child: const Text('Skip')),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) {
                  final p = _pages[i];
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 132,
                              height: 132,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    theme.colorScheme.primary.withOpacity(0.28),
                                    theme.colorScheme.tertiary.withOpacity(0.08)
                                  ],
                                ),
                                border: Border.all(
                                    color: theme.colorScheme.primary
                                        .withOpacity(0.35)),
                              ),
                              child: Icon(p.icon,
                                  size: 58, color: theme.colorScheme.primary),
                            ),
                            const SizedBox(height: 30),
                            Text(p.title,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3)),
                            const SizedBox(height: 12),
                            Text(p.body,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    height: 1.5)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _pages.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: i == _page ? 24 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == _page
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.outlineVariant,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () {
                        if (isLast) {
                          _finish();
                        } else {
                          _pageController.nextPage(
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic);
                        }
                      },
                      icon: Icon(isLast
                          ? Icons.check_rounded
                          : Icons.arrow_forward_rounded),
                      label: Text(isLast ? 'Get started' : 'Next'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingPage {
  const _OnboardingPage(
      {required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;
}

// --------------------------------------------------------------------------- login

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _showServer = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final error = await ref
        .read(authControllerProvider.notifier)
        .signIn(_email.text, _password.text);
    if (!mounted) return;
    if (error == null) {
      context.go(Routes.home);
    } else {
      showAppSnack(context, error, error: true);
    }
  }

  Future<void> _continueOffline() async {
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => const _OfflineWorkspaceDialog(),
    );
    if (name == null || !mounted) return;
    await ref
        .read(authControllerProvider.notifier)
        .continueOffline(workshopName: name.isEmpty ? null : name);
    if (!mounted) return;
    context.go(Routes.home);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = ref.watch(authControllerProvider);
    final settings = ref.watch(settingsControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  const Center(child: AppLogo(size: 68)),
                  const SizedBox(height: 16),
                  Text('Phone Master Pro',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                      'Sign in to sync your workshop, or work offline right away.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 22),
                  AppCard(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Online account',
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                                labelText: 'Email',
                                prefixIcon:
                                    Icon(Icons.alternate_email_rounded)),
                            validator: (v) => Validators.email(v),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _password,
                            obscureText: _obscure,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon:
                                  const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                tooltip: _obscure
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(_obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined),
                              ),
                            ),
                            validator: (v) =>
                                Validators.required(v, 'Password'),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: auth.busy ? null : _submit,
                            icon: auth.busy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.login_rounded),
                            label:
                                Text(auth.busy ? 'Signing in...' : 'Sign in'),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              TextButton(
                                  onPressed: () => context.push(Routes.forgot),
                                  child: const Text('Forgot password?')),
                              TextButton(
                                  onPressed: () =>
                                      context.push(Routes.register),
                                  child: const Text('Create account')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            IconBadge(
                                icon: Icons.offline_bolt_rounded,
                                color: toneColor(context, 'success')),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('No connection? No account?',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                              fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 2),
                                  Text(
                                      'Use the complete workshop offline. Sync later if you sign in.',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _continueOffline,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Continue offline'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!settings.supabaseReady)
                    Callout(
                      tone: settings.supabaseError != null ? 'warning' : 'info',
                      icon: Icons.cloud_off_rounded,
                      title: settings.supabaseError != null
                          ? 'Server settings problem'
                          : 'Online sync is not configured yet',
                      text: settings.supabaseError ??
                          'This phone has no Supabase project URL/key stored. Offline mode is fully usable; add a project URL and anon key to enable accounts and sync.',
                    ),
                  const SizedBox(height: 4),
                  Center(
                    child: TextButton.icon(
                      onPressed: () =>
                          setState(() => _showServer = !_showServer),
                      icon: Icon(_showServer
                          ? Icons.expand_less_rounded
                          : Icons.dns_outlined),
                      label: Text(_showServer
                          ? 'Hide server setup'
                          : 'Set up server (Supabase)'),
                    ),
                  ),
                  if (_showServer) ...[
                    const SizedBox(height: 6),
                    const ServerConfigCard(),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Offline data is stored only on this device. Signing in lets you back it up to your own Supabase project.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------- register

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _workshop = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _name.dispose();
    _workshop.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final result = await ref.read(authControllerProvider.notifier).signUp(
          email: _email.text,
          password: _password.text,
          fullName: _name.text,
          workshopName: _workshop.text,
        );
    if (!mounted) return;
    if (result.success) {
      if (result.needsEmailConfirmation) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.mark_email_read_outlined),
            title: const Text('Check your email'),
            content: Text(
                result.message ?? 'Confirm your email address, then sign in.'),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('OK'))
            ],
          ),
        );
        if (!mounted) return;
        context.go(Routes.login);
      } else {
        showAppSnack(context, 'Account created. Welcome to Phone Master Pro.');
        context.go(Routes.home);
      }
    } else {
      showAppSnack(context, result.error ?? 'Registration failed.',
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Callout(
                    tone: 'info',
                    text:
                        'Use the email and password you want for your workshop. If Supabase asks for email confirmation, open the link it sends you before signing in.',
                    title: 'Online account for sync',
                  ),
                  const SizedBox(height: 12),
                  AppCard(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _name,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                                labelText: 'Full name',
                                prefixIcon: Icon(Icons.person_outline_rounded)),
                            validator: (v) => Validators.name(v, 'Full name'),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _workshop,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                                labelText: 'Workshop name',
                                prefixIcon: Icon(Icons.storefront_outlined)),
                            validator: (v) =>
                                Validators.name(v, 'Workshop name'),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            decoration: const InputDecoration(
                                labelText: 'Email',
                                prefixIcon:
                                    Icon(Icons.alternate_email_rounded)),
                            validator: (v) => Validators.email(v),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _password,
                            obscureText: _obscure,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              helperText:
                                  'At least 8 characters, with a letter and a number.',
                              prefixIcon:
                                  const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                tooltip: _obscure
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(_obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined),
                              ),
                            ),
                            validator: (v) => Validators.password(v),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _confirm,
                            obscureText: _obscure,
                            decoration: const InputDecoration(
                                labelText: 'Confirm password',
                                prefixIcon: Icon(Icons.lock_reset_rounded)),
                            validator: (v) => v != _password.text
                                ? 'Passwords do not match.'
                                : null,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: auth.busy ? null : _submit,
                            icon: auth.busy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.person_add_alt_1_rounded),
                            label: Text(auth.busy
                                ? 'Creating account...'
                                : 'Create account'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Already have an account?',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                      TextButton(
                          onPressed: () => context.go(Routes.login),
                          child: const Text('Sign in')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------- forgot password

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final error = await ref
        .read(authControllerProvider.notifier)
        .resetPassword(_email.text);
    if (!mounted) return;
    if (error == null) {
      setState(() => _sent = true);
    } else {
      showAppSnack(context, error, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: _sent
                  ? AppCard(
                      child: Column(
                        children: [
                          Icon(Icons.mark_email_read_outlined,
                              size: 44, color: toneColor(context, 'success')),
                          const SizedBox(height: 12),
                          Text('Check your inbox',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 8),
                          Text(
                            'If an account exists for ${_email.text.trim()}, Supabase has sent a password reset link. Open it on this device to choose a new password, then sign in.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                height: 1.45),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                              onPressed: () => context.pop(),
                              child: const Text('Back to sign in')),
                        ],
                      ),
                    )
                  : AppCard(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Forgot your password?',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            Text(
                                'Enter the email you registered with and we will ask Supabase to send a reset link.',
                                style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                    height: 1.4)),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              decoration: const InputDecoration(
                                  labelText: 'Email',
                                  prefixIcon:
                                      Icon(Icons.alternate_email_rounded)),
                              validator: (v) => Validators.email(v),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: auth.busy ? null : _submit,
                              icon: auth.busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.send_rounded),
                              label: const Text('Send reset link'),
                            ),
                            const SizedBox(height: 6),
                            TextButton(
                                onPressed: () => context.pop(),
                                child: const Text('Back to sign in')),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Owns its text controller so the dialog's exit animation never touches a disposed controller.
class _OfflineWorkspaceDialog extends StatefulWidget {
  const _OfflineWorkspaceDialog();

  @override
  State<_OfflineWorkspaceDialog> createState() =>
      _OfflineWorkspaceDialogState();
}

class _OfflineWorkspaceDialogState extends State<_OfflineWorkspaceDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Open offline workspace'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
              'Everything you create stays on this phone until you sign in and claim it.'),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
                labelText: 'Workshop or bench name (optional)',
                hintText: 'Offline workspace'),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
            child: const Text('Start working')),
      ],
    );
  }
}
