import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/services/local_backup_service.dart';

void main() {
  final service = LocalBackupService();
  final habit = Habit(
    isDone: true,
    lastUpdated: DateTime(2026, 12, 17),
    currentStreak: 3,
    highestStreak: 8,
    lastStreakUpdate: DateTime(2026, 12, 17),
    scheduledDays: const [1, 3, 5],
    reminders: [HabitReminder(timeMinutes: 480, notificationIdBase: 12000)],
  );

  test('encrypted backup round-trips habit data and preferences', () async {
    final bytes = await service.encode(
      habits: {'Read': habit},
      heatmap: {'2026-12-17': 1},
      habitLogs: {'Read|2026-12-17': true},
      settings: {'example': 1},
      isLight: true,
      passphrase: 'good-passphrase',
    );

    final restored = await service.decode(bytes, passphrase: 'good-passphrase');

    expect(restored.habits['Read']?.scheduledDays, [1, 3, 5]);
    expect(restored.habits['Read']?.effectiveReminders.single.timeMinutes, 480);
    expect(restored.heatmap['2026-12-17'], 1);
    expect(restored.habitLogs['Read|2026-12-17'], isTrue);
    expect(restored.settings['example'], 1);
    expect(restored.isLight, isTrue);
  });

  test('rejects a wrong passphrase and modified backup', () async {
    final bytes = await service.encode(
      habits: {'Read': habit},
      heatmap: {},
      habitLogs: {},
      settings: {},
      isLight: false,
      passphrase: 'good-passphrase',
    );

    await expectLater(
      service.decode(bytes, passphrase: 'wrong-passphrase'),
      throwsA(isA<BackupAuthenticationException>()),
    );

    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final ciphertext = envelope['ciphertext'] as String;
    envelope['ciphertext'] =
        '${ciphertext[0] == 'A' ? 'B' : 'A'}${ciphertext.substring(1)}';
    await expectLater(
      service.decode(
        utf8.encode(jsonEncode(envelope)),
        passphrase: 'good-passphrase',
      ),
      throwsA(isA<BackupAuthenticationException>()),
    );
  });
}
