import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/database/database_helper.dart';
import '../../../../core/network/connectivity_service.dart';
import '../../../../core/providers/habits_provider.dart';
import '../../../../core/providers/preferences_provider.dart';
import '../../../../core/providers/profile_provider.dart';
import '../../../../core/providers/tasks_provider.dart';
import '../../../../core/sync/sync_outbox_repository.dart';
import '../../../../theme/app_colors.dart';
import '../../../auth/data/datasources/auth_remote_datasource.dart';
import '../../../profile/presentation/screens/edit_profile_screen.dart';
import '../widgets/settings_components.dart';

class AccountManagementScreen extends StatelessWidget {
  const AccountManagementScreen({
    super.key,
    this.authDatasource,
    this.connectivity,
  });

  final AuthRemoteDatasource? authDatasource;
  final ConnectivityService? connectivity;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final profile = context.watch<ProfileProvider>().profile;
    User? user;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (_) {}

    final email = user?.email ?? profile?.email ?? 'Not signed in';
    final isVerified = user?.emailConfirmedAt != null;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          'Account Management',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SettingsSectionHeader(title: 'Personal Information'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.person_outline_rounded,
                    title: 'Personal Profile Details',
                    subtitle: profile != null
                        ? '${profile.effectiveName}${profile.username != null ? ' • @${profile.username}' : ''}'
                        : 'Update name, username, and bio',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const EditProfileScreen(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const SettingsSectionHeader(title: 'Email & Verification'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.mark_email_read_outlined,
                    title: 'Registered Email',
                    subtitle: email,
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: (isVerified ? c.completion : c.pending)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        isVerified ? 'Verified' : 'Pending',
                        style: GoogleFonts.plusJakartaSans(
                          color: isVerified ? c.completion : c.pending,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => EmailManagementScreen(
                          authDatasource: authDatasource,
                          connectivity: connectivity,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const SettingsSectionHeader(title: 'Security & Sessions'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.lock_outline_rounded,
                    title: 'Password & Security',
                    subtitle: 'Change password, recovery, and active sessions',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PasswordSecurityScreen(
                          authDatasource: authDatasource,
                          connectivity: connectivity,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EmailManagementScreen extends StatefulWidget {
  const EmailManagementScreen({
    super.key,
    this.authDatasource,
    this.connectivity,
  });

  final AuthRemoteDatasource? authDatasource;
  final ConnectivityService? connectivity;

  @override
  State<EmailManagementScreen> createState() => _EmailManagementScreenState();
}

class _EmailManagementScreenState extends State<EmailManagementScreen> {
  final _formKey = GlobalKey<FormState>();
  final _newEmailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  String? _statusMessage;

  @override
  void dispose() {
    _newEmailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitEmailChange() async {
    if (!_formKey.currentState!.validate()) return;
    final c = context.appColors;
    final conn = widget.connectivity ?? ConnectivityService();
    if (!await conn.isConnected()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Changing your email requires an active internet connection.',
          ),
          backgroundColor: c.error,
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
      _statusMessage = null;
    });
    try {
      final auth = widget.authDatasource ?? AuthRemoteDatasource();
      final currentUser = Supabase.instance.client.auth.currentUser;
      final currentEmail = currentUser?.email ?? '';
      if (currentEmail.isEmpty) {
        throw StateError('No active authenticated email session.');
      }

      await auth.reauthenticateWithPassword(
        email: currentEmail,
        password: _passwordCtrl.text,
      );
      await auth.updateEmail(_newEmailCtrl.text.trim());

      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Confirmation sent to ${_newEmailCtrl.text.trim()}. Open the verification link in both inboxes if required by Supabase to complete the switch.';
      });
      _passwordCtrl.clear();
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: c.error,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Unable to verify credentials or send email update right now.',
          ),
          backgroundColor: c.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _resendConfirmation() async {
    final c = context.appColors;
    final target = _newEmailCtrl.text.trim().isNotEmpty
        ? _newEmailCtrl.text.trim()
        : (Supabase.instance.client.auth.currentUser?.newEmail ?? '');
    if (target.isEmpty) return;
    try {
      final auth = widget.authDatasource ?? AuthRemoteDatasource();
      await auth.resendEmailChangeConfirmation(target);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Verification email re-sent to $target.'),
          backgroundColor: c.completion,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not resend verification email right now.'),
          backgroundColor: c.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    User? user;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (_) {}
    final currentEmail = user?.email ?? 'Unknown';
    final pendingNewEmail = user?.newEmail;
    final verified = user?.emailConfirmedAt != null;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          'Email Management',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                SettingsSurfaceCard(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Row(
                      children: [
                        Icon(
                          verified
                              ? Icons.verified_user_outlined
                              : Icons.pending_outlined,
                          color: verified ? c.completion : c.pending,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                currentEmail,
                                style: GoogleFonts.plusJakartaSans(
                                  color: c.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                verified
                                    ? 'Primary email is verified'
                                    : 'Email verification pending',
                                style: GoogleFonts.plusJakartaSans(
                                  color: c.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (pendingNewEmail != null && pendingNewEmail.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SettingsSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    children: [
                      Row(
                        children: [
                          Icon(Icons.hourglass_top_rounded, color: c.pending),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Pending verification for $pendingNewEmail',
                              style: GoogleFonts.plusJakartaSans(
                                color: c.textPrimary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _resendConfirmation,
                            child: const Text('Resend'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),
                const SettingsSectionHeader(title: 'Change Registered Email'),
                TextFormField(
                  controller: _newEmailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  style: GoogleFonts.plusJakartaSans(color: c.textPrimary),
                  decoration: _fieldDec(context, 'New Email Address'),
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (s.isEmpty || !s.contains('@') || !s.contains('.')) {
                      return 'Enter a valid email address.';
                    }
                    if (s.toLowerCase() == currentEmail.toLowerCase()) {
                      return 'New email must differ from current email.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscure,
                  style: GoogleFonts.plusJakartaSans(color: c.textPrimary),
                  decoration: _fieldDec(context, 'Current Password').copyWith(
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: c.textSecondary,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Confirm your current password to continue.'
                      : null,
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: _submitting ? null : _submitEmailChange,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    backgroundColor: c.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Update Email Address',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.completion.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: c.completion.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDec(BuildContext context, String label) {
    final c = context.appColors;
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.plusJakartaSans(color: c.textSecondary),
      filled: true,
      fillColor: c.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
    );
  }
}

class PasswordSecurityScreen extends StatefulWidget {
  const PasswordSecurityScreen({
    super.key,
    this.authDatasource,
    this.connectivity,
  });

  final AuthRemoteDatasource? authDatasource;
  final ConnectivityService? connectivity;

  @override
  State<PasswordSecurityScreen> createState() => _PasswordSecurityScreenState();
}

class _PasswordSecurityScreenState extends State<PasswordSecurityScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPwdCtrl = TextEditingController();
  final _newPwdCtrl = TextEditingController();
  final _confirmPwdCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _saving = false;
  bool _revokingSessions = false;

  @override
  void dispose() {
    _currentPwdCtrl.dispose();
    _newPwdCtrl.dispose();
    _confirmPwdCtrl.dispose();
    super.dispose();
  }

  double _strengthScore(String password) {
    if (password.isEmpty) return 0;
    double score = 0;
    if (password.length >= 8) score += 0.25;
    if (RegExp(r'[A-Z]').hasMatch(password)) score += 0.25;
    if (RegExp(r'[0-9]').hasMatch(password)) score += 0.25;
    if (RegExp(r'[^a-zA-Z0-9]').hasMatch(password)) score += 0.25;
    return score;
  }

  Future<void> _updatePassword() async {
    if (!_formKey.currentState!.validate()) return;
    final c = context.appColors;
    final conn = widget.connectivity ?? ConnectivityService();
    if (!await conn.isConnected()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Password updates require an active internet connection.',
          ),
          backgroundColor: c.error,
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final auth = widget.authDatasource ?? AuthRemoteDatasource();
      final email = Supabase.instance.client.auth.currentUser?.email ?? '';
      if (email.isEmpty) throw StateError('No active session');

      await auth.reauthenticateWithPassword(
        email: email,
        password: _currentPwdCtrl.text,
      );
      await auth.updatePassword(_newPwdCtrl.text);

      if (!mounted) return;
      _currentPwdCtrl.clear();
      _newPwdCtrl.clear();
      _confirmPwdCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Password updated successfully.'),
          backgroundColor: c.completion,
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: c.error),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not update password. Check your current password.'),
          backgroundColor: c.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sendResetLink() async {
    final c = context.appColors;
    final conn = widget.connectivity ?? ConnectivityService();
    if (!await conn.isConnected()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Password recovery requires an internet connection.'),
          backgroundColor: c.error,
        ),
      );
      return;
    }
    final email = Supabase.instance.client.auth.currentUser?.email ?? '';
    if (email.isEmpty) return;
    try {
      final auth = widget.authDatasource ?? AuthRemoteDatasource();
      await auth.sendPasswordResetEmail(email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Password recovery email sent to $email.'),
          backgroundColor: c.completion,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to send password recovery email right now.'),
          backgroundColor: c.error,
        ),
      );
    }
  }

  Future<void> _signOutOthers() async {
    final c = context.appColors;
    final conn = widget.connectivity ?? ConnectivityService();
    if (!await conn.isConnected()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Managing active sessions requires an internet connection.'),
          backgroundColor: c.error,
        ),
      );
      return;
    }
    setState(() => _revokingSessions = true);
    try {
      final auth = widget.authDatasource ?? AuthRemoteDatasource();
      await auth.signOutOtherDevices();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Signed out from all other devices.'),
          backgroundColor: c.completion,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to sign out other sessions right now.'),
          backgroundColor: c.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _revokingSessions = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final strength = _strengthScore(_newPwdCtrl.text);
    final strengthLabel = strength <= 0.25
        ? 'Weak'
        : strength <= 0.75
            ? 'Medium'
            : 'Strong';
    final strengthColor = strength <= 0.25
        ? c.error
        : strength <= 0.75
            ? c.pending
            : c.completion;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          'Password & Security',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const SettingsSectionHeader(title: 'Change Password'),
                TextFormField(
                  controller: _currentPwdCtrl,
                  obscureText: _obscureCurrent,
                  style: GoogleFonts.plusJakartaSans(color: c.textPrimary),
                  decoration: _pwdDec(
                    context,
                    'Current Password',
                    _obscureCurrent,
                    () => setState(() => _obscureCurrent = !_obscureCurrent),
                  ),
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Enter your current password.' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _newPwdCtrl,
                  obscureText: _obscureNew,
                  onChanged: (_) => setState(() {}),
                  style: GoogleFonts.plusJakartaSans(color: c.textPrimary),
                  decoration: _pwdDec(
                    context,
                    'New Password',
                    _obscureNew,
                    () => setState(() => _obscureNew = !_obscureNew),
                  ),
                  validator: (v) {
                    final s = v ?? '';
                    if (s.length < 8) return 'Password must be at least 8 characters.';
                    if (!RegExp(r'[A-Z]').hasMatch(s) ||
                        !RegExp(r'[0-9]').hasMatch(s)) {
                      return 'Include an uppercase letter and a number.';
                    }
                    return null;
                  },
                ),
                if (_newPwdCtrl.text.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: strength,
                            minHeight: 6,
                            backgroundColor: c.subtleFill,
                            valueColor: AlwaysStoppedAnimation(strengthColor),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        strengthLabel,
                        style: GoogleFonts.plusJakartaSans(
                          color: strengthColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                TextFormField(
                  controller: _confirmPwdCtrl,
                  obscureText: _obscureConfirm,
                  style: GoogleFonts.plusJakartaSans(color: c.textPrimary),
                  decoration: _pwdDec(
                    context,
                    'Confirm New Password',
                    _obscureConfirm,
                    () => setState(() => _obscureConfirm = !_obscureConfirm),
                  ),
                  validator: (v) =>
                      v != _newPwdCtrl.text ? 'Passwords do not match.' : null,
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: _saving ? null : _updatePassword,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    backgroundColor: c.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Update Password',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
                const SizedBox(height: 24),
                const SettingsSectionHeader(title: 'Recovery & Active Sessions'),
                SettingsSurfaceCard(
                  children: [
                    SettingsNavTile(
                      icon: Icons.mail_lock_outlined,
                      title: 'Send Password Recovery Email',
                      subtitle: 'Receive a secure reset link via Supabase Auth',
                      onTap: _sendResetLink,
                    ),
                    SettingsNavTile(
                      icon: Icons.devices_other_rounded,
                      title: 'Sign Out Other Devices',
                      subtitle: _revokingSessions
                          ? 'Revoking other active sessions…'
                          : 'Keep this device active and revoke others',
                      onTap: _revokingSessions ? null : _signOutOthers,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _pwdDec(
    BuildContext context,
    String label,
    bool obscure,
    VoidCallback toggle,
  ) {
    final c = context.appColors;
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.plusJakartaSans(color: c.textSecondary),
      filled: true,
      fillColor: c.surface,
      suffixIcon: IconButton(
        icon: Icon(
          obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          color: c.textSecondary,
        ),
        onPressed: toggle,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
    );
  }
}

class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key, this.authDatasource, this.connectivity});

  final AuthRemoteDatasource? authDatasource;
  final ConnectivityService? connectivity;

  static Future<void> show(
    BuildContext context, {
    AuthRemoteDatasource? authDatasource,
    ConnectivityService? connectivity,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeleteAccountDialog(
        authDatasource: authDatasource,
        connectivity: connectivity,
      ),
    );
  }

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  int _pendingCount = 0;
  bool _loadingCounts = true;
  bool _deleting = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPending();
  }

  Future<void> _loadPending() async {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        final counts = await SyncOutboxRepository().getCounts(uid);
        if (mounted) {
          setState(() {
            _pendingCount = counts.totalUnsynced;
            _loadingCounts = false;
          });
          return;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingCounts = false);
  }

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    if (_confirmCtrl.text.trim() != 'DELETE') {
      setState(() => _error = 'Type DELETE to confirm permanent deletion.');
      return;
    }
    final conn = widget.connectivity ?? ConnectivityService();
    if (!await conn.isConnected()) {
      setState(() {
        _error = 'Account deletion requires an active internet connection.';
      });
      return;
    }

    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      final auth = widget.authDatasource ?? AuthRemoteDatasource();
      final user = Supabase.instance.client.auth.currentUser;
      final email = user?.email ?? '';
      final userId = user?.id;
      if (userId == null || email.isEmpty) {
        throw StateError('Active session required.');
      }

      await auth.reauthenticateWithPassword(
        email: email,
        password: _passwordCtrl.text,
      );
      await auth.deleteAccountServerSide();

      await DatabaseHelper.deleteLocalUserData(userId);
      if (!mounted) return;
      context.read<HabitsProvider>().clear();
      context.read<TasksProvider>().clear();
      context.read<ProfileProvider>().clear();
      context.read<PreferencesProvider>().clear();
      await auth.signOut();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        'Delete Account Permanently',
        style: GoogleFonts.plusJakartaSans(
          color: c.error,
          fontWeight: FontWeight.w700,
          fontSize: 17,
        ),
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This permanently deletes your Supabase account, habits, completion history, tasks, preferences, and uploaded profile pictures. This action cannot be undone.',
                style: GoogleFonts.plusJakartaSans(
                  color: c.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              if (!_loadingCounts && _pendingCount > 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.pending.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Warning: You have $_pendingCount unsynchronized local change(s) that will also be permanently deleted.',
                    style: GoogleFonts.plusJakartaSans(
                      color: c.pending,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _passwordCtrl,
                obscureText: _obscure,
                style: GoogleFonts.plusJakartaSans(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Re-enter your password',
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: c.textSecondary,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirmCtrl,
                style: GoogleFonts.plusJakartaSans(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Type DELETE to confirm',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: GoogleFonts.plusJakartaSans(
                    color: c.error,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(),
          child: Text('Cancel',
              style: GoogleFonts.plusJakartaSans(color: c.textSecondary)),
        ),
        ElevatedButton(
          onPressed: _deleting ? null : _confirmDelete,
          style: ElevatedButton.styleFrom(
            backgroundColor: c.error,
            foregroundColor: Colors.white,
            minimumSize: const Size(120, 44),
          ),
          child: _deleting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Delete Forever'),
        ),
      ],
    );
  }
}
