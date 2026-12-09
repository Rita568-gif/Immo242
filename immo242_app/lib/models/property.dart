// lib/models/property.dart
class Property {
  final String id;
  final String title;
  final double price;
  final String neighborhood;
  final String city;
  final String propertyType;
  final int visitCount;
  final String imageUrl;

  Property({
    required this.id,
    required this.title,
    required this.price,
    required this.neighborhood,
    required this.city,
    required this.propertyType,
    required this.visitCount,
    required this.imageUrl,
  });
}
