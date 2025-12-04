// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'habithive.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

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
      isDone: fields[0] as bool,
      lastUpdated: fields[1] as DateTime,
      currentStreak: fields[2] as int? ?? 0,  // Default to 0 if null
    highestStreak: fields[3] as int? ?? 0,   // Default to 0 if null
    lastStreakUpdate: fields[4] as DateTime? ?? today.subtract(Duration(days: 1)),  // Default to yesterday if null
    );
  }

  @override
  void write(BinaryWriter writer, Habit obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.isDone)
      ..writeByte(1)
      ..write(obj.lastUpdated)
      ..writeByte(2)
      ..write(obj.currentStreak)
      ..writeByte(3)
      ..write(obj.highestStreak)
      ..writeByte(4)
      ..write(obj.lastStreakUpdate);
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
