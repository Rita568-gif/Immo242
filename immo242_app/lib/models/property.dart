// lib/models/property.dart
class Property {
  final String id;
  final String title;
  final double price;
  final String neighborhood;
  final String city;
  final String propertyType;
  final int visitCount; // compteur public de visites
  final String imageUrl;
  final List<String> imageUrls;
  final String status; // 'AVAILABLE' | 'RENTED' | 'ARCHIVED'
  final String listingType; // 'RENT' | 'SALE'
  final String? description;
  final String? exactAddress;
  final double? latitude;
  final double? longitude;

  bool get isArchived => status == 'ARCHIVED';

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
    this.status = 'AVAILABLE',
    this.listingType = 'RENT',
    this.description,
    this.exactAddress,
    this.latitude,
    this.longitude,
  });

  factory Property.fromJson(Map<String, dynamic> json) {
    return Property(
      id: json['id'] as String,
      title: json['title'] as String,
      price: (json['price'] as num).toDouble(),
      neighborhood: json['neighborhood'] as String,
      city: json['city'] as String,
      propertyType: (json['property_type'] ?? json['propertyType']) as String,
      visitCount: (json['visitCount'] ?? json['visit_count'] ?? 0) as int,
      imageUrl: (json['image_url'] ?? json['imageUrl']) as String? ?? '',
      imageUrls: ((json['image_urls'] ?? json['images']) as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      status: json['status'] ??
          ((json['is_archived'] == true) ? 'ARCHIVED' : 'AVAILABLE'),
      listingType: json['listingType'] ?? json['listing_type'] ?? 'RENT',
      description: json['description'] as String?,
      exactAddress: (json['exactAddress'] ?? json['exact_address']) as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }
}
