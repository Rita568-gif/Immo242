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
  final List<String> imageUrls;
  final bool isArchived;

  Property({
    required this.id,
    required this.title,
    required this.price,
    required this.neighborhood,
    required this.city,
    required this.propertyType,
    required this.visitCount,
    required this.imageUrl,
    this.imageUrls = const [],
    required this.isArchived,
  });

  factory Property.fromJson(Map<String, dynamic> json) {
    return Property(
      id: json['id'] as String,
      title: json['title'] as String,
      price: (json['price'] as num).toDouble(),
      neighborhood: json['neighborhood'] as String,
      city: json['city'] as String,
      propertyType: json['property_type'] as String,
      visitCount: json['visit_count'] as int,
      imageUrl: json['image_url'] as String? ?? '',
      imageUrls: (json['image_urls'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isArchived: json['is_archived'] as bool,
    );
  }
}
