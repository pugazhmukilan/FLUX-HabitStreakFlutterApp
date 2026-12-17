import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class ReminderAction {
  const ReminderAction({
    required this.habitId,
    required this.reminderIdBase,
    required this.weekday,
    required this.timeMinutes,
    required this.target,
    required this.occurrenceDate,
    required this.actionId,
  });

  static const markDoneActionId = 'mark_done';

  final String habitId;
  final int reminderIdBase;
  final int weekday;
  final int timeMinutes;
  final int target;
  final DateTime occurrenceDate;
  final String actionId;

  static ReminderAction? fromResponse(
    NotificationResponse response, {
    DateTime? now,
  }) {
    if (response.actionId != markDoneActionId) {
      return null;
    }

    final payload = response.payload;
    if (payload == null) {
      throw const FormatException('Reminder action payload is missing.');
    }
    final decoded = jsonDecode(payload);
    if (decoded is! Map) {
      throw const FormatException('Reminder action payload is invalid.');
    }
    final habitId = decoded['habitId'];
    final reminderIdBase = decoded['reminderIdBase'];
    final weekday = decoded['weekday'];
    final timeMinutes = decoded['timeMinutes'];
    final target = decoded['target'];
    if (habitId is! String ||
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(habitId) ||
        reminderIdBase is! int ||
        reminderIdBase < 0 ||
        reminderIdBase > 0x7FFFFFF0 ||
        weekday is! int ||
        weekday < 1 ||
        weekday > 7 ||
        timeMinutes is! int ||
        timeMinutes < 0 ||
        timeMinutes >= 1440 ||
        target is! int ||
        target < 1 ||
        target > 20 ||
        response.id != reminderIdBase + weekday - 1) {
      throw const FormatException('Reminder action payload is invalid.');
    }

    final occurrenceDate = latestOccurrenceDate(
      now ?? DateTime.now(),
      weekday: weekday,
      timeMinutes: timeMinutes,
    );
    final dateKey = _dateKey(occurrenceDate);
    return ReminderAction(
      habitId: habitId,
      reminderIdBase: reminderIdBase,
      weekday: weekday,
      timeMinutes: timeMinutes,
      target: target,
      occurrenceDate: occurrenceDate,
      actionId: '$habitId:$reminderIdBase:$dateKey',
    );
  }

  static DateTime latestOccurrenceDate(
    DateTime now, {
    required int weekday,
    required int timeMinutes,
  }) {
    if (weekday < 1 || weekday > 7 || timeMinutes < 0 || timeMinutes >= 1440) {
      throw ArgumentError('Reminder weekday or time is invalid.');
    }
    var occurrence = DateTime(now.year, now.month, now.day);
    final currentMinutes = now.hour * 60 + now.minute;
    if (currentMinutes < timeMinutes) {
      occurrence = occurrence.subtract(const Duration(days: 1));
    }
    while (occurrence.weekday != weekday) {
      occurrence = occurrence.subtract(const Duration(days: 1));
    }
    return occurrence;
  }

  Map<String, Object> toJson() => {
    'habitId': habitId,
    'reminderIdBase': reminderIdBase,
    'weekday': weekday,
    'timeMinutes': timeMinutes,
    'target': target,
    'occurrenceDate': _dateKey(occurrenceDate),
    'actionId': actionId,
  };

  factory ReminderAction.fromJson(Map<String, dynamic> json) {
    final habitId = json['habitId'];
    final reminderIdBase = json['reminderIdBase'];
    final weekday = json['weekday'];
    final timeMinutes = json['timeMinutes'];
    final target = json['target'];
    final occurrenceDateText = json['occurrenceDate'];
    final actionId = json['actionId'];
    if (habitId is! String ||
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(habitId) ||
        reminderIdBase is! int ||
        reminderIdBase < 0 ||
        reminderIdBase > 0x7FFFFFF0 ||
        weekday is! int ||
        weekday < 1 ||
        weekday > 7 ||
        timeMinutes is! int ||
        timeMinutes < 0 ||
        timeMinutes >= 1440 ||
        target is! int ||
        target < 1 ||
        target > 20 ||
        occurrenceDateText is! String ||
        actionId is! String) {
      throw const FormatException('Pending reminder action is invalid.');
    }

    final occurrenceDate = DateTime.tryParse(occurrenceDateText);
    if (occurrenceDate == null ||
        _dateKey(occurrenceDate) != occurrenceDateText ||
        actionId != '$habitId:$reminderIdBase:${_dateKey(occurrenceDate)}') {
      throw const FormatException('Pending reminder action is invalid.');
    }
    return ReminderAction(
      habitId: habitId,
      reminderIdBase: reminderIdBase,
      weekday: weekday,
      timeMinutes: timeMinutes,
      target: target,
      occurrenceDate: occurrenceDate,
      actionId: actionId,
    );
  }

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
