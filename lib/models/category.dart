import 'package:flutter/foundation.dart';

@immutable
class Category {
  final int? id;
  final String name;
  final String? icon;
  final int? colorValue;
  final bool isDefault;

  const Category({
    this.id,
    required this.name,
    this.icon,
    this.colorValue,
    this.isDefault = false,
  });

  Category copyWith({
    int? id,
    String? name,
    String? icon,
    int? colorValue,
    bool? isDefault,
  }) {
    return Category(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      colorValue: colorValue ?? this.colorValue,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'colorValue': colorValue,
        'isDefault': isDefault,
      };

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: (json['id'] as num?)?.toInt(),
        name: json['name'] as String,
        icon: json['icon'] as String?,
        colorValue: (json['colorValue'] as num?)?.toInt(),
        isDefault: (json['isDefault'] as bool?) ?? false,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Category &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          icon == other.icon &&
          colorValue == other.colorValue &&
          isDefault == other.isDefault;

  @override
  int get hashCode => Object.hash(id, name, icon, colorValue, isDefault);
}
