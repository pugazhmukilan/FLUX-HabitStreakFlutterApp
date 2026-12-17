import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:track/Models/habithive.dart';

class LocalBackupData {
  const LocalBackupData({
    required this.habits,
    required this.heatmap,
    required this.habitLogs,
    required this.settings,
    required this.isLight,
  });

  final Map<String, Habit> habits;
  final Map<String, int> heatmap;
  final Map<String, HabitDayLog> habitLogs;
  final Map<dynamic, dynamic> settings;
  final bool isLight;
}

class BackupAuthenticationException implements Exception {
  const BackupAuthenticationException();

  @override
  String toString() =>
      'Incorrect passphrase or the backup file has been modified.';
}

class LocalBackupService {
  static const extension = 'fluxbackup';
  static const _format = 'flux-habit-backup';
  static const _version = 1;
  static const _maxBackupBytes = 25 * 1024 * 1024;
  static const _kdfIterations = 210000;
  static final _cipher = AesGcm.with256bits();
  static final _kdf = Pbkdf2.hmacSha256(iterations: _kdfIterations, bits: 256);

  Future<Uint8List> encode({
    required Map<String, Habit> habits,
    required Map<String, int> heatmap,
    required Map<String, Object?> habitLogs,
    required Map<dynamic, dynamic> settings,
    required bool isLight,
    required String passphrase,
  }) async {
    _validatePassphrase(passphrase);
    final payload = <String, Object?>{
      'format': _format,
      'version': _version,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'data': {
        'habits': habits.entries
            .map((entry) => _encodeHabit(entry.key, entry.value))
            .toList(),
        'heatmap': heatmap,
        'habitLogs': {
          for (final entry in habitLogs.entries)
            entry.key: HabitDayLog.fromStorage(
              entry.value,
              date: _logDate(entry.key),
            ).toStorage(),
        },
        'settings': settings.entries
            .map(
              (entry) => {
                'key': _jsonSafe(entry.key),
                'value': _jsonSafe(entry.value),
              },
            )
            .toList(),
        'isLight': isLight,
      },
    };

    final salt = _secureRandomBytes(16);
    final nonce = _cipher.newNonce();
    final key = await _deriveKey(passphrase, salt);
    final encrypted = await _cipher.encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: key,
      nonce: nonce,
    );
    final envelope = utf8.encode(
      jsonEncode({
        'format': _format,
        'version': _version,
        'kdf': 'pbkdf2-hmac-sha256-$_kdfIterations',
        'cipher': 'aes-256-gcm',
        'salt': base64Encode(salt),
        'nonce': base64Encode(encrypted.nonce),
        'ciphertext': base64Encode(encrypted.cipherText),
        'mac': base64Encode(encrypted.mac.bytes),
      }),
    );
    if (envelope.length > _maxBackupBytes) {
      throw const FormatException('Backup is too large to export.');
    }
    return Uint8List.fromList(envelope);
  }

  Future<LocalBackupData> decode(
    Uint8List bytes, {
    required String passphrase,
  }) async {
    _validatePassphrase(passphrase);
    if (bytes.isEmpty || bytes.length > _maxBackupBytes) {
      throw const FormatException('This backup file is empty or too large.');
    }

    try {
      final envelope = _asMap(jsonDecode(utf8.decode(bytes)), 'backup');
      if (envelope['format'] != _format ||
          envelope['version'] != _version ||
          envelope['kdf'] != 'pbkdf2-hmac-sha256-$_kdfIterations' ||
          envelope['cipher'] != 'aes-256-gcm') {
        throw const FormatException('Unsupported FLUX backup format.');
      }

      final salt = _decodeBase64(envelope['salt'], 'salt');
      final nonce = _decodeBase64(envelope['nonce'], 'nonce');
      final ciphertext = _decodeBase64(envelope['ciphertext'], 'payload');
      final mac = _decodeBase64(envelope['mac'], 'authentication tag');
      if (salt.length != 16 ||
          nonce.length != _cipher.nonceLength ||
          mac.length != 16) {
        throw const FormatException('The backup file is invalid or damaged.');
      }

      final key = await _deriveKey(passphrase, salt);
      final cleartext = await _cipher.decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
      final payload = _asMap(jsonDecode(utf8.decode(cleartext)), 'payload');
      if (payload['format'] != _format || payload['version'] != _version) {
        throw const FormatException('Unsupported FLUX backup format.');
      }
      return _decodePayload(_asMap(payload['data'], 'data'));
    } on SecretBoxAuthenticationError {
      throw const BackupAuthenticationException();
    } on FormatException {
      rethrow;
    } catch (error) {
      throw FormatException('Could not read this backup: $error');
    }
  }

  Map<String, Object?> _encodeHabit(String name, Habit habit) => {
    'name': name,
    'habitId': habit.habitId,
    'isDone': habit.isDone,
    'lastUpdated': habit.lastUpdated.toIso8601String(),
    'currentStreak': habit.currentStreak,
    'highestStreak': habit.highestStreak,
    'lastStreakUpdate': habit.lastStreakUpdate.toIso8601String(),
    'scheduledDays': habit.scheduledDays,
    'archived': habit.archived,
    'archivedAt': habit.archivedAt?.toIso8601String(),
    'reminderMinutes': habit.reminderMinutes,
    'reminderIdBase': habit.reminderIdBase,
    'reminders': habit.effectiveReminders
        .map(
          (reminder) => {
            'timeMinutes': reminder.timeMinutes,
            'notificationIdBase': reminder.notificationIdBase,
          },
        )
        .toList(),
  };

  LocalBackupData _decodePayload(Map<String, dynamic> data) {
    final habitRecords = _asList(data['habits'], 'habits');
    if (habitRecords.length > 10000) {
      throw const FormatException('Backup contains too many habits.');
    }
    final habits = <String, Habit>{};
    final habitIds = <String>{};
    for (final record in habitRecords) {
      final map = _asMap(record, 'habit');
      final name = _asString(map['name'], 'habit name').trim();
      if (name.isEmpty || habits.containsKey(name)) {
        throw const FormatException('Backup contains an invalid habit name.');
      }
      final rawHabitId = map['habitId'];
      if (rawHabitId != null &&
          (rawHabitId is! String ||
              !RegExp(r'^[a-f0-9]{32}$').hasMatch(rawHabitId) ||
              !habitIds.add(rawHabitId))) {
        throw const FormatException('Backup contains an invalid habit ID.');
      }
      final schedule = _asList(
        map['scheduledDays'],
        'scheduled days',
      ).map((day) => _asInt(day, 'scheduled day')).toList();
      if (schedule.isEmpty ||
          schedule.toSet().length != schedule.length ||
          schedule.any((day) => day < 1 || day > 7)) {
        throw const FormatException('Backup contains an invalid schedule.');
      }
      final reminderRecords = _asList(map['reminders'], 'reminders');
      if (reminderRecords.length > 20) {
        throw const FormatException('Backup contains too many reminders.');
      }
      final reminders = reminderRecords.map((record) {
        final reminder = _asMap(record, 'reminder');
        final time = _asInt(reminder['timeMinutes'], 'reminder time');
        if (time < 0 || time >= 1440) {
          throw const FormatException('Backup contains an invalid reminder.');
        }
        final notificationIdBase = _asNullableInt(
          reminder['notificationIdBase'],
          'notification ID',
        );
        _validateNotificationId(notificationIdBase);
        return HabitReminder(
          timeMinutes: time,
          notificationIdBase: notificationIdBase,
        );
      }).toList();
      final legacyReminderMinutes = _asNullableInt(
        map['reminderMinutes'],
        'legacy reminder time',
      );
      if (legacyReminderMinutes != null &&
          (legacyReminderMinutes < 0 || legacyReminderMinutes >= 1440)) {
        throw const FormatException('Backup contains an invalid reminder.');
      }
      final legacyReminderId = _asNullableInt(
        map['reminderIdBase'],
        'legacy notification ID',
      );
      _validateNotificationId(legacyReminderId);
      habits[name] = Habit(
        isDone: _asBool(map['isDone'], 'completion state'),
        lastUpdated: _asDate(map['lastUpdated'], 'last updated'),
        currentStreak: _asNonNegativeInt(
          map['currentStreak'],
          'current streak',
        ),
        highestStreak: _asNonNegativeInt(
          map['highestStreak'],
          'highest streak',
        ),
        lastStreakUpdate: _asDate(map['lastStreakUpdate'], 'streak update'),
        scheduledDays: schedule,
        archived: _asBool(map['archived'], 'archive state'),
        archivedAt: _asNullableDate(map['archivedAt'], 'archive date'),
        reminderMinutes: legacyReminderMinutes,
        reminderIdBase: legacyReminderId,
        reminders: reminders,
        habitId: rawHabitId as String?,
      );
    }

    final usedReminderIds = <int>{};
    for (final habit in habits.values) {
      for (final reminder in habit.effectiveReminders) {
        final base = reminder.notificationIdBase;
        if (base != null && !usedReminderIds.add(base)) {
          throw const FormatException(
            'Backup contains conflicting reminder identifiers.',
          );
        }
      }
    }

    final heatmap = <String, int>{};
    final rawHeatmap = _asMap(data['heatmap'], 'heatmap');
    for (final entry in rawHeatmap.entries) {
      _validateDateKey(entry.key, 'heatmap date');
      heatmap[entry.key] = _asNonNegativeInt(entry.value, 'heatmap count');
    }

    final habitLogs = <String, HabitDayLog>{};
    final rawLogs = _asMap(data['habitLogs'], 'habit logs');
    for (final entry in rawLogs.entries) {
      final separator = entry.key.lastIndexOf('|');
      if (separator <= 0 ||
          !habits.containsKey(entry.key.substring(0, separator))) {
        throw const FormatException('Backup contains an invalid habit log.');
      }
      final dateKey = entry.key.substring(separator + 1);
      _validateDateKey(dateKey, 'habit log date');
      habitLogs[entry.key] = HabitDayLog.fromStorage(
        entry.value,
        date: DateTime.parse(dateKey),
      );
    }
    if (habitLogs.length > 1000000 || heatmap.length > 1000000) {
      throw const FormatException('Backup contains too much history.');
    }

    final settings = <dynamic, dynamic>{};
    for (final item in _asList(data['settings'], 'settings')) {
      final entry = _asMap(item, 'setting');
      final key = entry['key'];
      if ((key is! String && key is! int) || settings.containsKey(key)) {
        throw const FormatException('Backup contains invalid settings.');
      }
      settings[key] = entry['value'];
    }

    return LocalBackupData(
      habits: habits,
      heatmap: heatmap,
      habitLogs: habitLogs,
      settings: settings,
      isLight: _asBool(data['isLight'], 'theme preference'),
    );
  }

  Future<SecretKey> _deriveKey(String passphrase, List<int> salt) => _kdf
      .deriveKey(secretKey: SecretKey(utf8.encode(passphrase)), nonce: salt);

  static void _validatePassphrase(String passphrase) {
    if (passphrase.trim().length < 8) {
      throw const FormatException(
        'Use a passphrase with at least 8 characters.',
      );
    }
  }

  static List<int> _secureRandomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  static List<int> _decodeBase64(Object? value, String field) {
    if (value is! String) {
      throw FormatException('Backup $field is invalid.');
    }
    try {
      return base64Decode(value);
    } on FormatException {
      throw FormatException('Backup $field is invalid.');
    }
  }

  static Map<String, dynamic> _asMap(Object? value, String field) {
    if (value is! Map) {
      throw FormatException('Backup $field is invalid.');
    }
    return value.map((key, value) {
      if (key is! String) {
        throw FormatException('Backup $field is invalid.');
      }
      return MapEntry(key, value);
    });
  }

  static List<dynamic> _asList(Object? value, String field) {
    if (value is! List) {
      throw FormatException('Backup $field is invalid.');
    }
    return value;
  }

  static String _asString(Object? value, String field) {
    if (value is! String) {
      throw FormatException('Backup $field is invalid.');
    }
    return value;
  }

  static int _asInt(Object? value, String field) {
    if (value is! int) {
      throw FormatException('Backup $field is invalid.');
    }
    return value;
  }

  static int _asNonNegativeInt(Object? value, String field) {
    final result = _asInt(value, field);
    if (result < 0) {
      throw FormatException('Backup $field is invalid.');
    }
    return result;
  }

  static int? _asNullableInt(Object? value, String field) =>
      value == null ? null : _asInt(value, field);

  static void _validateNotificationId(int? value) {
    if (value != null && (value < 0 || value > 0x7FFFFFF0)) {
      throw const FormatException(
        'Backup contains an invalid notification identifier.',
      );
    }
  }

  static bool _asBool(Object? value, String field) {
    if (value is! bool) {
      throw FormatException('Backup $field is invalid.');
    }
    return value;
  }

  static DateTime _asDate(Object? value, String field) {
    if (value is! String) {
      throw FormatException('Backup $field is invalid.');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('Backup $field is invalid.');
    }
    return parsed;
  }

  static DateTime? _asNullableDate(Object? value, String field) =>
      value == null ? null : _asDate(value, field);

  static void _validateDateKey(String value, String field) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      throw FormatException('Backup $field is invalid.');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null ||
        '${parsed.year.toString().padLeft(4, '0')}-'
                '${parsed.month.toString().padLeft(2, '0')}-'
                '${parsed.day.toString().padLeft(2, '0')}' !=
            value) {
      throw FormatException('Backup $field is invalid.');
    }
  }

  static DateTime _logDate(String key) {
    final separator = key.lastIndexOf('|');
    if (separator <= 0) {
      throw const FormatException('Backup contains an invalid habit log.');
    }
    final dateKey = key.substring(separator + 1);
    _validateDateKey(dateKey, 'habit log date');
    return DateTime.parse(dateKey);
  }

  static Object? _jsonSafe(Object? value) {
    if (value == null || value is String || value is bool || value is num) {
      return value;
    }
    if (value is List) {
      return value.map(_jsonSafe).toList();
    }
    if (value is Map) {
      final result = <String, Object?>{};
      for (final entry in value.entries) {
        if (entry.key is! String) {
          throw const FormatException('App settings contain unsupported data.');
        }
        result[entry.key as String] = _jsonSafe(entry.value);
      }
      return result;
    }
    throw const FormatException('App settings contain unsupported data.');
  }
}
