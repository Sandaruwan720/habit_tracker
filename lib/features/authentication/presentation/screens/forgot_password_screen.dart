import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/authentication/presentation/widgets/auth_page_shell.dart';
import 'package:material_ui/material_ui.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final ok = await ref
        .read(authActionControllerProvider.notifier)
        .sendPasswordResetEmail(email: _emailController.text.trim());
    if (mounted && ok) {
      setState(() => _sent = true);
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
      title: 'Reset your password',
      subtitle: 'Enter your account email and we will send password reset instructions.',
      showBackToLogin: true,
      onBackToLogin: () {
        ref.read(authActionControllerProvider.notifier).clearError();
        context.go(AppRoutes.login);
      },
      onOpenDiagnostics: () => context.go(AppRoutes.settings),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_sent) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.successSoft.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reset link sent', style: textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'If an account exists for ${_emailController.text.trim()}, check your inbox for the reset link.',
                      style: textTheme.bodyMedium,
                    ),
                  ],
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
                      : 'Unable to send password reset email.',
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
                labelText: 'Email',
                hintText: 'you@example.com',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              validator: AuthActionController.validateEmail,
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: isLoading ? null : _submit,
              child: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_sent ? 'Send Link Again' : 'Send Reset Link'),
            ),
          ],
        ),
      ),
    );
  }
}
