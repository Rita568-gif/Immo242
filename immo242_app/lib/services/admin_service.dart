import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';
import '../models/property_model.dart';
import '../models/visit_unlock_model.dart';

class AdminService {
  // Client résolu à chaque appel : ne plante pas si Supabase n'est pas initialisé
  SupabaseClient get _supabase => Supabase.instance.client;

  // ===== STATISTIQUES DASHBOARD =====
  Future<Map<String, int>> getDashboardStats() async {
    final users = await _supabase.from('users').select('id');
    final properties = await _supabase.from('properties').select('id');
    final unlocks = await _supabase
        .from('visit_unlocks')
        .select('id')
        .eq('unlock_status', 'SUCCESS');
    final verifiedLandlords = await _supabase
        .from('users')
        .select('id')
        .eq('role', 'LANDLORD')
        .eq('is_identity_verified', true);

    return {
      'total_users': (users as List).length,
      'total_properties': (properties as List).length,
      'total_unlocks': (unlocks as List).length,
      'verified_landlords': (verifiedLandlords as List).length,
    };
  }

  // ===== GESTION DES UTILISATEURS =====
  Future<List<UserModel>> getAllUsers({String? roleFilter}) async {
    var query = _supabase.from('users').select();
    if (roleFilter != null && roleFilter != 'ALL') {
      query = query.eq('role', roleFilter);
    }
    final response = await query.order('created_at', ascending: false);
    return (response as List)
        .map((json) => UserModel.fromJson(json))
        .toList();
  }

  Future<void> verifyLandlord(String userId) async {
    await _supabase
        .from('users')
        .update({'is_identity_verified': true}).eq('id', userId);
  }

  Future<void> updateUserRole(String userId, String newRole) async {
    await _supabase.from('users').update({'role': newRole}).eq('id', userId);
  }

  Future<void> deleteUser(String userId) async {
    await _supabase.from('users').delete().eq('id', userId);
  }

  // ===== GESTION DES ANNONCES =====
  Future<List<PropertyModel>> getAllProperties({String? statusFilter}) async {
    var query = _supabase.from('properties').select('''
      *,
      users!properties_landlord_id_fkey(full_name, is_identity_verified)
    ''');
    if (statusFilter != null && statusFilter != 'ALL') {
      query = query.eq('status', statusFilter);
    }
    final response = await query.order('created_at', ascending: false);

    return (response as List).map((json) {
      final map = Map<String, dynamic>.from(json);
      final landlord = map['users'];
      if (landlord != null) {
        map['landlord_name'] = landlord['full_name'];
        map['landlord_verified'] = landlord['is_identity_verified'];
      }
      return PropertyModel.fromJson(map);
    }).toList();
  }

  Future<void> updatePropertyStatus(String propertyId, String status) async {
    await _supabase
        .from('properties')
        .update({'status': status}).eq('id', propertyId);
  }

  Future<void> deleteProperty(String propertyId) async {
    await _supabase.from('properties').delete().eq('id', propertyId);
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
        .or('title.ilike.%$query%,neighborhood.ilike.%$query%,city.ilike.%$query%')
        .order('created_at', ascending: false);
    return (response as List)
        .map((json) => PropertyModel.fromJson(json))
        .toList();
  }

  // ===== GESTION DES REMBOURSEMENTS =====

/// Récupère tous les déblocages éligibles au remboursement (PIN expiré > 72h)
Future<List<VisitUnlockModel>> getRefundEligibleVisits() async {
  final response = await _supabase
      .from('refund_eligible_visits')
      .select();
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
  final result = await _supabase.rpc('process_unlock_refund', params: {
    'p_unlock_id': unlockId,
    'p_refund_reference': refundReference,
    'p_reason': reason,
  });
  return Map<String, dynamic>.from(result as Map);
}

/// Prolonge le PIN de 72h (alternative au remboursement)
Future<Map<String, dynamic>> extendPin(String unlockId) async {
  final result = await _supabase.rpc('extend_unlock_pin', params: {
    'p_unlock_id': unlockId,
  });
  final row = (result as List).first as Map<String, dynamic>;
  return {
    'new_expiry': row['new_expiry'],
    'new_pin': row['new_pin'],
  };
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