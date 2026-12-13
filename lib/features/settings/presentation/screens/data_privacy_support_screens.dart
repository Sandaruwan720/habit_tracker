import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/database/database_helper.dart';
import '../../../../core/database/sync_manager.dart';
import '../../../../core/providers/habits_provider.dart';
import '../../../../core/providers/preferences_provider.dart';
import '../../../../core/providers/profile_provider.dart';
import '../../../../core/providers/tasks_provider.dart';
import '../../../../core/security/app_lock_service.dart';
import '../../../../core/sync/data_export_backup_service.dart';
import '../../../../theme/app_colors.dart';
import '../widgets/settings_components.dart';

class DataManagementScreen extends StatefulWidget {
  const DataManagementScreen({
    super.key,
    this.syncListenable,
    this.onSyncNow,
    this.onRetryFailed,
    this.onVerifyLocalDb,
    this.onCheckSupabase,
    this.exportService,
  });

  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onSyncNow;
  final VoidCallback? onRetryFailed;
  final Future<DatabaseVerificationResult> Function()? onVerifyLocalDb;
  final Future<SupabaseHealthResult> Function()? onCheckSupabase;
  final DataExportBackupService? exportService;

  @override
  State<DataManagementScreen> createState() => _DataManagementScreenState();
}

class _DataManagementScreenState extends State<DataManagementScreen> {
  bool _busy = false;
  bool _checkingHealth = false;
  late final DataExportBackupService _exportService;
  DatabaseVerificationResult? _dbVerification;
  SupabaseHealthResult? _supabaseHealth;
  LocalStorageStats? _stats;

  @override
  void initState() {
    super.initState();
    _exportService = widget.exportService ?? DataExportBackupService();
    _refreshLocalMetrics();
  }

  String? get _userId {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  String? get _userEmail {
    try {
      return Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }

  Future<void> _refreshLocalMetrics() async {
    final uid = _userId;
    try {
      final dbRes =
          await (widget.onVerifyLocalDb?.call() ?? DatabaseHelper.verifyDatabase());
      LocalStorageStats? stats;
      if (uid != null) {
        stats = await DatabaseHelper.getLocalStorageStats(uid);
      }
      if (!mounted) return;
      setState(() {
        _dbVerification = dbRes;
        if (stats != null) _stats = stats;
      });
    } catch (_) {}
  }

  Future<void> _verifyLocalDb() async {
    final c = context.appColors;
    setState(() => _checkingHealth = true);
    try {
      await _refreshLocalMetrics();
      if (!mounted) return;
      final ok = _dbVerification?.isHealthy ?? false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Local database verified (${_dbVerification?.integrityResult ?? 'ok'}).'
                : 'Local database check reported an issue: ${_dbVerification?.errorMessage ?? 'unavailable'}',
          ),
          backgroundColor: ok ? c.completion : c.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _checkingHealth = false);
    }
  }

  Future<SupabaseHealthResult> _defaultCheckSupabase() async {
    final checkedAt = DateTime.now().toUtc();
    final uid = _userId;
    if (uid == null) {
      return SupabaseHealthResult(
        isConnected: false,
        isAuthenticated: false,
        habitsReachable: false,
        preferencesReachable: false,
        statusMessage: 'Sign in required before checking Supabase',
        checkedAt: checkedAt,
      );
    }
    final sw = Stopwatch()..start();
    bool habitsOk = false;
    bool prefsOk = false;
    String? err;
    try {
      await Supabase.instance.client
          .from('habits')
          .select('id')
          .eq('user_id', uid)
          .limit(1);
      habitsOk = true;
    } catch (e) {
      err = e.toString();
    }
    try {
      await Supabase.instance.client
          .from('user_preferences')
          .select('user_id')
          .eq('user_id', uid)
          .limit(1);
      prefsOk = true;
    } catch (e) {
      err ??= e.toString();
    }
    sw.stop();
    final connected = habitsOk && prefsOk;
    return SupabaseHealthResult(
      isConnected: connected,
      isAuthenticated: true,
      userId: uid,
      habitsReachable: habitsOk,
      preferencesReachable: prefsOk,
      latencyMs: sw.elapsedMilliseconds,
      statusMessage: connected
          ? 'Connected (${sw.elapsedMilliseconds} ms)'
          : (err ?? 'Supabase check failed'),
      checkedAt: checkedAt,
    );
  }

