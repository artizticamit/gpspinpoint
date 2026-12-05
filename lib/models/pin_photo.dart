import 'package:flutter/foundation.dart';

@immutable
class PinPhoto {
  final int? id;
  final int pinId;
  final String filePath;
  final String? caption;
  final DateTime createdAt;

  const PinPhoto({
    this.id,
    required this.pinId,
    required this.filePath,
    this.caption,
    required this.createdAt,
  });

  PinPhoto copyWith({
    int? id,
    int? pinId,
    String? filePath,
    String? caption,
    DateTime? createdAt,
  }) {
    return PinPhoto(
      id: id ?? this.id,
      pinId: pinId ?? this.pinId,
      filePath: filePath ?? this.filePath,
      caption: caption ?? this.caption,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PinPhoto &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          pinId == other.pinId &&
          filePath == other.filePath &&
          caption == other.caption &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(id, pinId, filePath, caption, createdAt);
}
