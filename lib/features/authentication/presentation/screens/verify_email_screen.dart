import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/authentication/presentation/widgets/auth_page_shell.dart';
import 'package:material_ui/material_ui.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, this.email});

  final String? email;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  late final TextEditingController _emailController;
  final _formKey = GlobalKey<FormState>();
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.email ?? '');
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _resend() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _statusMessage = null);
    final ok = await ref
        .read(authActionControllerProvider.notifier)
        .resendVerificationEmail(email: _emailController.text.trim());
    if (!mounted) {
      return;
    }
    if (ok) {
      setState(() {
        _statusMessage = 'Verification email re-sent. Please check your inbox and spam folder.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final actionState = ref.watch(authActionControllerProvider);
    final isLoading = actionState.isLoading;
    final error = actionState.error;
    final colors = context.flowColors;
    final textTheme = context.textTheme;

    return AuthPageShell(
      title: 'Verify your email',
      subtitle: 'Confirm your email address using the link we sent before signing in.',
      showBackToLogin: true,
      onBackToLogin: () => context.go(AppRoutes.login),
      onOpenDiagnostics: () => context.go(AppRoutes.settings),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.infoSoft.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.mark_email_read_outlined, color: colors.info),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Once you click the verification link in your inbox, return here and sign in with your password.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (_statusMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.successSoft.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
                child: Text(
                  _statusMessage!,
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (error != null) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.dangerSoft.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
                child: Text(
                  error is AppFailure
                      ? error.userMessage
                      : 'Unable to resend verification email.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              enabled: !isLoading,
              decoration: const InputDecoration(
                labelText: 'Email address',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              validator: AuthActionController.validateEmail,
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: isLoading ? null : _resend,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Resend Verification Email'),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton(
              onPressed: isLoading
                  ? null
                  : () {
                      final email = _emailController.text.trim();
                      final query = email.isNotEmpty
                          ? '?email=${Uri.encodeComponent(email)}'
                          : '';
                      context.go('${AppRoutes.login}$query');
                    },
              child: const Text('I\'ve Verified — Go to Sign In'),
            ),
          ],
        ),
      ),
    );
  }
}
