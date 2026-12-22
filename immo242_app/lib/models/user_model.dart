class UserModel {
  final String id;
  final String phoneNumber;
  final String fullName;
  final String? email;
  final String role; // TENANT, LANDLORD, ADMIN
  final bool isIdentityVerified;
  final DateTime createdAt;

  UserModel({
    required this.id,
    required this.phoneNumber,
    required this.fullName,
    this.email,
    required this.role,
    required this.isIdentityVerified,
    required this.createdAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'],
      phoneNumber: json['phone_number'],
      fullName: json['full_name'],
      email: json['email'],
      role: json['role'],
      isIdentityVerified: json['is_identity_verified'] ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'])
          : DateTime.now(),
    );
  }
}