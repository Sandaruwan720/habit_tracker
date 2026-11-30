import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/app_config.dart';
import '../controllers/login_controller.dart';
import '../screens/register_screen.dart';
import 'glass_text_field.dart';
import 'animated_gradient_button.dart';
import 'social_login_section.dart';

/// Thin proxy widget that just pushes RegisterScreen — avoids circular imports.
class _RegisterScreenProxy extends StatelessWidget {
  const _RegisterScreenProxy();
  @override
  Widget build(BuildContext context) => const RegisterScreen();
}

/// The complete authentication form — email, password, remember me,
/// forgot password, sign in button, social login, and sign-up link.
class LoginForm extends StatefulWidget {
  const LoginForm({super.key, this.onNavigateToDashboard});

  final VoidCallback? onNavigateToDashboard;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final saved =
          await context.read<LoginController>().loadRememberedEmail();
      if (saved != null && _emailController.text.isEmpty && mounted) {
        _emailController.text = saved;
      }
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit(LoginController controller) async {
    if (!_formKey.currentState!.validate()) return;
    await controller.signIn(
      _emailController.text,
      _passwordController.text,
    );
    if (controller.isSuccess && mounted) {
      TextInput.finishAutofillContext(shouldSave: true);
      widget.onNavigateToDashboard?.call();
    }
  }

