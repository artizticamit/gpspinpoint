import 'package:flutter/foundation.dart';

@immutable
class PinCollection {
  final int? id;
  final String name;
  final String? description;
  final DateTime createdAt;

  const PinCollection({
    this.id,
    required this.name,
    this.description,
    required this.createdAt,
  });

  PinCollection copyWith({
    int? id,
    String? name,
    String? description,
    bool clearDescription = false,
    DateTime? createdAt,
  }) {
    return PinCollection(
      id: id ?? this.id,
      name: name ?? this.name,
      description: clearDescription ? null : (description ?? this.description),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'createdAt': createdAt.toIso8601String(),
      };

  factory PinCollection.fromJson(Map<String, dynamic> json) => PinCollection(
        id: (json['id'] as num?)?.toInt(),
        name: json['name'] as String,
        description: json['description'] as String?,
        createdAt: json['createdAt'] != null
            ? DateTime.parse(json['createdAt'] as String)
            : DateTime.now(),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PinCollection &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(id, name, description, createdAt);
}
