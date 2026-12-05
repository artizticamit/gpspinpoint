import 'package:flutter/foundation.dart';

@immutable
class Pin {
  final int? id;
  final double latitude;
  final double longitude;
  final double? altitude;
  final double accuracy;
  final String? title;
  final String? description;
  final int? categoryId;
  final int? collectionId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isArchived;

  const Pin({
    this.id,
    required this.latitude,
    required this.longitude,
    this.altitude,
    required this.accuracy,
    this.title,
    this.description,
    this.categoryId,
    this.collectionId,
    required this.createdAt,
    required this.updatedAt,
    this.isArchived = false,
  });

  String get displayTitle {
    final trimmed = title?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    return id != null ? 'Pin #$id' : 'Untitled Pin';
  }

  Pin copyWith({
    int? id,
    double? latitude,
    double? longitude,
    double? altitude,
    bool clearAltitude = false,
    double? accuracy,
    String? title,
    bool clearTitle = false,
    String? description,
    bool clearDescription = false,
    int? categoryId,
    bool clearCategoryId = false,
    int? collectionId,
    bool clearCollectionId = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isArchived,
  }) {
    return Pin(
      id: id ?? this.id,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      altitude: clearAltitude ? null : (altitude ?? this.altitude),
      accuracy: accuracy ?? this.accuracy,
      title: clearTitle ? null : (title ?? this.title),
      description: clearDescription ? null : (description ?? this.description),
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      collectionId:
          clearCollectionId ? null : (collectionId ?? this.collectionId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isArchived: isArchived ?? this.isArchived,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'latitude': latitude,
        'longitude': longitude,
        'altitude': altitude,
        'accuracy': accuracy,
        'title': title,
        'description': description,
        'categoryId': categoryId,
        'collectionId': collectionId,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'isArchived': isArchived,
      };

  factory Pin.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return Pin(
      id: (json['id'] as num?)?.toInt(),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      altitude: (json['altitude'] as num?)?.toDouble(),
      accuracy: (json['accuracy'] as num?)?.toDouble() ?? 0.0,
      title: json['title'] as String?,
      description: json['description'] as String?,
      categoryId: (json['categoryId'] as num?)?.toInt(),
      collectionId: (json['collectionId'] as num?)?.toInt(),
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : now,
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String)
          : now,
      isArchived: (json['isArchived'] as bool?) ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Pin &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          altitude == other.altitude &&
          accuracy == other.accuracy &&
          title == other.title &&
          description == other.description &&
          categoryId == other.categoryId &&
          collectionId == other.collectionId &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt &&
          isArchived == other.isArchived;

  @override
  int get hashCode => Object.hash(
        id,
        latitude,
        longitude,
        altitude,
        accuracy,
        title,
        description,
        categoryId,
        collectionId,
        createdAt,
        updatedAt,
        isArchived,
      );
}
