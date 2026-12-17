import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive/hive.dart';

import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/bloc/theme_bloc.dart';
import 'package:track/services/local_backup_service.dart';
import 'package:track/theme/colors.dart';
import 'package:track/widgets/app_notification.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  HabitLoaded? _lastLoaded;
  String? _backupAction;
  final LocalBackupService _backupService = LocalBackupService();

  bool get _backupInProgress => _backupAction != null;
  bool get _isExporting => _backupAction == 'export';
  bool get _isImporting => _backupAction == 'import';

  @override
  void initState() {
    super.initState();
    context.read<HabitBloc>().add(GetHabit());
  }

  Future<void> _confirmRestore(String habitName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restore habit?'),
        content: Text(
          '"$habitName" and its saved tracking history will be restored to '
          'your active habits.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      context.read<HabitBloc>().add(UnarchiveHabit(habitName));
    }
  }

  Future<String?> _requestPassphrase({required bool confirm}) async {
    var passphrase = '';
    var confirmation = '';
    String? error;
    var showPassphrase = false;
    var showConfirmation = false;
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 16,
          ),
          titlePadding: EdgeInsets.zero,
          contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
          title: _backupDialogHeader(
            context,
            confirm ? 'Set backup passphrase' : 'Unlock backup',
            confirm ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                confirm
                    ? 'Choose a secret phrase to lock this backup. You will '
                          'need it to restore.'
                    : 'Enter the phrase used to lock this backup.',
              ),
              const SizedBox(height: 12),
              TextField(
                autofocus: true,
                obscureText: !showPassphrase,
                onChanged: (value) => passphrase = value,
                decoration: InputDecoration(
                  labelText: 'Passphrase',
                  suffixIcon: IconButton(
                    tooltip: showPassphrase
                        ? 'Hide passphrase'
                        : 'Show passphrase',
                    onPressed: () =>
                        setDialogState(() => showPassphrase = !showPassphrase),
                    icon: Icon(
                      showPassphrase
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
              ),
              if (confirm)
                TextField(
                  obscureText: !showConfirmation,
                  onChanged: (value) => confirmation = value,
                  decoration: InputDecoration(
                    labelText: 'Confirm passphrase',
                    suffixIcon: IconButton(
                      tooltip: showConfirmation
                          ? 'Hide confirmation'
                          : 'Show confirmation',
                      onPressed: () => setDialogState(
                        () => showConfirmation = !showConfirmation,
                      ),
                      icon: Icon(
                        showConfirmation
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (passphrase.trim().length < 8) {
                  setDialogState(() => error = 'Use at least 8 characters.');
                  return;
                }
                if (confirm && passphrase != confirmation) {
                  setDialogState(() => error = 'Passphrases do not match.');
                  return;
                }
                Navigator.pop(dialogContext, passphrase);
              },
              child: Text(confirm ? 'Continue' : 'Unlock'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _backupDialogHeader(
    BuildContext context,
    String title,
    IconData icon,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? AppColors.greylight : AppColors.greydark;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.blackdark : AppColors.green3,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Row(
        children: [
          Icon(icon, color: foreground),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: foreground,
                fontFamily: 'schibstedGrotesk',
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _datedBackupFileName() {
    final now = DateTime.now();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    final timestamp =
        '${now.year}-${twoDigits(now.month)}-${twoDigits(now.day)}_'
        '${twoDigits(now.hour)}-${twoDigits(now.minute)}-${twoDigits(now.second)}';
    return 'flux_backup_$timestamp.${LocalBackupService.extension}';
  }

  Future<void> _exportBackup() async {
    final passphrase = await _requestPassphrase(confirm: true);
    if (!mounted || passphrase == null) {
      return;
    }
    setState(() => _backupAction = 'export');
    try {
      final bytes = await _backupService.encode(
        habits: Hive.box<Habit>('habits').toMap().cast<String, Habit>(),
        heatmap: Hive.box<int>('heatmap').toMap().cast<String, int>(),
        habitLogs: Hive.box('habitLogs').toMap().cast<String, Object?>(),
        settings: Map<dynamic, dynamic>.from(Hive.box('settings').toMap()),
        isLight: context.read<ThemeBloc>().state is ThemeLight,
        passphrase: passphrase,
      );
      final fileName = _datedBackupFileName();
      final uri = FilePicker.supportsSaveFileFromStream
          ? await FilePicker.saveFileFromStream(
              fileName: fileName,
              data: Stream<Uint8List>.value(bytes),
              mimeType: 'application/octet-stream',
              dialogTitle: 'Save FLUX backup',
            )
          : await FilePicker.saveFile(
              fileName: fileName,
              bytes: bytes,
              mimeType: 'application/octet-stream',
              dialogTitle: 'Save FLUX backup',
            );
      if (!mounted) {
        return;
      }
      _showMessage(
        uri == null ? 'Export cancelled.' : 'Backup exported.',
        type: uri == null
            ? AppNotificationType.normal
            : AppNotificationType.success,
      );
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Could not export backup: $error',
          type: AppNotificationType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _backupAction = null);
      }
    }
  }

  Future<void> _importBackup() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Choose a FLUX backup',
      type: FileType.custom,
      allowedExtensions: [LocalBackupService.extension],
    );
    if (!mounted || files.isEmpty) {
      return;
    }

    final file = files.single;
    if (file.extension?.toLowerCase() != LocalBackupService.extension) {
      _showMessage(
        'Choose a .${LocalBackupService.extension} backup file.',
        type: AppNotificationType.error,
      );
      return;
    }
    final length = await file.length();
    if (length == null || length > 25 * 1024 * 1024) {
      _showMessage(
        'This backup file is unavailable or too large.',
        type: AppNotificationType.error,
      );
      return;
    }
    final passphrase = await _requestPassphrase(confirm: false);
    if (!mounted || passphrase == null) {
      return;
    }

    setState(() => _backupAction = 'import');
    try {
      final bytes = await file.readAsBytes();
      final backup = await _backupService.decode(
        Uint8List.fromList(bytes),
        passphrase: passphrase,
      );
      if (!mounted) {
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 16,
          ),
          titlePadding: EdgeInsets.zero,
          contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
          title: _backupDialogHeader(
            dialogContext,
            'Replace all app data?',
            Icons.warning_amber_rounded,
          ),
          content: const Text(
            'Importing this backup will completely replace the habits, '
            'completion history, heatmap, archived habits, reminders, settings, '
            'and theme currently on this device. This cannot be undone. '
            'Invalid or modified backups will be rejected.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Replace data'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) {
        return;
      }
      await context.read<HabitBloc>().replaceWithBackup(backup);
      if (!mounted) {
        return;
      }
      context.read<ThemeBloc>().add(SetTheme(backup.isLight));
      _showMessage(
        'Backup imported. Your previous app data was replaced.',
        type: AppNotificationType.success,
      );
    } on BackupAuthenticationException {
      if (mounted) {
        _showMessage(
          'Incorrect passphrase. Check it and try again. The backup may also '
          'have been modified.',
          type: AppNotificationType.error,
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Could not import backup: $error',
          type: AppNotificationType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _backupAction = null);
      }
    }
  }

  void _showMessage(
    String message, {
    AppNotificationType type = AppNotificationType.normal,
  }) {
    AppNotification.show(context, message, type: type);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.greylight : AppColors.greydark;
    final mutedColor = isDark
        ? AppColors.greylight.withValues(alpha: 0.6)
        : AppColors.greydark.withValues(alpha: 0.55);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Settings',
          style: TextStyle(
            fontFamily: 'schibstedGrotesk',
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
      body: BlocBuilder<HabitBloc, HabitState>(
        builder: (context, state) {
          if (state is HabitLoaded) {
            _lastLoaded = state;
          }
          final data = state is HabitLoaded ? state : _lastLoaded;
          final List<MapEntry<String, Habit>> archived = data == null
              ? <MapEntry<String, Habit>>[]
              : (data.habits.entries
                    .where((entry) => entry.value.archived)
                    .toList()
                  ..sort((a, b) => a.key.compareTo(b.key)));

          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'Appearance',
                  style: TextStyle(
                    fontFamily: 'schibstedGrotesk',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: mutedColor,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              BlocBuilder<ThemeBloc, ThemeState>(
                builder: (context, themeState) {
                  return SwitchListTile(
                    title: Text(
                      'Dark mode',
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 16,
                        color: textColor,
                      ),
                    ),
                    subtitle: Text(
                      'Use the dark theme across the app.',
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 12,
                        color: mutedColor,
                      ),
                    ),
                    value: themeState is ThemeDark,
                    activeThumbColor: AppColors.greenprimary,
                    onChanged: (_) {
                      context.read<ThemeBloc>().add(ToggleTheme());
                    },
                  );
                },
              ),
              const Divider(height: 28),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  'Data transfer',
                  style: TextStyle(
                    fontFamily: 'schibstedGrotesk',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: mutedColor,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.upload_file_outlined),
                title: Text(
                  'Export backup',
                  style: TextStyle(color: textColor),
                ),
                subtitle: Text(
                  'Save an encrypted backup to a location you choose.',
                  style: TextStyle(color: mutedColor),
                ),
                trailing: _isExporting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: _backupInProgress ? null : _exportBackup,
              ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: Text(
                  'Import backup',
                  style: TextStyle(color: textColor),
                ),
                subtitle: Text(
                  'Replace this device’s data with a FLUX backup.',
                  style: TextStyle(color: mutedColor),
                ),
                trailing: _isImporting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: _backupInProgress ? null : _importBackup,
              ),
              const Divider(height: 28),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  'Archived habits',
                  style: TextStyle(
                    fontFamily: 'schibstedGrotesk',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: mutedColor,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              if (archived.isEmpty)
                ListTile(
                  title: Text(
                    'No archived habits',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 15,
                      color: textColor,
                    ),
                  ),
                  subtitle: Text(
                    'Archived habits are hidden from Home and Analytics, '
                    'but their history is kept.',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 12,
                      color: mutedColor,
                    ),
                  ),
                )
              else
                for (final entry in archived)
                  ListTile(
                    title: Text(
                      entry.key,
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),
                    subtitle: Text(
                      entry.value.scheduleLabel,
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 12,
                        color: mutedColor,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: 'Restore',
                      icon: Icon(
                        Icons.unarchive_outlined,
                        color: AppColors.greenprimary,
                      ),
                      onPressed: () {
                        _confirmRestore(entry.key);
                      },
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
