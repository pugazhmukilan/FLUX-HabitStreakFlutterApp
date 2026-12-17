import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';
import 'package:track/services/reminder_action.dart';

class PendingReminderActionStore {
  PendingReminderActionStore({Directory? directory})
    : _directoryOverride = directory;

  final Directory? _directoryOverride;

  Future<void> enqueue(ReminderAction action) async {
    final directory = await _directory();
    final filename = base64Url
        .encode(utf8.encode(action.actionId))
        .replaceAll('=', '');
    final destination = File(
      '${directory.path}${Platform.pathSeparator}$filename.json',
    );
    final temporary = File(
      '${destination.path}.${Random.secure().nextInt(1 << 32)}.tmp',
    );
    await temporary.writeAsString(jsonEncode(action.toJson()), flush: true);
    try {
      await temporary.rename(destination.path);
    } on FileSystemException {
      if (!await destination.exists()) {
        rethrow;
      }
      final existing = ReminderAction.fromJson(
        Map<String, dynamic>.from(
          jsonDecode(await destination.readAsString()) as Map,
        ),
      );
      if (existing.actionId != action.actionId) {
        rethrow;
      }
    } finally {
      if (await temporary.exists()) {
        await temporary.delete();
      }
    }
  }

  Future<List<ReminderAction>> readPending() async {
    final directory = await _directory();
    final files =
        directory
            .listSync()
            .whereType<File>()
            .where((file) => file.path.endsWith('.json'))
            .toList()
          ..sort((left, right) => left.path.compareTo(right.path));
    final actions = <ReminderAction>[];
    for (final file in files) {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        throw const FormatException('Pending reminder action is invalid.');
      }
      actions.add(ReminderAction.fromJson(Map<String, dynamic>.from(decoded)));
    }
    return actions;
  }

  Future<void> remove(ReminderAction action) async {
    final directory = await _directory();
    final filename = base64Url
        .encode(utf8.encode(action.actionId))
        .replaceAll('=', '');
    final file = File(
      '${directory.path}${Platform.pathSeparator}$filename.json',
    );
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<Directory> _directory() async {
    final supportDirectory =
        _directoryOverride ?? await getApplicationSupportDirectory();
    final directory = Directory(
      '${supportDirectory.path}${Platform.pathSeparator}'
      'pending_reminder_actions',
    );
    await directory.create(recursive: true);
    return directory;
  }
}
