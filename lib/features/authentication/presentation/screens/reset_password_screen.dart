import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/authentication/presentation/widgets/auth_page_shell.dart';
import 'package:material_ui/material_ui.dart';

/// Used both during Supabase `passwordRecovery` deep-link flows and when an
/// authenticated user updates their password from Settings → Account Security.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, this.isInAppChange = false});

  final bool isInAppChange;

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final ok = await ref
        .read(authActionControllerProvider.notifier)
        .updatePassword(newPassword: _passwordController.text);
    if (!mounted || !ok) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Password updated successfully.')),
    );
    context.go(
      widget.isInAppChange ? AppRoutes.settingsProfile : AppRoutes.overview,
    );
  }

  @override
  Widget build(BuildContext context) {
    final actionState = ref.watch(authActionControllerProvider);
    final isLoading = actionState.isLoading;
    final error = actionState.error;
    final colors = context.flowColors;
    final textTheme = context.textTheme;

    return AuthPageShell(
      title: 'Set a new password',
      subtitle: 'Choose a strong password with at least 8 characters.',
      showBackToLogin: widget.isInAppChange,
      onBackToLogin: widget.isInAppChange
          ? () => context.go(AppRoutes.settingsProfile)
          : null,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                      : 'Unable to update password.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              enabled: !isLoading,
              decoration: InputDecoration(
                labelText: 'New password',
                helperText: 'Minimum 8 characters',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (v) =>
                  AuthActionController.validatePassword(v, requireStrong: true),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _confirmController,
              obscureText: _obscurePassword,
              enabled: !isLoading,
              decoration: const InputDecoration(
                labelText: 'Confirm new password',
                prefixIcon: Icon(Icons.lock_reset_rounded),
              ),
              validator: (v) {
                if (v != _passwordController.text) {
                  return 'Passwords do not match.';
                }
                return null;
              },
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
                  : const Text('Update Password'),
            ),
          ],
        ),
      ),
    );
  }
}
