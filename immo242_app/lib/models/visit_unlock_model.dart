class VisitUnlockModel {
  final String id;
  final String tenantId;
  final String propertyId;
  final double amountPaidXaf;
  final String paymentProvider;
  final String? paymentReference;
  final String unlockStatus;
  final String pinCodeAssigned;
  final DateTime pinExpiresAt;
  final String visitStatus;
  final DateTime? validatedAt;
  final DateTime createdAt;
  // Champs joints
  final String? tenantName;
  final String? tenantPhone;
  final String? propertyTitle;
  final String? neighborhood;
  final String? city;
  // Nouveaux champs remboursement
  final String? refundStatus;
  final double? refundAmountXaf;
  final String? refundReference;
  final DateTime? refundRequestedAt;
  final DateTime? refundedAt;
  final String? refundReason;
  final int pinExtendedCount;
  final double? hoursSinceExpiry;

  VisitUnlockModel({
    required this.id,
    required this.tenantId,
    required this.propertyId,
    required this.amountPaidXaf,
    required this.paymentProvider,
    this.paymentReference,
    required this.unlockStatus,
    required this.pinCodeAssigned,
    required this.pinExpiresAt,
    required this.visitStatus,
    this.validatedAt,
    required this.createdAt,
    this.tenantName,
    this.tenantPhone,
    this.propertyTitle,
    this.neighborhood,
    this.city,
    this.refundStatus,
    this.refundAmountXaf,
    this.refundReference,
    this.refundRequestedAt,
    this.refundedAt,
    this.refundReason,
    this.pinExtendedCount = 0,
    this.hoursSinceExpiry,
  });

  // === Logique métier ===
  bool get isExpired => pinExpiresAt.isBefore(DateTime.now());

  bool get isRefundEligible =>
      unlockStatus == 'SUCCESS' &&
      visitStatus == 'UNLOCKED' &&
      isExpired &&
      refundStatus == null;

  bool get isRefunded => refundStatus == 'PROCESSED';

  bool get isPinStillValid =>
      unlockStatus == 'SUCCESS' && visitStatus == 'UNLOCKED' && !isExpired;

  Duration get timeUntilExpiry => pinExpiresAt.difference(DateTime.now());

  factory VisitUnlockModel.fromJson(Map<String, dynamic> json) {
    return VisitUnlockModel(
      id: json['id'],
      tenantId: json['tenant_id'],
      propertyId: json['property_id'],
      amountPaidXaf: (json['amount_paid_xaf'] as num).toDouble(),
      paymentProvider: json['payment_provider'],
      paymentReference: json['payment_reference'],
      unlockStatus: json['unlock_status'],
      pinCodeAssigned: json['pin_code_assigned'],
      pinExpiresAt: DateTime.parse(json['pin_expires_at']),
      visitStatus: json['visit_status'],
      validatedAt: json['validated_at'] != null
          ? DateTime.parse(json['validated_at'])
          : null,
      createdAt: DateTime.parse(json['created_at']),
      tenantName: json['tenant_name'],
      tenantPhone: json['tenant_phone'],
      propertyTitle: json['property_title'],
      neighborhood: json['neighborhood'],
      city: json['city'],
      refundStatus: json['refund_status'],
      refundAmountXaf: json['refund_amount_xaf'] != null
          ? (json['refund_amount_xaf'] as num).toDouble()
          : null,
      refundReference: json['refund_reference'],
      refundRequestedAt: json['refund_requested_at'] != null
          ? DateTime.parse(json['refund_requested_at'])
          : null,
      refundedAt: json['refunded_at'] != null
          ? DateTime.parse(json['refunded_at'])
          : null,
      refundReason: json['refund_reason'],
      pinExtendedCount: json['pin_extended_count'] ?? 0,
      hoursSinceExpiry: json['hours_since_expiry'] != null
          ? (json['hours_since_expiry'] as num).toDouble()
          : null,
    );
  }
}