import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/services/local_backup_service.dart';

Future<Uint8List> _createLegacyBackup(String passphrase) async {
  const format = 'flux-habit-backup';
  const version = 1;
  const iterations = 210000;
  final cipher = AesGcm.with256bits();
  final kdf = Pbkdf2.hmacSha256(iterations: iterations, bits: 256);
  final salt = List<int>.generate(16, (index) => index);
  final nonce = cipher.newNonce();
  final key = await kdf.deriveKey(
    secretKey: SecretKey(utf8.encode(passphrase)),
    nonce: salt,
  );
  final payload = {
    'format': format,
    'version': version,
    'exportedAt': DateTime.utc(2026, 12, 17).toIso8601String(),
    'data': {
      'habits': [
        {
          'name': 'Read',
          'isDone': true,
          'lastUpdated': '2026-12-17T00:00:00.000',
          'currentStreak': 1,
          'highestStreak': 1,
          'lastStreakUpdate': '2026-12-17T00:00:00.000',
          'scheduledDays': [1, 2, 3, 4, 5, 6, 7],
          'archived': false,
          'archivedAt': null,
          'reminderMinutes': null,
          'reminderIdBase': null,
          'reminders': [],
        },
      ],
      'heatmap': {'2026-12-17': 1},
      'habitLogs': {'Read|2026-12-17': true},
      'settings': [],
      'isLight': true,
    },
  };
  final encrypted = await cipher.encrypt(
    utf8.encode(jsonEncode(payload)),
    secretKey: key,
    nonce: nonce,
  );
  return Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'format': format,
        'version': version,
        'kdf': 'pbkdf2-hmac-sha256-$iterations',
        'cipher': 'aes-256-gcm',
        'salt': base64Encode(salt),
        'nonce': base64Encode(encrypted.nonce),
        'ciphertext': base64Encode(encrypted.cipherText),
        'mac': base64Encode(encrypted.mac.bytes),
      }),
    ),
  );
}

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
    expect(restored.habitLogs['Read|2026-12-17']?.count, 1);
    expect(restored.habitLogs['Read|2026-12-17']?.target, 1);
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

  test('imports legacy backups with boolean habit logs', () async {
    final legacyBytes = await _createLegacyBackup('good-passphrase');
    final restored = await service.decode(
      legacyBytes,
      passphrase: 'good-passphrase',
    );

    final migrated = restored.habitLogs['Read|2026-12-17'];
    expect(migrated?.count, 1);
    expect(migrated?.target, 1);
    expect(restored.heatmap['2026-12-17'], 1);
  });

  test('backup preserves recurring day counts and targets', () async {
    const habitId = '0123456789abcdef0123456789abcdef';
    const actionId = '$habitId:12000:2026-12-17';
    final bytes = await service.encode(
      habits: {
        'Read': Habit(
          isDone: true,
          lastUpdated: DateTime(2026, 12, 17),
          currentStreak: 1,
          highestStreak: 8,
          lastStreakUpdate: DateTime(2026, 12, 17),
          habitId: habitId,
          scheduledDays: const [1, 3, 5],
          reminders: [
            HabitReminder(timeMinutes: 480, notificationIdBase: 12000),
            HabitReminder(timeMinutes: 720, notificationIdBase: 13000),
            HabitReminder(timeMinutes: 1080, notificationIdBase: 14000),
          ],
        ),
      },
      heatmap: {'2026-12-17': 1},
      habitLogs: {
        'Read|2026-12-17': HabitDayLog(
          date: DateTime(2026, 12, 17),
          count: 2,
          target: 3,
          processedActionIds: {actionId},
        ).toStorage(),
      },
      settings: {},
      isLight: true,
      passphrase: 'good-passphrase',
    );
    final restored = await service.decode(bytes, passphrase: 'good-passphrase');

    expect(restored.habits['Read']?.completionTarget, 3);
    expect(restored.habits['Read']?.habitId, habitId);
    expect(restored.habitLogs['Read|2026-12-17']?.count, 2);
    expect(restored.habitLogs['Read|2026-12-17']?.target, 3);
    expect(restored.habitLogs['Read|2026-12-17']?.processedActionIds, {
      actionId,
    });
  });
}
