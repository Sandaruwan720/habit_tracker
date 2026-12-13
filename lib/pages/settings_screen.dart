import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/database/sync_manager.dart';
import '../core/notifications/reminder_notification_service.dart';
import '../core/providers/habits_provider.dart';
import '../core/providers/preferences_provider.dart';
import '../core/providers/profile_provider.dart';
import '../core/providers/tasks_provider.dart';
import '../core/security/app_lock_service.dart';
import '../core/sync/sync_outbox_repository.dart';
import '../features/auth/data/datasources/auth_remote_datasource.dart';
import '../features/profile/presentation/screens/edit_profile_screen.dart';
import '../features/profile/presentation/widgets/user_avatar.dart';
import '../features/settings/presentation/screens/account_security_screens.dart';
import '../features/settings/presentation/screens/data_privacy_support_screens.dart';
import '../features/settings/presentation/screens/preferences_subscreens.dart';
import '../features/settings/presentation/widgets/settings_components.dart';
import '../theme/app_colors.dart';

/// Complete Profile & Settings management hub organized by user workflow.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    this.syncListenable,
    this.onRetrySync,
    this.onSyncAndWait,
    this.reminderService,
  });

  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onRetrySync;
  final Future<void> Function()? onSyncAndWait;
  final ReminderNotificationService? reminderService;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final profile = context.watch<ProfileProvider?>()?.profile;
    final prefsProvider = context.watch<PreferencesProvider?>();
    final prefs = prefsProvider?.preferences;

    User? user;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (_) {}

    final fullName = profile?.effectiveName ??
        (user?.userMetadata?['full_name'] as String?) ??
        (user?.email?.split('@').first ?? 'HabitFlow Member');
    final username = profile?.username;
    final email = (profile?.email.isNotEmpty == true ? profile!.email : null) ??
        user?.email ??
        'Not signed in';
    final createdAt = profile?.accountCreatedAt ??
        (user?.createdAt != null ? DateTime.tryParse(user!.createdAt) : null);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: Text(
          'Settings',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // ── 1. Profile Overview ───────────────────────────────────────
              SettingsSurfaceCard(
                padding: const EdgeInsets.all(18),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      UserAvatar(
                        profile: profile,
                        fallbackName: fullName,
                        size: 64,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const EditProfileScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                color: c.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (username != null && username.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                '@$username',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  color: c.accent,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            const SizedBox(height: 2),
                            Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                color: c.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                            if (createdAt != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Member since ${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}',
                                style: GoogleFonts.plusJakartaSans(
                                  color: c.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const EditProfileScreen(),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 40),
                          side: BorderSide(color: c.border),
                          foregroundColor: c.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: Text(
                          'Edit Profile',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (syncListenable != null) ...[
                    const SizedBox(height: 14),
                    ValueListenableBuilder<SyncUiState>(
                      valueListenable: syncListenable!,
                      builder: (_, syncState, _) =>
                          _ProfileSyncBadge(syncState: syncState),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 24),

              // ── 2. Account ────────────────────────────────────────────────
              const SettingsSectionHeader(title: 'Account'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.badge_outlined,
                    title: 'Personal Information',
                    subtitle: 'Full name, username, bio, and private details',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const EditProfileScreen(),
                      ),
                    ),
                  ),
                  SettingsNavTile(
                    icon: Icons.mark_email_read_outlined,
                    title: 'Email Management',
                    subtitle: email,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const EmailManagementScreen(),
                      ),
                    ),
                  ),
                  SettingsNavTile(
                    icon: Icons.security_rounded,
                    title: 'Password & Security',
                    subtitle: 'Password strength, recovery, and active sessions',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PasswordSecurityScreen(),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ── 3. Preferences ────────────────────────────────────────────
              const SettingsSectionHeader(title: 'Preferences'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.palette_outlined,
                    title: 'Appearance',
                    trailingText: prefs == null
                        ? 'Dark'
                        : '${prefs.themeMode[0].toUpperCase()}${prefs.themeMode.substring(1)}',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AppearanceSettingsScreen(),
                      ),
                    ),
                  ),
                  SettingsNavTile(
                    icon: Icons.language_rounded,
                    title: 'Language',
                    subtitle: 'Only localized languages available in this build are listed',
                    trailingText: 'English',
                    onTap: () => _showLanguageDialog(context),
                  ),
                  SettingsNavTile(
                    icon: Icons.calendar_today_outlined,
                    title: 'Date & Time',
                    trailingText: prefs?.use24HourFormat == true ? '24h' : '12h',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const DateTimePreferencesScreen(),
                      ),
                    ),
                  ),
                  SettingsNavTile(
                    icon: Icons.tune_rounded,
                    title: 'Habit Preferences',
                    subtitle: 'Reminder defaults, reset hour, sorting, display',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const HabitPreferencesScreen(),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ── 4. Notifications ──────────────────────────────────────────
              const SettingsSectionHeader(title: 'Notifications'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.notifications_none_rounded,
                    title: 'Habit Reminders & Quiet Hours',
                    subtitle: prefs?.notificationsEnabled == true
                        ? 'Active • Daily at ${prefs!.defaultReminderTime}'
                        : 'Paused • Tap to configure reminders',
                    trailingText:
                        prefs?.notificationsEnabled == true ? 'On' : 'Off',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => NotificationsSettingsScreen(
                          reminderService: reminderService,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ── 5. Data & Synchronization ─────────────────────────────────
              const SettingsSectionHeader(title: 'Data and Synchronization'),
              if (syncListenable != null)
                ValueListenableBuilder<SyncUiState>(
                  valueListenable: syncListenable!,
                  builder: (_, syncState, _) => _buildSyncCard(
                    context,
                    syncState,
                    prefsProvider,
                  ),
                )
              else
                SettingsSurfaceCard(
                  children: [
                    SettingsNavTile(
                      icon: Icons.check_circle_rounded,
                      iconColor: c.completion,
                      title: 'Local-First Storage',
                      trailingText: 'Saved locally',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DataManagementScreen(
                            syncListenable: syncListenable,
                            onSyncNow: onRetrySync,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

              const SizedBox(height: 24),

              // ── 6. Privacy & Security ─────────────────────────────────────
              const SettingsSectionHeader(title: 'Privacy and Security'),
              SettingsSurfaceCard(
                children: [
                  if (prefsProvider != null)
                    SettingsToggleTile(
                      icon: Icons.visibility_off_outlined,
                      title: 'Private Profile Information',
                      subtitle: 'Keep personal details private by default',
                      value: profile?.isProfilePrivate ?? true,
                      onChanged: (v) async {
                        final pProvider = context.read<ProfileProvider?>();
                        if (pProvider?.profile != null) {
                          await pProvider!.updateProfile(
                            pProvider.profile!.copyWith(isProfilePrivate: v),
                          );
                        }
                      },
                    ),
                  if (prefsProvider != null)
                    SettingsToggleTile(
                      icon: Icons.phonelink_lock_rounded,
                      title: 'Application Lock (PIN)',
                      subtitle: prefs?.appLockEnabled == true
                          ? 'PIN protection active on launch & resume'
                          : 'Require a numeric PIN to open HabitFlow',
                      value: prefs?.appLockEnabled ?? false,
                      onChanged: (v) =>
                          _toggleAppLock(context, prefsProvider, v),
                    ),
                  if (prefs?.appLockEnabled == true && user != null)
                    SettingsNavTile(
                      icon: Icons.pin_outlined,
                      title: 'Change App Lock PIN',
                      onTap: () => PinSetupDialog.show(
                        context,
                        userId: user!.id,
                        hasExistingPin: true,
                      ),
                    ),
                  SettingsNavTile(
                    icon: Icons.download_outlined,
                    title: 'Personal Data Export',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DataManagementScreen(
                          syncListenable: syncListenable,
                          onSyncNow: onRetrySync,
                        ),
                      ),
                    ),
                  ),
                  SettingsNavTile(
                    icon: Icons.privacy_tip_outlined,
                    title: 'Privacy Policy',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PolicyDocumentScreen.privacyPolicy(),
                      ),
                    ),
                  ),
                  SettingsNavTile(
                    icon: Icons.delete_forever_outlined,
                    iconColor: c.error,
                    titleColor: c.error,
                    title: 'Delete Account',
                    subtitle: 'Permanently delete cloud data and local account records',
                    onTap: () => DeleteAccountDialog.show(context),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ── 7. Help & Support ─────────────────────────────────────────
              const SettingsSectionHeader(title: 'Help and Support'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.help_outline_rounded,
                    title: 'Help Center, FAQ & Report a Problem',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => HelpSupportScreen(
                          syncListenable: syncListenable,
                        ),
                      ),
                    ),
                  ),
                  SettingsNavTile(
                    icon: Icons.description_outlined,
                    title: 'Terms & Conditions',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PolicyDocumentScreen.terms(),
                      ),
                    ),
                  ),
                  const SettingsNavTile(
                    icon: Icons.info_outline_rounded,
                    title: 'About HabitFlow',
                    trailingText: 'v1.0.0+1',
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ── 8. Sign Out ───────────────────────────────────────────────
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.logout_rounded,
                    iconColor: c.error,
                    titleColor: c.error,
                    title: 'Sign Out',
                    subtitle: 'Preserves unsynchronized local changes for this account',
                    onTap: () => _signOut(context),
                  ),
                ],
              ),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSyncCard(
    BuildContext context,
    SyncUiState syncState,
    PreferencesProvider? prefsProvider,
  ) {
    final c = context.appColors;
    final kind = syncState.resolvedKind;
    late final String statusTitle;
    late final Color statusColor;
    late final IconData statusIcon;

    User? user;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (_) {}
    final hasUser = user != null;
    final connectedAccount = hasUser
        ? (user.email ?? user.id)
        : 'Not signed in';

    if (kind == SyncStatusKind.localSaveFailed) {
      statusTitle = 'Unable to save locally';
      statusColor = c.error;
      statusIcon = Icons.error_outline_rounded;
    } else if (kind == SyncStatusKind.saving) {
      statusTitle = 'Saving...';
      statusColor = c.accent;
      statusIcon = Icons.save_outlined;
    } else if (kind == SyncStatusKind.syncing) {
      statusTitle = 'Syncing your data...';
      statusColor = c.accent;
      statusIcon = Icons.sync_rounded;
    } else if (kind == SyncStatusKind.synced &&
        syncState.pendingCount == 0 &&
        syncState.failedCount == 0) {
      statusTitle = 'All changes synced';
      statusColor = c.completion;
      statusIcon = Icons.cloud_done_outlined;
    } else if (syncState.wifiOnlyPaused) {
      statusTitle = 'Waiting for Wi-Fi connection';
      statusColor = c.pending;
      statusIcon = Icons.wifi_lock_rounded;
    } else if (kind == SyncStatusKind.authRequired) {
      statusTitle = 'Sync paused — sign in required';
      statusColor = c.pending;
      statusIcon = Icons.lock_clock_outlined;
    } else if (kind == SyncStatusKind.offline) {
      statusTitle = 'Waiting for internet connection';
      statusColor = c.completion;
      statusIcon = Icons.check_circle_rounded;
    } else if (kind == SyncStatusKind.failed) {
      statusTitle = 'Sync failed — retry available';
      statusColor = c.pending;
      statusIcon = Icons.sync_problem_outlined;
    } else {
      statusTitle =
          syncState.pendingCount > 0 ? 'Changes pending' : 'Saved locally';
      statusColor = c.completion;
      statusIcon = Icons.check_circle_rounded;
    }

    final summaryParts = <String>[
      if (syncState.lastSyncedAt != null)
        'Last synced ${_formatSyncTime(syncState.lastSyncedAt!)}'
      else
        'Waiting for cloud sync',
      if (syncState.pendingCount > 0) '${syncState.pendingCount} pending',
      if (syncState.failedCount > 0) '${syncState.failedCount} failed',
      if (syncState.conflictCount > 0) '${syncState.conflictCount} resolved',
    ];
    final diag = syncState.localErrorMessage ?? syncState.errorMessage;
    final hasDiag = diag != null && diag.trim().isNotEmpty;

    return SettingsSurfaceCard(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(statusIcon, color: statusColor, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusTitle,
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summaryParts.join(' • '),
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (onRetrySync != null && kind != SyncStatusKind.syncing)
                TextButton(
                  onPressed: onRetrySync,
                  style: TextButton.styleFrom(
                    foregroundColor: c.accent,
                    minimumSize: const Size(48, 36),
                  ),
                  child: Text(
                    (syncState.health == SyncHealth.error ||
                            syncState.failedCount > 0)
                        ? 'Retry sync'
                        : 'Sync now',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (prefsProvider != null)
          SettingsToggleTile(
            icon: Icons.autorenew_rounded,
            title: 'Automatic Synchronization',
            subtitle: 'Keep local changes saved even when disabled',
            value: prefsProvider.preferences.autoSyncEnabled,
            onChanged: (v) => prefsProvider.updatePreferences(
              (p) => p.copyWith(autoSyncEnabled: v),
            ),
          ),
        if (prefsProvider != null)
          SettingsToggleTile(
            icon: Icons.wifi_rounded,
            title: 'Sync Over Wi-Fi Only',
            subtitle: 'Pause background sync on cellular connections',
            value: prefsProvider.preferences.wifiOnlySync,
            onChanged: (v) => prefsProvider.updatePreferences(
              (p) => p.copyWith(wifiOnlySync: v),
            ),
          ),
        SettingsNavTile(
          icon: Icons.account_circle_outlined,
          title: 'Connected Account',
          subtitle: connectedAccount,
          trailingText: hasUser ? 'Active' : 'Offline',
        ),
        SettingsNavTile(
          icon: Icons.backup_outlined,
          title: 'Cloud Backup, Storage & Restore',
          subtitle: 'Local storage stats, CSV / JSON export, non-destructive restore',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DataManagementScreen(
                syncListenable: syncListenable,
                onSyncNow: onRetrySync,
                onRetryFailed: onRetrySync,
              ),
            ),
          ),
        ),
        if (hasDiag)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 16),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              iconColor: c.textSecondary,
              collapsedIconColor: c.textMuted,
              title: Text(
                'Synchronization details',
                style: GoogleFonts.plusJakartaSans(
                  color: c.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    diag,
                    style: GoogleFonts.plusJakartaSans(
                      color: c.textSecondary,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _toggleAppLock(
    BuildContext context,
    PreferencesProvider prefsProvider,
    bool enable,
  ) async {
    User? user;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (_) {}
    if (user == null) return;
    final lockService = AppLockService();

    if (enable) {
      final hasPin = await lockService.hasPin(user.id);
      if (!hasPin && context.mounted) {
        final created = await PinSetupDialog.show(
          context,
          userId: user.id,
          hasExistingPin: false,
          lockService: lockService,
        );
        if (created != true) return;
      }
      await prefsProvider.updatePreferences(
        (p) => p.copyWith(appLockEnabled: true),
      );
    } else {
      await lockService.clearPin(user.id);
      await prefsProvider.updatePreferences(
        (p) => p.copyWith(appLockEnabled: false),
      );
    }
  }

  void _showLanguageDialog(BuildContext context) {
    final c = context.appColors;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          'Language',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'English (en) is currently active. Additional languages will appear once translations are bundled.',
          style: GoogleFonts.plusJakartaSans(
            color: c.textSecondary,
            fontSize: 13,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final c = context.appColors;
    User? user;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (_) {}

    int pendingCount = 0;
    if (user != null) {
      try {
        final counts = await SyncOutboxRepository().getCounts(user.id);
        pendingCount = counts.totalUnsynced;
      } catch (_) {}
    }

    if (pendingCount > 0 && onSyncAndWait != null) {
      await onSyncAndWait!();
      if (user != null) {
        try {
          final counts = await SyncOutboxRepository().getCounts(user.id);
          pendingCount = counts.totalUnsynced;
        } catch (_) {}
      }
    }

    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          'Sign Out',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          pendingCount > 0
              ? 'You still have $pendingCount unsynchronized change(s). If you sign out now, those changes stay safely saved on this device for your account and cannot be viewed by another account.'
              : 'Are you sure you want to sign out of HabitFlow?',
          style: GoogleFonts.plusJakartaSans(
            color: c.textSecondary,
            fontSize: 13,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(color: c.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Sign Out',
              style: GoogleFonts.plusJakartaSans(
                color: c.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      // Clear only active in-memory provider state; persisted local SQLite rows
      // remain strictly owner-isolated by user_id so pending sync survives sign-out.
      context.read<HabitsProvider?>()?.clear();
      context.read<TasksProvider?>()?.clear();
      context.read<ProfileProvider?>()?.clear();
      context.read<PreferencesProvider?>()?.clear();
      await AuthRemoteDatasource().signOut();
    }
  }

  String _formatSyncTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} $hh:$mm';
  }
}

class _ProfileSyncBadge extends StatelessWidget {
  const _ProfileSyncBadge({required this.syncState});

  final SyncUiState syncState;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final kind = syncState.resolvedKind;
    late final Color color;
    late final IconData icon;
    late final String label;

    if (kind == SyncStatusKind.localSaveFailed) {
      color = c.error;
      icon = Icons.error_outline_rounded;
      label = 'Unable to save locally';
    } else if (kind == SyncStatusKind.syncing) {
      color = c.accent;
      icon = Icons.sync_rounded;
      label = 'Syncing…';
    } else if (kind == SyncStatusKind.synced &&
        syncState.pendingCount == 0 &&
        syncState.failedCount == 0) {
      color = c.completion;
      icon = Icons.cloud_done_outlined;
      label = 'All changes synced';
    } else {
      color = c.completion;
      icon = Icons.check_circle_rounded;
      label = 'Saved locally';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