  Future<void> _showForgotPasswordDialog(BuildContext context) async {
    final resetController =
        TextEditingController(text: _emailController.text.trim());
    String? dialogError;
    bool sending = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text(
            'Reset Password',
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter your email address to receive a password reset link.',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF94A3B8),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: resetController,
                keyboardType: TextInputType.emailAddress,
                style: GoogleFonts.plusJakartaSans(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'you@example.com',
                  hintStyle: const TextStyle(color: Color(0xFF64748B)),
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF334155)),
                  ),
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 8),
                Text(
                  dialogError!,
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFFEF4444),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF94A3B8),
                ),
              ),
            ),
            TextButton(
              onPressed: sending
                  ? null
                  : () async {
                      final email = resetController.text.trim();
                      if (email.isEmpty || !email.contains('@')) {
                        setDialogState(() {
                          dialogError = 'Please enter a valid email address.';
                        });
                        return;
                      }
                      setDialogState(() {
                        sending = true;
                        dialogError = null;
                      });
                      try {
                        await Supabase.instance.client.auth
                            .resetPasswordForEmail(email);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Password reset link sent to $email',
                              ),
                              backgroundColor: const Color(0xFF22C55E),
                            ),
                          );
                        }
                      } catch (e) {
                        setDialogState(() {
                          sending = false;
                          dialogError =
                              'Failed to send reset link. Please try again.';
                        });
                      }
                    },
              child: Text(
                sending ? 'Sending...' : 'Send Link',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF22C55E),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    resetController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LoginController>(
      builder: (context, controller, _) {
        // Navigate on success
        if (controller.isSuccess) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            widget.onNavigateToDashboard?.call();
          });
        }

        return AutofillGroup(
          child: Form(
            key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Email ──────────────────────────────────────────────────────
              GlassTextField(
                controller: _emailController,
                label: 'Email address',
                hint: 'you@example.com',
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                focusNode: _emailFocus,
                autofillHints: const [AutofillHints.email],
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Please enter your email';
                  }
                  if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(v.trim())) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
                onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
              )
                  .animate()
                  .fadeIn(duration: 500.ms, delay: 350.ms)
                  .slideX(begin: -0.08, end: 0),

              const SizedBox(height: 14),

              // ── Password ───────────────────────────────────────────────────
              GlassTextField(
                controller: _passwordController,
                label: 'Password',
                hint: '••••••••',
                icon: Icons.lock_outline_rounded,
                obscureText: controller.obscurePassword,
                focusNode: _passwordFocus,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Please enter your password';
                  if (v.length < 6) return 'Password must be at least 6 characters';
                  return null;
                },
                onFieldSubmitted: (_) => _submit(controller),
                suffixIcon: IconButton(
                  icon: Icon(
                    controller.obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: const Color(0xFF64748B),
                    size: 20,
                  ),
                  onPressed: controller.togglePasswordVisibility,
                ),
              )
                  .animate()
                  .fadeIn(duration: 500.ms, delay: 450.ms)
                  .slideX(begin: -0.08, end: 0),

              const SizedBox(height: 12),

              // ── Remember me + Forgot password ─────────────────────────────
              Row(
                children: [
                  // Remember me
                  Checkbox.adaptive(
                    value: controller.rememberMe,
                    onChanged: (_) => controller.toggleRememberMe(),
                    activeColor: const Color(0xFF22C55E),
                    side: const BorderSide(
                      color: Color(0xFF475569),
                      width: 1.5,
                    ),
                  ),
                  Text(
                    'Remember me',
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF94A3B8),
                      fontSize: 13,
                    ),
                  ),
                  const Spacer(),
                  // Forgot password
                  _HoverTextButton(
                    label: 'Forgot password?',
                    onTap: () => _showForgotPasswordDialog(context),
                  ),
                ],
              )
                  .animate()
                  .fadeIn(duration: 500.ms, delay: 550.ms),

              const SizedBox(height: 8),

              // ── Error message ──────────────────────────────────────────────
              if (controller.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x18EF4444),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0x40EF4444),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: Color(0xFFEF4444),
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          controller.errorMessage!,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFFEF4444),
                            fontSize: 12,
                          ),
                        ),
                      ),
                      if (controller.needsEmailConfirmation &&
                          _emailController.text.trim().isNotEmpty)
                        TextButton(
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final email = _emailController.text.trim();
                            final sent =
                                await controller.resendConfirmation(email);
                            if (sent && mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Confirmation email resent to $email',
                                  ),
                                  backgroundColor: const Color(0xFF22C55E),
                                ),
                              );
                            }
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'Resend',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF818CF8),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                )
                    .animate()
                    .fadeIn(duration: 300.ms)
                    .shake(hz: 4, offset: const Offset(4, 0)),
                const SizedBox(height: 12),
              ],

              // ── Sign In button ─────────────────────────────────────────────
              AnimatedGradientButton(
                label: 'Sign In',
                isLoading: controller.isLoading,
                isSuccess: controller.isSuccess,
                onPressed: () => _submit(controller),
              )
                  .animate()
                  .fadeIn(duration: 500.ms, delay: 650.ms)
                  .slideY(begin: 0.2, end: 0),

              const SizedBox(height: 24),

              // ── Social login ───────────────────────────────────────────────
              const SocialLoginSection(),

              const SizedBox(height: 24),

              // ── Sign Up link ───────────────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    "Don't have an account? ",
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF64748B),
                      fontSize: 13,
                    ),
                  ),
                  _HoverTextButton(
                    label: 'Create Account',
                    color: const Color(0xFF22C55E),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const _RegisterScreenProxy(),
                        ),
                      );
                    },
                  ),
                ],
              )
                  .animate()
                  .fadeIn(duration: 500.ms, delay: 950.ms),

              // ── Debug Admin Test Login (only visible in debug builds) ──────
              if (kDebugMode) ...[
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: controller.isLoading
                      ? null
                      : () async {
                          await controller.signInAsAdmin();
                          if (controller.isSuccess && mounted) {
                            widget.onNavigateToDashboard?.call();
                          }
                        },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    side: BorderSide(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.5),
                    ),
                    backgroundColor:
                        const Color(0xFF6366F1).withValues(alpha: 0.08),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(
                    Icons.admin_panel_settings_outlined,
                    color: Color(0xFF818CF8),
                    size: 18,
                  ),
                  label: Text(
                    'Admin Test Login (${AppConfig.adminTestEmail})',
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFFC7D2FE),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Hover text button
// ─────────────────────────────────────────────────────────────────────────────

class _HoverTextButton extends StatefulWidget {
  const _HoverTextButton({
    required this.label,
    required this.onTap,
    this.color = const Color(0xFF94A3B8),
  });

  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  State<_HoverTextButton> createState() => _HoverTextButtonState();
}

class _HoverTextButtonState extends State<_HoverTextButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 180),
          style: GoogleFonts.plusJakartaSans(
            color: _isHovered
                ? Colors.white
                : widget.color,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            decoration: _isHovered ? TextDecoration.underline : null,
            decorationColor: widget.color,
          ),
          child: Text(widget.label),
        ),
      ),
    );
  }
}
