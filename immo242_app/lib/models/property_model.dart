class PropertyModel {
  final String id;
  final String landlordId;
  final String title;
  final String? description;
  final String type;
  final String status;
  final double priceXaf;
  final double? unlockFeeXaf;
  final String neighborhood;
  final String city;
  final List<String> photosPublic;
  final String? visitPinCode;
  final DateTime createdAt;
  final String? landlordName;
  final bool? landlordVerified;

  PropertyModel({
    required this.id,
    required this.landlordId,
    required this.title,
    this.description,
    required this.type,
    required this.status,
    required this.priceXaf,
    this.unlockFeeXaf,
    required this.neighborhood,
    required this.city,
    required this.photosPublic,
    this.visitPinCode,
    required this.createdAt,
    this.landlordName,
    this.landlordVerified,
  });

  factory PropertyModel.fromJson(Map<String, dynamic> json) {
    return PropertyModel(
      id: json['id'],
      landlordId: json['landlord_id'],
      title: json['title'],
      description: json['description'],
      type: json['type'],
      status: json['status'],
      priceXaf: (json['price_xaf'] as num).toDouble(),
      unlockFeeXaf: json['unlock_fee_xaf'] != null
          ? (json['unlock_fee_xaf'] as num).toDouble()
          : null,
      neighborhood: json['neighborhood'],
      city: json['city'],
      photosPublic: List<String>.from(json['photos_public'] ?? []),
      visitPinCode: json['visit_pin_code'],
      createdAt: DateTime.parse(json['created_at']),
      landlordName: json['landlord_name'],
      landlordVerified: json['landlord_verified'],
    );
  }
}