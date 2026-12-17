// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'habithive.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class HabitReminderAdapter extends TypeAdapter<HabitReminder> {
  @override
  final int typeId = 1;

  @override
  HabitReminder read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return HabitReminder(
      timeMinutes: fields[0] as int,
      notificationIdBase: fields[1] as int?,
    );
  }

  @override
  void write(BinaryWriter writer, HabitReminder obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.timeMinutes)
      ..writeByte(1)
      ..write(obj.notificationIdBase);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HabitReminderAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class HabitAdapter extends TypeAdapter<Habit> {
  @override
  final int typeId = 0;

  @override
  Habit read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return Habit(
      isDone: fields[0] as bool? ?? false,
      lastUpdated: fields[1] as DateTime? ?? today,
      currentStreak: fields[2] as int? ?? 0,
      highestStreak: fields[3] as int? ?? 0,
      lastStreakUpdate:
          fields[4] as DateTime? ?? today.subtract(const Duration(days: 1)),
      scheduledDays: (fields[5] as List?)?.cast<int>() ?? Habit.everyDay,
      archived: fields[6] == null ? false : fields[6] as bool,
      archivedAt: fields[7] as DateTime?,
      reminderMinutes: fields[8] as int?,
      reminderIdBase: fields[9] as int?,
      reminders: fields[10] == null
          ? []
          : (fields[10] as List?)?.cast<HabitReminder>(),
      habitId: fields[11] as String? ?? '',
    );
  }

  @override
  void write(BinaryWriter writer, Habit obj) {
    writer
      ..writeByte(12)
      ..writeByte(0)
      ..write(obj.isDone)
      ..writeByte(1)
      ..write(obj.lastUpdated)
      ..writeByte(2)
      ..write(obj.currentStreak)
      ..writeByte(3)
      ..write(obj.highestStreak)
      ..writeByte(4)
      ..write(obj.lastStreakUpdate)
      ..writeByte(5)
      ..write(obj.scheduledDays)
      ..writeByte(6)
      ..write(obj.archived)
      ..writeByte(7)
      ..write(obj.archivedAt)
      ..writeByte(8)
      ..write(obj.reminderMinutes)
      ..writeByte(9)
      ..write(obj.reminderIdBase)
      ..writeByte(10)
      ..write(obj.reminders)
      ..writeByte(11)
      ..write(obj.habitId);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HabitAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
