import 'package:flutter/material.dart';
import '../models/user_model.dart';
import '../models/property_model.dart';
import '../models/visit_unlock_model.dart';
import '../services/admin_service.dart';

class AdminProvider extends ChangeNotifier {
  AdminProvider({required String token}) : _service = AdminService(token: token);

  final AdminService _service;

  Map<String, int> stats = {};
  List<UserModel> users = [];
  List<PropertyModel> properties = [];
  List<VisitUnlockModel> visits = [];
  bool isLoading = false;
  bool usersLoading = false;
  String? usersError;
  String? statsError;
  String? propertiesError;
  String? errorMessage;

  Future<void> loadDashboard() async {
    isLoading = true;
    usersLoading = true;
    usersError = null;
    statsError = null;
    propertiesError = null;
    errorMessage = null;
    notifyListeners();
    try {
      users = await _service.getAllUsers();
    } catch (e) {
      usersError = e.toString();
    } finally {
      usersLoading = false;
    }
    try {
      stats = await _service.getDashboardStats();
    } catch (e) {
      statsError = e.toString();
    }
    try {
      properties = await _service.getAllProperties();
    } catch (e) {
      propertiesError = e.toString();
    }
    try {
      visits = await _service.getAllVisits();
    } catch (e) {
      errorMessage = e.toString();
    }
    isLoading = false;
    notifyListeners();
  }

  Future<void> refreshUsers({String? roleFilter}) async {
    usersLoading = true;
    usersError = null;
    notifyListeners();
    try {
      users = await _service.getAllUsers(roleFilter: roleFilter);
    } catch (e) {
      usersError = e.toString();
      rethrow;
    } finally {
      usersLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshProperties({String? statusFilter}) async {
    propertiesError = null;
    notifyListeners();
    try {
      properties = await _service.getAllProperties(statusFilter: statusFilter);
    } catch (e) {
      propertiesError = e.toString();
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  Future<void> refreshVisits({String? statusFilter}) async {
    visits = await _service.getAllVisits(statusFilter: statusFilter);
    notifyListeners();
  }

  Future<void> verifyLandlord(String userId) async {
    await _service.verifyLandlord(userId);
    await refreshUsers();
  }

  Future<void> updatePropertyStatus(String id, String status) async {
    await _service.updatePropertyStatus(id, status);
    await refreshProperties();
  }

  Future<void> deleteProperty(String id) async {
    await _service.deleteProperty(id);
    await refreshProperties();
  }

  Future<void> deleteUser(String id) async {
    await _service.deleteUser(id);
    await refreshUsers();
  }

  Future<void> updateUserRole(String id, String role) async {
    await _service.updateUserRole(id, role);
    await refreshUsers();
  }

  // ===== ÉTAT REMBOURSEMENTS =====
List<VisitUnlockModel> refundEligibleVisits = [];
List<VisitUnlockModel> refundHistory = [];
int expiredCount = 0;

Future<void> loadRefundData() async {
  try {
    expiredCount = await _service.countExpiredUnlocks();
    refundEligibleVisits = await _service.getRefundEligibleVisits();
    refundHistory = await _service.getRefundHistory();
    notifyListeners();
  } catch (e) {
    errorMessage = e.toString();
    notifyListeners();
  }
}

Future<Map<String, dynamic>> processRefund(
    String unlockId, String reference) async {
  final result = await _service.processRefund(
    unlockId,
    refundReference: reference,
  );
  if (result['success'] == true) {
    await loadRefundData();
  }
  return result;
}

Future<Map<String, dynamic>> extendPin(String unlockId) async {
  final result = await _service.extendPin(unlockId);
  await loadRefundData();
  return result;
}
}
