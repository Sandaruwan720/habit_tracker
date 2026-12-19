import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/domain/entities/user_profile.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:habitflow/features/profile/presentation/widgets/user_avatar.dart';
import 'package:material_ui/material_ui.dart';

/// Account profile editor, private avatar management, locale/timezone settings,
/// and account security controls.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayNameController = TextEditingController();
  String? _hydratedProfileVersion;
  String _timezone = 'UTC';
  String _locale = 'en';
  int _weekStartsOn = DateTime.monday;

  @override
  void dispose() {
    _displayNameController.dispose();
    super.dispose();
  }

  void _syncFormWithProfile(UserProfile profile) {
    final token = '${profile.id}:${profile.updatedAt.toIso8601String()}';
    if (_hydratedProfileVersion == token) {
      return;
    }
    _hydratedProfileVersion = token;
    _displayNameController.text = profile.displayName;
    _timezone = profile.timezone;
    _locale = profile.locale;
    _weekStartsOn = profile.weekStartsOn;
  }

  Future<void> _saveProfile() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final ok = await ref
        .read(profileControllerProvider.notifier)
        .saveProfile(
          displayName: _displayNameController.text.trim(),
          timezone: _timezone,
          locale: _locale,
          weekStartsOn: _weekStartsOn,
        );
    if (!mounted) {
      return;
    }
    if (ok) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile updated.')));
    }
  }

  Future<void> _confirmSignOut() async {
    final pending =
        ref.read(outboxSummaryStreamProvider).asData?.value ??
        OutboxSummary.empty;
    final hasPending = pending.hasPendingWork;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out of HabitFlow?'),
        content: Text(
          hasPending
              ? 'You have ${pending.totalUnresolved} unsynced local change(s) waiting in the outbox. '
                    'Signing out keeps them safely stored for this account on this device until you sign back in.'
              : 'Your local profile cache for this session will be cleared on this device. '
                    'Your cloud profile remains safely stored in Supabase.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authActionControllerProvider.notifier).signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(currentAuthStateProvider);
    final profileAsync = ref.watch(profileControllerProvider);
    final colors = context.flowColors;
    final textTheme = context.textTheme;
    final user = authState.user;

    if (user == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Not signed in', style: textTheme.headlineSmall),
              const SizedBox(height: AppSpacing.sm),
              FilledButton(
                onPressed: () => context.go(AppRoutes.login),
                child: const Text('Go to Sign In'),
              ),
            ],
          ),
        ),
      );
    }

    return profileAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) {
        final message = error is AppFailure
            ? error.userMessage
            : 'Could not load profile from Supabase.';
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: AppCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 36,
                      color: colors.danger,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text('Profile Unavailable', style: textTheme.titleLarge),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        FilledButton.icon(
                          onPressed: () => ref
                              .read(profileControllerProvider.notifier)
                              .refresh(),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Retry'),
                        ),
                        OutlinedButton(
                          onPressed: _confirmSignOut,
                          child: const Text('Sign Out'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      data: (viewState) {
        final profile = viewState.profile;
        if (profile == null) {
          return const Center(child: CircularProgressIndicator());
        }
        _syncFormWithProfile(profile);

        final timezoneChoices = <String>{
          ...ProfileOptions.commonTimezones,
          _timezone,
        }.toList();
        final localeChoices = <String, String>{
          ...ProfileOptions.locales,
          if (!ProfileOptions.locales.containsKey(_locale)) _locale: _locale,
        };

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () => context.go(AppRoutes.settings),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Back to Settings'),
                      ),
                      const Spacer(),
                      StatusBadge(
                        label: viewState.isOfflineCache
                            ? 'Offline Cache (Read-only)'
                            : 'Cloud Profile Synced',
                        icon: viewState.isOfflineCache
                            ? Icons.offline_bolt_outlined
                            : Icons.cloud_done_outlined,
                        tone: viewState.isOfflineCache
                            ? StatusTone.warning
                            : StatusTone.success,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (viewState.actionError != null) ...[
                    AppCard(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      backgroundColor: colors.dangerSoft.withValues(alpha: 0.4),
                      borderColor: colors.danger.withValues(alpha: 0.45),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: colors.danger,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              viewState.actionError!,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  const SectionHeader(
                    title: 'Profile & Avatar',
                    subtitle: 'Private profile metadata and owner-scoped avatar stored in Supabase.',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    child: Wrap(
                      spacing: AppSpacing.lg,
                      runSpacing: AppSpacing.md,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        UserAvatar(
                          initials: profile.initials,
                          imageUrl: viewState.avatarUrl,
                          radius: 36,
                          semanticLabel:
                              'Avatar for ${profile.effectiveDisplayName}',
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              profile.effectiveDisplayName,
                              style: textTheme.titleLarge,
                            ),
                            const SizedBox(height: AppSpacing.xxs),
                            Text(user.email, style: textTheme.bodyMedium),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.xs,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: viewState.isSaving
                                      ? null
                                      : () => ref
                                            .read(
                                              profileControllerProvider
                                                  .notifier,
                                            )
                                            .pickAndUploadAvatar(),
                                  icon: const Icon(
                                    Icons.photo_library_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    profile.avatarPath == null
                                        ? 'Upload Photo'
                                        : 'Change Photo',
                                  ),
                                ),
                                if (profile.avatarPath != null)
                                  TextButton.icon(
                                    onPressed: viewState.isSaving
                                        ? null
                                        : () => ref
                                              .read(
                                                profileControllerProvider
                                                    .notifier,
                                              )
                                              .removeAvatar(),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Remove'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppCard(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Personal & Regional Preferences',
                            style: textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _displayNameController,
                            enabled: !viewState.isSaving,
                            decoration: const InputDecoration(
                              labelText: 'Display name',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                            validator: (value) {
                              final trimmed = value?.trim() ?? '';
                              if (trimmed.isEmpty) {
                                return 'Please enter a display name.';
                              }
                              if (trimmed.length > 80) {
                                return 'Display name must be 80 characters or fewer.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.md),
                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _timezone,
                            decoration: const InputDecoration(
                              labelText: 'Timezone',
                              prefixIcon: Icon(Icons.public_outlined),
                            ),
                            items: [
                              for (final tz in timezoneChoices)
                                DropdownMenuItem(
                                  value: tz,
                                  child: Text(
                                    tz,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: viewState.isSaving
                                ? null
                                : (val) {
                                    if (val != null) {
                                      setState(() => _timezone = val);
                                    }
                                  },
                          ),
                          const SizedBox(height: AppSpacing.md),
                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _locale,
                            decoration: const InputDecoration(
                              labelText: 'Language / Locale',
                              prefixIcon: Icon(Icons.translate_rounded),
                            ),
                            items: [
                              for (final entry in localeChoices.entries)
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(
                                    entry.value,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: viewState.isSaving
                                ? null
                                : (val) {
                                    if (val != null) {
                                      setState(() => _locale = val);
                                    }
                                  },
                          ),
                          const SizedBox(height: AppSpacing.md),
                          DropdownButtonFormField<int>(
                            isExpanded: true,
                            initialValue: _weekStartsOn,
                            decoration: const InputDecoration(
                              labelText: 'Week starts on',
                              prefixIcon: Icon(Icons.calendar_today_outlined),
                            ),
                            items: [
                              for (final entry
                                  in ProfileOptions.weekdays.entries)
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(
                                    entry.value,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: viewState.isSaving
                                ? null
                                : (val) {
                                    if (val != null) {
                                      setState(() => _weekStartsOn = val);
                                    }
                                  },
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                              onPressed: viewState.isSaving
                                  ? null
                                  : _saveProfile,
                              icon: viewState.isSaving
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.save_outlined, size: 18),
                              label: const Text('Save Profile'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  const SectionHeader(
                    title: 'Account & Security',
                    subtitle: 'Manage authentication credentials and session.',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Email Address',
                                    style: textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(user.email, style: textTheme.bodyMedium),
                                ],
                              ),
                            ),
                            StatusBadge(
                              label: user.isEmailVerified
                                  ? 'Verified'
                                  : 'Unverified',
                              icon: user.isEmailVerified
                                  ? Icons.verified_outlined
                                  : Icons.mark_email_unread_outlined,
                              tone: user.isEmailVerified
                                  ? StatusTone.success
                                  : StatusTone.warning,
                            ),
                          ],
                        ),
                        const Divider(height: AppSpacing.xl),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () =>
                                  context.go(AppRoutes.changePassword),
                              icon: const Icon(Icons.key_outlined, size: 18),
                              label: const Text('Change Password'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _confirmSignOut,
                              icon: Icon(
                                Icons.logout_rounded,
                                size: 18,
                                color: colors.danger,
                              ),
                              label: Text(
                                'Sign Out',
                                style: TextStyle(color: colors.danger),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
