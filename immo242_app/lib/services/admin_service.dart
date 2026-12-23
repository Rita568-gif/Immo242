import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_model.dart';
import '../models/property_model.dart';
import '../models/visit_unlock_model.dart';
import 'api.dart';

class AdminService {
  AdminService({required this.token});

  final String token;

  // Client résolu à chaque appel : ne plante pas si Supabase n'est pas initialisé
  SupabaseClient get _supabase => Supabase.instance.client;

  Future<Map<String, dynamic>> _adminRequest(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
  }) async {
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
    final http.Response response;
    switch (method) {
      case 'GET':
        response = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
        break;
      case 'PATCH':
        response = await http
            .patch(uri, headers: headers, body: jsonEncode(body))
            .timeout(const Duration(seconds: 20));
        break;
      case 'DELETE':
        response = await http
            .delete(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
        break;
      default:
        throw ArgumentError.value(
          method,
          'method',
          'Méthode admin non prise en charge.',
        );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw FormatException(
        'Le serveur API a renvoyé une réponse invalide '
        '(HTTP ${response.statusCode}). Vérifiez le déploiement du backend '
        'et la disponibilité de la route demandée.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Réponse invalide du serveur.');
    }
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded['success'] != true) {
      throw Exception(
        decoded['message'] ?? 'La requête administrateur a échoué.',
      );
    }
    return decoded;
  }

  // ===== STATISTIQUES DASHBOARD =====
  // Via le backend (clé secrète) : la clé anon est bloquée par RLS.
  Future<Map<String, int>> getDashboardStats() async {
    final payload = await _adminRequest(
      'GET',
      Uri.parse('$backendUrl/admin/stats'),
    );
    final stats = payload['stats'];
    if (stats is! Map<String, dynamic>) {
      throw const FormatException('Statistiques invalides.');
    }
    return stats.map((key, value) => MapEntry(key, (value as num).toInt()));
  }

  // ===== GESTION DES UTILISATEURS =====
  Future<List<UserModel>> getAllUsers({String? roleFilter}) async {
    final uri = Uri.parse('$backendUrl/admin/users').replace(
      queryParameters: roleFilter != null && roleFilter != 'ALL'
          ? {'role': roleFilter}
          : null,
    );
    final payload = await _adminRequest('GET', uri);
    final response = payload['users'];
    if (response is! List) {
      throw const FormatException('La liste des utilisateurs est invalide.');
    }
    return response.map((json) => UserModel.fromJson(json)).toList();
  }

  Future<void> verifyLandlord(String userId) async {
    await _adminRequest(
      'PATCH',
      Uri.parse(
        '$backendUrl/admin/users/${Uri.encodeComponent(userId)}/verification',
      ),
      body: {'verified': true},
    );
  }

  Future<void> updateUserRole(String userId, String newRole) async {
    await _adminRequest(
      'PATCH',
      Uri.parse('$backendUrl/admin/users/${Uri.encodeComponent(userId)}/role'),
      body: {'role': newRole},
    );
  }

  Future<void> deleteUser(String userId) async {
    await _adminRequest(
      'DELETE',
      Uri.parse('$backendUrl/admin/users/${Uri.encodeComponent(userId)}'),
    );
  }

  // ===== GESTION DES ANNONCES =====
  Future<List<PropertyModel>> getAllProperties({String? statusFilter}) async {
    final uri = Uri.parse('$backendUrl/admin/properties').replace(
      queryParameters: statusFilter != null && statusFilter != 'ALL'
          ? {'status': statusFilter}
          : null,
    );
    final payload = await _adminRequest('GET', uri);
    final rows = payload['properties'];
    if (rows is! List) {
      throw const FormatException('La liste des annonces est invalide.');
    }
    return rows.map((row) {
      if (row is! Map<String, dynamic>) {
        throw const FormatException('Une annonce reçue est invalide.');
      }
      return PropertyModel.fromJson(row);
    }).toList();
  }

  Future<void> updatePropertyStatus(String propertyId, String status) async {
    await _adminRequest(
      'PATCH',
      Uri.parse(
        '$backendUrl/admin/properties/${Uri.encodeComponent(propertyId)}/status',
      ),
      body: {'status': status},
    );
  }

  Future<void> deleteProperty(String propertyId) async {
    await _adminRequest(
      'DELETE',
      Uri.parse(
        '$backendUrl/admin/properties/${Uri.encodeComponent(propertyId)}',
      ),
    );
  }

  // ===== GESTION DES VISITES =====
  Future<List<VisitUnlockModel>> getAllVisits({String? statusFilter}) async {
    var query = _supabase.from('visit_unlocks').select('''
      *,
      users!visit_unlocks_tenant_id_fkey(full_name),
      properties!visit_unlocks_property_id_fkey(title)
    ''');
    if (statusFilter != null && statusFilter != 'ALL') {
      query = query.eq('visit_status', statusFilter);
    }
    final response = await query.order('created_at', ascending: false);

    return (response as List).map((json) {
      final map = Map<String, dynamic>.from(json);
      if (map['users'] != null) map['tenant_name'] = map['users']['full_name'];
      if (map['properties'] != null) {
        map['property_title'] = map['properties']['title'];
      }
      return VisitUnlockModel.fromJson(map);
    }).toList();
  }

  // ===== RECHERCHE AVANCÉE =====
  Future<List<PropertyModel>> searchProperties(String query) async {
    final response = await _supabase
        .from('properties')
        .select()
        .or(
          'title.ilike.%$query%,neighborhood.ilike.%$query%,city.ilike.%$query%',
        )
        .order('created_at', ascending: false);
    return _parseProperties(response as List);
  }

  Future<List<PropertyModel>> _parseProperties(List rows) async {
    final ownerIds = rows
        .map((row) => row['owner_id'] ?? row['landlord_id'])
        .whereType<String>()
        .toSet()
        .toList();
    final owners = ownerIds.isEmpty
        ? <dynamic>[]
        : await _supabase
              .from('users')
              .select('id, full_name, is_identity_verified')
              .inFilter('id', ownerIds);
    final ownersById = {
      for (final owner in owners) owner['id'].toString(): owner,
    };

    return rows.map((json) {
      final map = Map<String, dynamic>.from(json);
      final ownerId = (map['owner_id'] ?? map['landlord_id'])?.toString();
      final owner = ownerId == null ? null : ownersById[ownerId];
      map['landlord_id'] = ownerId;
      map['type'] ??= map['property_type'];
      map['price_xaf'] ??= map['price'];
      map['photos_public'] ??= map['images'];
      map['landlord_name'] = owner?['full_name'];
      map['landlord_verified'] = owner?['is_identity_verified'];
      return PropertyModel.fromJson(map);
    }).toList();
  }

  // ===== GESTION DES REMBOURSEMENTS =====

  /// Récupère tous les déblocages éligibles au remboursement (PIN expiré > 72h)
  Future<List<VisitUnlockModel>> getRefundEligibleVisits() async {
    final response = await _supabase.from('refund_eligible_visits').select();
    return (response as List)
        .map((json) => VisitUnlockModel.fromJson(json))
        .toList();
  }

  /// Récupère le nombre de déblocages expirés en attente de remboursement
  Future<int> countExpiredUnlocks() async {
    final result = await _supabase.rpc('count_expired_unlocks');
    return (result as num).toInt();
  }

  /// Rembourse un déblocage expiré
  Future<Map<String, dynamic>> processRefund(
    String unlockId, {
    required String refundReference,
    String reason = 'PIN expiré après 72h sans validation',
  }) async {
    final result = await _supabase.rpc(
      'process_unlock_refund',
      params: {
        'p_unlock_id': unlockId,
        'p_refund_reference': refundReference,
        'p_reason': reason,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// Prolonge le PIN de 72h (alternative au remboursement)
  Future<Map<String, dynamic>> extendPin(String unlockId) async {
    final result = await _supabase.rpc(
      'extend_unlock_pin',
      params: {'p_unlock_id': unlockId},
    );
    final row = (result as List).first as Map<String, dynamic>;
    return {'new_expiry': row['new_expiry'], 'new_pin': row['new_pin']};
  }

  /// Récupère l'historique complet des remboursements
  Future<List<VisitUnlockModel>> getRefundHistory() async {
    final response = await _supabase
        .from('visit_unlocks')
        .select('''
        *,
        users!visit_unlocks_tenant_id_fkey(full_name, phone_number),
        properties!visit_unlocks_property_id_fkey(title, neighborhood, city)
      ''')
        .not('refund_status', 'is', null)
        .order('refunded_at', ascending: false);

    return (response as List).map((json) {
      final map = Map<String, dynamic>.from(json);
      if (map['users'] != null) {
        map['tenant_name'] = map['users']['full_name'];
        map['tenant_phone'] = map['users']['phone_number'];
      }
      if (map['properties'] != null) {
        map['property_title'] = map['properties']['title'];
        map['neighborhood'] = map['properties']['neighborhood'];
        map['city'] = map['properties']['city'];
      }
      return VisitUnlockModel.fromJson(map);
    }).toList();
  }
}