  Future<void> _checkSupabaseConnection() async {
    final c = context.appColors;
    setState(() => _checkingHealth = true);
    try {
      final result = await (widget.onCheckSupabase?.call() ??
          _defaultCheckSupabase());
      if (!mounted) return;
      setState(() => _supabaseHealth = result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.statusMessage),
          backgroundColor: result.isConnected ? c.completion : c.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _checkingHealth = false);
    }
  }

  Future<void> _copySanitizedDiagnostics() async {
    final c = context.appColors;
    await _refreshLocalMetrics();
    final sync = widget.syncListenable?.value;
    final supa = _supabaseHealth;
    final db = _dbVerification;
    final stats = _stats;

    final buf = StringBuffer()
      ..writeln('HabitFlow Sanitized Diagnostics (${DateTime.now().toUtc().toIso8601String()})')
      ..writeln('Local DB Initialized: ${db?.isInitialized ?? DatabaseHelper.isInitialized}')
      ..writeln('Local DB Backend: ${db?.backend ?? DatabaseHelper.storageBackendLabel}')
      ..writeln('Local DB Persistent: ${db?.isPersistent ?? DatabaseHelper.isPersistentStorageAvailable}')
      ..writeln('Local DB Integrity: ${db?.integrityResult ?? 'not run'}')
      ..writeln('Auth Status: ${_userId != null ? 'authenticated (${_userEmail ?? 'user'})' : 'signed out'}')
      ..writeln('Supabase Status: ${supa?.statusMessage ?? 'not checked'}')
      ..writeln('Last Local Save: ${DatabaseHelper.lastLocalSaveAt?.toUtc().toIso8601String() ?? 'none'}')
      ..writeln('Last Cloud Sync: ${sync?.lastSyncedAt?.toUtc().toIso8601String() ?? 'never'}')
      ..writeln('Pending Ops: ${stats?.pendingOutboxCount ?? sync?.pendingCount ?? 0}')
      ..writeln('Failed Ops: ${stats?.failedOutboxCount ?? sync?.failedCount ?? 0}')
      ..writeln('Next Scheduled Retry: ${stats?.nextScheduledRetryAt?.toUtc().toIso8601String() ?? 'none'}');

    if (stats != null) {
      buf.writeln(
        'Entities: habits=${stats.habitsCount}, logs=${stats.logsCount}, tasks=${stats.tasksCount}, profiles=${stats.profilesCount}, prefs=${stats.preferencesCount}',
      );
    }
    final err = sync?.localErrorMessage ??
        sync?.errorMessage ??
        stats?.lastOutboxError ??
        db?.errorMessage;
    if (err != null && err.isNotEmpty) {
      buf.writeln('Last Error: $err');
    }

    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Sanitized diagnostics copied to clipboard.'),
        backgroundColor: c.completion,
      ),
    );
  }

  Future<void> _exportData({required bool asCsv}) async {
    final uid = _userId;
    if (uid == null) return;
    final c = context.appColors;
    setState(() => _busy = true);
    try {
      final content = asCsv
          ? await _exportService.exportUserCsv(uid)
          : await _exportService.exportUserJson(uid);
      final ext = asCsv ? 'csv' : 'json';
      final ts = DateTime.now().millisecondsSinceEpoch;
      final savedPath = await _exportService.saveExportToFile(
        content: content,
        filename: 'habitflow_export_$ts.$ext',
      );
      await Clipboard.setData(ClipboardData(text: content));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedPath != null
                ? 'Exported & copied to clipboard ($savedPath).'
                : 'Exported ${ext.toUpperCase()} data copied to clipboard.',
          ),
          backgroundColor: c.completion,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to export local data right now.'),
          backgroundColor: c.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showRestoreDialog() async {
    final uid = _userId;
    if (uid == null) return;
    final c = context.appColors;
    final ctrl = TextEditingController();
    final jsonInput = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          'Restore from JSON Backup',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Paste your HabitFlow JSON backup below. Pending unsynchronized local changes will never be overwritten.',
                style: GoogleFonts.plusJakartaSans(
                  color: c.textSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                maxLines: 6,
                style: GoogleFonts.plusJakartaSans(
                  color: c.textPrimary,
                  fontSize: 12,
                ),
                decoration: InputDecoration(
                  hintText: '{"schema": "habitflow_backup_v1", ...}',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            style: ElevatedButton.styleFrom(
              backgroundColor: c.accent,
              foregroundColor: Colors.white,
            ),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (jsonInput == null || jsonInput.trim().isEmpty || !mounted) return;

    setState(() => _busy = true);
    try {
      final summary = await _exportService.restoreFromJson(
        currentUserId: uid,
        jsonText: jsonInput.trim(),
      );
      if (!mounted) return;
      await context.read<HabitsProvider>().refreshFromLocal();
      if (!mounted) return;
      await context.read<TasksProvider>().refreshFromLocal();
      if (!mounted) return;
      await context.read<ProfileProvider>().refreshFromLocal();
      if (!mounted) return;
      await context.read<PreferencesProvider>().refreshFromLocal();
      if (!mounted) return;
      widget.onSyncNow?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restored ${summary.habitsRestored} habits, ${summary.logsRestored} logs, ${summary.tasksRestored} tasks.',
          ),
          backgroundColor: c.completion,
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: c.error),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Restore failed. Verify the backup JSON content.'),
          backgroundColor: c.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _syncLabel(SyncUiState s) {
    final kind = s.resolvedKind;
    if (kind == SyncStatusKind.localSaveFailed) return 'Local save failed';
    if (kind == SyncStatusKind.saving) return 'Saving...';
    if (kind == SyncStatusKind.syncing) return 'Syncing to cloud...';
    if (kind == SyncStatusKind.synced &&
        s.pendingCount == 0 &&
        s.failedCount == 0) {
      return 'All changes synced';
    }
    if (s.wifiOnlyPaused) return 'Waiting for Wi-Fi connection';
    if (kind == SyncStatusKind.authRequired) {
      return 'Authentication required';
    }
    if (kind == SyncStatusKind.offline) {
      return 'Offline — changes saved locally';
    }
    if (kind == SyncStatusKind.failed) {
      return 'Cloud sync failed — local data protected';
    }
    if (s.pendingCount > 0) return 'Saved locally — waiting for sync';
    return 'Saved locally';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final prefsProvider = context.watch<PreferencesProvider>();
    final autoSync = prefsProvider.preferences.autoSyncEnabled;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          'Data & Synchronization',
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
              const SettingsSectionHeader(title: 'Synchronization Status'),
              if (widget.syncListenable != null)
                ValueListenableBuilder<SyncUiState>(
                  valueListenable: widget.syncListenable!,
                  builder: (_, s, _) {
                    final diag = s.localErrorMessage ?? s.errorMessage;
                    return SettingsSurfaceCard(
                      children: [
                        SettingsNavTile(
                          icon: Icons.cloud_sync_outlined,
                          title: _syncLabel(s),
                          subtitle: s.lastSyncedAt != null
                              ? 'Last synced: ${s.lastSyncedAt!.toLocal()} • Pending: ${s.pendingCount} • Failed: ${s.failedCount}'
                              : 'Pending: ${s.pendingCount} • Failed: ${s.failedCount}',
                          trailing: widget.onSyncNow != null &&
                                  s.resolvedKind != SyncStatusKind.syncing
                              ? TextButton(
                                  onPressed: widget.onSyncNow,
                                  child: Text(
                                    s.failedCount > 0
                                        ? 'Retry Failed'
                                        : 'Sync Now',
                                  ),
                                )
                              : null,
                        ),
                        SettingsToggleTile(
                          icon: Icons.autorenew_rounded,
                          title: 'Automatic Cloud Sync',
                          subtitle: 'Sync changes automatically when online',
                          value: autoSync,
                          onChanged: (v) => prefsProvider.updatePreferences(
                            (p) => p.copyWith(autoSyncEnabled: v),
                          ),
                        ),
                        SettingsToggleTile(
                          icon: Icons.wifi_rounded,
                          title: 'Wi-Fi-Only Synchronization',
                          subtitle: 'Delay background cloud sync on cellular data',
                          value: prefsProvider.preferences.wifiOnlySync,
                          onChanged: (v) => prefsProvider.updatePreferences(
                            (p) => p.copyWith(wifiOnlySync: v),
                          ),
                        ),
                        if (diag != null && diag.trim().isNotEmpty)
                          Theme(
                            data: Theme.of(context).copyWith(
                              dividerColor: Colors.transparent,
                            ),
                            child: ExpansionTile(
                              title: Text(
                                'Synchronization Diagnostics',
                                style: GoogleFonts.plusJakartaSans(
                                  color: c.textSecondary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              childrenPadding:
                                  const EdgeInsets.fromLTRB(16, 0, 16, 14),
                              children: [
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    diag,
                                    style: GoogleFonts.plusJakartaSans(
                                      color: c.textSecondary,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              const SizedBox(height: 22),
              const SettingsSectionHeader(title: 'Data Health & Diagnostics'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.storage_rounded,
                    title:
                        'Local Database (${_dbVerification?.isInitialized ?? DatabaseHelper.isInitialized ? "Initialized" : "Closed"})',
                    subtitle:
                        '${_dbVerification?.backend ?? DatabaseHelper.storageBackendLabel} • Persistent: ${(_dbVerification?.isPersistent ?? DatabaseHelper.isPersistentStorageAvailable) ? "Yes" : "Unavailable"}',
                    trailingText:
                        _dbVerification?.integrityResult.toUpperCase() ?? '',
                  ),
                  SettingsNavTile(
                    icon: Icons.cloud_queue_rounded,
                    title: 'Supabase Connection & Auth',
                    subtitle:
                        '${_userId != null ? "Authenticated (${_userEmail ?? "active user"})" : "Not signed in"} • ${_supabaseHealth?.statusMessage ?? "Tap Check Supabase to verify"}',
                    trailingText: _supabaseHealth == null
                        ? ''
                        : (_supabaseHealth!.isConnected ? 'OK' : 'Issue'),
                  ),
                  if (_stats != null) ...[
                    SettingsNavTile(
                      icon: Icons.dataset_outlined,
                      title: 'Local Records by Entity',
                      subtitle:
                          'Habits: ${_stats!.habitsCount} • Logs: ${_stats!.logsCount} • Tasks: ${_stats!.tasksCount} • Profiles: ${_stats!.profilesCount} • Prefs: ${_stats!.preferencesCount}',
                      trailingText: '${_stats!.totalRecords} total',
                    ),
                    SettingsNavTile(
                      icon: Icons.sync_alt_rounded,
                      title: 'Outbox Queue & Timestamps',
                      subtitle:
                          'Pending: ${_stats!.pendingOutboxCount} • Failed: ${_stats!.failedOutboxCount} • Last local save: ${DatabaseHelper.lastLocalSaveAt?.toLocal().toString().substring(0, 19) ?? "none"}\n'
                          'Next retry: ${_stats!.nextScheduledRetryAt?.toLocal().toString().substring(0, 19) ?? "none"}',
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (widget.onSyncNow != null)
                          OutlinedButton.icon(
                            onPressed: _checkingHealth ? null : widget.onSyncNow,
                            icon: const Icon(Icons.sync_rounded, size: 16),
                            label: const Text('Sync Now'),
                          ),
                        if (widget.onRetryFailed != null ||
                            widget.onSyncNow != null)
                          OutlinedButton.icon(
                            onPressed: _checkingHealth
                                ? null
                                : (widget.onRetryFailed ?? widget.onSyncNow),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Retry Failed Operations'),
                          ),
                        OutlinedButton.icon(
                          onPressed: _checkingHealth ? null : _verifyLocalDb,
                          icon: const Icon(Icons.verified_outlined, size: 16),
                          label: const Text('Verify Local Database'),
                        ),
                        OutlinedButton.icon(
                          onPressed:
                              _checkingHealth ? null : _checkSupabaseConnection,
                          icon: const Icon(Icons.cloud_done_outlined, size: 16),
                          label: const Text('Check Supabase Connection'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _copySanitizedDiagnostics,
                          icon: const Icon(Icons.copy_all_outlined, size: 16),
                          label: const Text('Copy Sanitized Diagnostics'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const SettingsSectionHeader(title: 'Export, Backup & Restore'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.table_chart_outlined,
                    title: 'Export Data as CSV',
                    subtitle: 'Habits, logs, and tasks spreadsheet format',
                    onTap: _busy ? null : () => _exportData(asCsv: true),
                  ),
                  SettingsNavTile(
                    icon: Icons.data_object_rounded,
                    title: 'Export Full Backup (JSON)',
                    subtitle: 'Profile, preferences, habits, logs, and tasks',
                    onTap: _busy ? null : () => _exportData(asCsv: false),
                  ),
                  SettingsNavTile(
                    icon: Icons.restore_rounded,
                    title: 'Restore from JSON Backup',
                    subtitle: 'Non-destructive merge preserving pending edits',
                    onTap: _busy ? null : _showRestoreDialog,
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

class PinSetupDialog extends StatefulWidget {
  const PinSetupDialog({
    super.key,
    required this.userId,
    required this.hasExistingPin,
    this.lockService,
  });

  final String userId;
  final bool hasExistingPin;
  final AppLockService? lockService;

  static Future<bool?> show(
    BuildContext context, {
    required String userId,
    required bool hasExistingPin,
    AppLockService? lockService,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) => PinSetupDialog(
        userId: userId,
        hasExistingPin: hasExistingPin,
        lockService: lockService,
      ),
    );
  }

  @override
  State<PinSetupDialog> createState() => _PinSetupDialogState();
}

class _PinSetupDialogState extends State<PinSetupDialog> {
  final _currentCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _pinCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final service = widget.lockService ?? AppLockService();
    if (widget.hasExistingPin) {
      final ok = await service.verifyPin(
        userId: widget.userId,
        pin: _currentCtrl.text.trim(),
      );
      if (!ok) {
        setState(() => _error = 'Current PIN is incorrect.');
        return;
      }
    }
    final pin = _pinCtrl.text.trim();
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) {
      setState(() => _error = 'Enter a 4 to 8 digit numeric PIN.');
      return;
    }
    if (pin != _confirmCtrl.text.trim()) {
      setState(() => _error = 'PIN entries do not match.');
      return;
    }
    await service.setPin(userId: widget.userId, pin: pin);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        widget.hasExistingPin ? 'Change App Lock PIN' : 'Set App Lock PIN',
        style: GoogleFonts.plusJakartaSans(
          color: c.textPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.hasExistingPin) ...[
            TextField(
              controller: _currentCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Current PIN'),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _pinCtrl,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'New PIN (4–8 digits)'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _confirmCtrl,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Confirm PIN'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: c.error, fontSize: 12)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: c.accent,
            foregroundColor: Colors.white,
          ),
          child: const Text('Save PIN'),
        ),
      ],
    );
  }
}

class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.userId,
    required this.lockEnabled,
    required this.child,
    this.lockService,
  });

  final String userId;
  final bool lockEnabled;
  final Widget child;
  final AppLockService? lockService;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final _pinCtrl = TextEditingController();
  bool _unlocked = true;
  bool _checking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkInitialLock();
  }

  @override
  void didUpdateWidget(covariant AppLockGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lockEnabled != widget.lockEnabled ||
        oldWidget.userId != widget.userId) {
      _checkInitialLock();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && widget.lockEnabled) {
      _checkInitialLock();
    }
  }

  Future<void> _checkInitialLock() async {
    if (!widget.lockEnabled) {
      if (mounted) setState(() => _unlocked = true);
      return;
    }
    final hasPin =
        await (widget.lockService ?? AppLockService()).hasPin(widget.userId);
    if (mounted) {
      setState(() => _unlocked = !hasPin);
    }
  }

  Future<void> _unlock() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    final ok = await (widget.lockService ?? AppLockService()).verifyPin(
      userId: widget.userId,
      pin: _pinCtrl.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      _pinCtrl.clear();
      setState(() {
        _unlocked = true;
        _checking = false;
      });
    } else {
      setState(() {
        _checking = false;
        _error = 'Incorrect PIN. Please try again.';
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocked || !widget.lockEnabled) return widget.child;
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded, color: c.accent, size: 48),
                const SizedBox(height: 16),
                Text(
                  'HabitFlow Locked',
                  style: GoogleFonts.plusJakartaSans(
                    color: c.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Enter your PIN to access your habits and profile.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    color: c.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => _unlock(),
                  decoration: InputDecoration(
                    labelText: 'PIN',
                    filled: true,
                    fillColor: c.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: TextStyle(color: c.error, fontSize: 12.5)),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _checking ? null : _unlock,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    backgroundColor: c.accent,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Unlock'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PolicyDocumentScreen extends StatelessWidget {
  const PolicyDocumentScreen({
    super.key,
    required this.title,
    required this.sections,
  });

  final String title;
  final List<(String heading, String body)> sections;

  factory PolicyDocumentScreen.privacyPolicy() => const PolicyDocumentScreen(
        title: 'Privacy Policy',
        sections: [
          (
            'Data Ownership & Storage',
            'Your habits, completions, tasks, preferences, and profile data are stored locally on your device first and synced to your private Supabase account using owner-scoped Row Level Security.',
          ),
          (
            'Profile Pictures',
            'Uploaded profile pictures are stored in a private storage bucket under your user ID path and are accessible only by your authenticated session.',
          ),
          (
            'Export & Account Deletion',
            'You can export your complete data in JSON or CSV formats at any time, or permanently delete your account and cloud storage files from Privacy & Security settings.',
          ),
        ],
      );

  factory PolicyDocumentScreen.terms() => const PolicyDocumentScreen(
        title: 'Terms & Conditions',
        sections: [
          (
            'Personal Productivity Tool',
            'HabitFlow is provided to help you track personal habits, routines, and daily tasks across devices.',
          ),
          (
            'Account Security',
            'You are responsible for safeguarding your login credentials and optional device App Lock PIN.',
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          title,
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
          child: ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: sections.length,
            separatorBuilder: (_, _) => const SizedBox(height: 16),
            itemBuilder: (_, i) {
              final (heading, body) = sections[i];
              return SettingsSurfaceCard(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    heading,
                    style: GoogleFonts.plusJakartaSans(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    body,
                    style: GoogleFonts.plusJakartaSans(
                      color: c.textSecondary,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key, this.syncListenable});

  final ValueListenable<SyncUiState>? syncListenable;

  static const List<(String q, String a)> _faqs = [
    (
      'How does offline mode work?',
      'All habits, completions, tasks, and profile edits save immediately to your device database and sync automatically when internet connectivity returns.',
    ),
    (
      'What does "Saved locally" mean?',
      'Your latest changes are safely persisted on this device and queued for cloud synchronization.',
    ),
    (
      'How do I back up or move my data?',
      'Open Settings → Data & Synchronization to export your data as CSV or JSON, or restore from a JSON backup.',
    ),
  ];

  Future<void> _copyDiagnosticReport(BuildContext context) async {
    final c = context.appColors;
    final syncState = syncListenable?.value;
    final report = [
      'App: HabitFlow v1.0.0+1',
      'Platform: $defaultTargetPlatform (web=$kIsWeb)',
      if (syncState != null) ...[
        'Sync status: ${syncState.resolvedKind.name}',
        'Pending queue items: ${syncState.pendingCount}',
        'Failed items: ${syncState.failedCount}',
        if (syncState.errorMessage != null)
          'Diagnostic note: ${syncState.errorMessage}',
      ],
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: report));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Diagnostic summary copied to clipboard for support.',
        ),
        backgroundColor: c.completion,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          'Help & Support',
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
              const SettingsSectionHeader(title: 'Frequently Asked Questions'),
              SettingsSurfaceCard(
                children: _faqs
                    .map(
                      (item) => Theme(
                        data: Theme.of(context).copyWith(
                          dividerColor: Colors.transparent,
                        ),
                        child: ExpansionTile(
                          title: Text(
                            item.$1,
                            style: GoogleFonts.plusJakartaSans(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          childrenPadding:
                              const EdgeInsets.fromLTRB(16, 0, 16, 14),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                item.$2,
                                style: GoogleFonts.plusJakartaSans(
                                  color: c.textSecondary,
                                  fontSize: 13,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 22),
              const SettingsSectionHeader(title: 'Diagnostics & Support'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.bug_report_outlined,
                    title: 'Report a Problem / Copy Diagnostics',
                    subtitle: 'Copies app version & sanitized sync health summary',
                    onTap: () => _copyDiagnosticReport(context),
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
                    trailingText: 'v1.0.0 (Build 1)',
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
