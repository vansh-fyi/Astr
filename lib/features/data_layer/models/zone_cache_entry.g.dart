// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'zone_cache_entry.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ZoneCacheEntryAdapter extends TypeAdapter<ZoneCacheEntry> {
  @override
  final typeId = 5;

  @override
  ZoneCacheEntry read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ZoneCacheEntry(
      h3Index: fields[0] as String,
      astrZone: (fields[1] as num).toInt(),
      radiance: (fields[2] as num?)?.toDouble(),
      sqm: (fields[3] as num?)?.toDouble(),
      fetchedAt: fields[4] as DateTime,
      release: fields[5] as String?,
      schemaVersion: (fields[6] as num?)?.toInt(),
      modelVersion: fields[7] as String?,
      r: (fields[8] as num?)?.toDouble(),
      implicit: fields[9] as bool?,
    );
  }

  @override
  void write(BinaryWriter writer, ZoneCacheEntry obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.h3Index)
      ..writeByte(1)
      ..write(obj.astrZone)
      ..writeByte(2)
      ..write(obj.radiance)
      ..writeByte(3)
      ..write(obj.sqm)
      ..writeByte(4)
      ..write(obj.fetchedAt)
      ..writeByte(5)
      ..write(obj.release)
      ..writeByte(6)
      ..write(obj.schemaVersion)
      ..writeByte(7)
      ..write(obj.modelVersion)
      ..writeByte(8)
      ..write(obj.r)
      ..writeByte(9)
      ..write(obj.implicit);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ZoneCacheEntryAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
