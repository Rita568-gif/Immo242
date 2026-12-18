// lib/screens/owner_profile_tab.dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../services/api.dart';
import '../theme.dart';

class OwnerProfileTab extends StatefulWidget {
  final String token;

  const OwnerProfileTab({super.key, required this.token});

  @override
  State<OwnerProfileTab> createState() => _OwnerProfileTabState();
}

class _OwnerProfileTabState extends State<OwnerProfileTab> {
  Map<String, dynamic>? _user;
  List<dynamic> _certifications = [];
  List<dynamic> _notifications = [];
  bool _isLoading = true;
  String? _error;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${widget.token}',
      };

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        http
            .get(Uri.parse('$backendUrl/auth/me'), headers: _headers)
            .timeout(const Duration(seconds: 20)),
        http
            .get(Uri.parse('$backendUrl/certifications/me'), headers: _headers)
            .timeout(const Duration(seconds: 20)),
        http
            .get(Uri.parse('$backendUrl/auth/notifications'), headers: _headers)
            .timeout(const Duration(seconds: 20)),
      ]);

      final meData = jsonDecode(results[0].body) as Map<String, dynamic>;
      final certData = jsonDecode(results[1].body) as Map<String, dynamic>;
      final notifData = jsonDecode(results[2].body) as Map<String, dynamic>;

      if (meData['success'] != true) {
        throw Exception(meData['message'] ?? 'Impossible de charger le profil.');
      }

      setState(() {
        _user = meData['user'] as Map<String, dynamic>;
        _certifications = (certData['requests'] as List?) ?? [];
        _notifications = (notifData['notifications'] as List?) ?? [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  Map<String, dynamic>? get _latestCertification =>
      _certifications.isEmpty ? null : _certifications.first as Map<String, dynamic>;

  Future<void> _editProfile() async {
    final user = _user;
    if (user == null) return;

    final nameController =
        TextEditingController(text: user['full_name'] as String? ?? '');
    final emailController =
        TextEditingController(text: user['email'] as String? ?? '');
    final phoneController =
        TextEditingController(text: user['phone_number'] as String? ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifier mes informations'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Nom complet'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Téléphone (+242...)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );

    if (saved != true) return;

    try {
      final response = await http
          .patch(
            Uri.parse('$backendUrl/auth/me'),
            headers: _headers,
            body: jsonEncode({
              'full_name': nameController.text.trim(),
              'email': emailController.text.trim(),
              'phone_number': phoneController.text.trim(),
            }),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(data['message'] ?? 'Impossible de mettre à jour.');
      }
      setState(() => _user = data['user'] as Map<String, dynamic>);
      _showMessage('Profil mis à jour.');
    } catch (e) {
      _showMessage('Erreur : ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    }
  }

  Future<void> _requestCertification() async {
    final result = await showModalBottomSheet<_CertificationFormResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (context) => const _CertificationSheet(),
    );
    if (result == null || !mounted) return;

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$backendUrl/certifications'),
      );
      request.headers['Authorization'] = 'Bearer ${widget.token}';
      request.files.addAll([
        http.MultipartFile.fromBytes(
          'idDocument',
          result.idDocumentBytes,
          filename: result.idDocumentName,
        ),
        http.MultipartFile.fromBytes(
          'proofOfResidence',
          result.proofBytes,
          filename: result.proofName,
        ),
      ]);

      final streamed = await request.send().timeout(const Duration(seconds: 90));
      final response = await http.Response.fromStream(streamed);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 201 || data['success'] != true) {
        throw Exception(data['message'] ?? 'Impossible d’envoyer la demande.');
      }

      _showMessage('Demande de certification envoyée.');
      _loadAll();
    } catch (e) {
      _showMessage('Erreur : ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _user == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? 'Profil introuvable.'),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _loadAll,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    final user = _user!;
    final verified = user['is_identity_verified'] == true;
    final latestCert = _latestCertification;
    final certStatus = latestCert?['status'] as String?;

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Center(
              child: CircleAvatar(
                radius: 50,
                backgroundColor: AppColors.primary,
                child: Text(
                  (user['full_name'] as String? ?? 'P')
                      .substring(0, 1)
                      .toUpperCase(),
                  style: const TextStyle(fontSize: 40, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                user['full_name'] as String? ?? '',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMain,
                ),
              ),
            ),
            Center(
              child: Text(
                user['email'] as String? ?? '',
                style: const TextStyle(fontSize: 16, color: AppColors.textMuted),
              ),
            ),
            if (user['phone_number'] != null)
              Center(
                child: Text(
                  user['phone_number'] as String,
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              ),
            const SizedBox(height: 12),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: verified ? Colors.green.shade50 : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      verified ? Icons.verified : Icons.hourglass_top,
                      size: 16,
                      color: verified ? Colors.green : Colors.orange,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      verified
                          ? 'Compte certifié'
                          : certStatus == 'PENDING'
                              ? 'Certification en cours'
                              : certStatus == 'REJECTED'
                                  ? 'Certification refusée'
                                  : 'Non certifié',
                      style: TextStyle(
                        color: verified
                            ? Colors.green.shade800
                            : Colors.orange.shade800,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ----- Certification -----
            Card(
              color: AppColors.card,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.verified_user, color: AppColors.primary),
                        SizedBox(width: 8),
                        Text(
                          'Certification du compte',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (latestCert != null) ...[
                      _certificationInfo(latestCert),
                      const SizedBox(height: 12),
                    ],
                    if (verified)
                      const Text(
                        'Votre compte est certifié. Aucun document supplémentaire requis.',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                      )
                    else if (certStatus == 'PENDING')
                      const Text(
                        'Votre demande est en cours d’examen par l’administration.',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                      )
                    else ...[
                      const Text(
                        'Pour être certifié, envoyez une photo de votre pièce d’identité et un justificatif de résidence.',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: _requestCertification,
                        icon: const Icon(Icons.upload_file),
                        label: Text(
                          certStatus == 'REJECTED'
                              ? 'Soumettre une nouvelle demande'
                              : 'Demander la certification',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ----- Modifier le profil -----
            Card(
              color: AppColors.card,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: ListTile(
                leading: const Icon(Icons.edit, color: AppColors.primary),
                title: const Text('Modifier mes informations'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _editProfile,
              ),
            ),
            const SizedBox(height: 24),

            // ----- Notifications -----
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Notifications',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8),
            if (_notifications.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'Aucune notification pour le moment.',
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                ),
              )
            else
              ..._notifications.map((n) {
                final notif = n as Map<String, dynamic>;
                final isRead = notif['is_read'] == true;
                return Card(
                  color: AppColors.card,
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.grey.shade200),
                  ),
                  child: ListTile(
                    leading: Icon(
                      notif['type'] == 'CERTIFICATION'
                          ? Icons.verified_user
                          : Icons.notifications,
                      color: isRead ? AppColors.textMuted : AppColors.primary,
                    ),
                    title: Text(
                      notif['message'] as String? ?? '',
                      style: TextStyle(
                        fontWeight: isRead ? FontWeight.normal : FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      _formatDate(notif['created_at'] as String?),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _certificationInfo(Map<String, dynamic> cert) {
    final status = cert['status'] as String?;
    final (label, color) = switch (status) {
      'PENDING' => ('En attente d’examen', Colors.orange),
      'APPROVED' => ('Approuvée', Colors.green),
      'REJECTED' => ('Refusée', Colors.red),
      _ => (status ?? '', Colors.grey),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Dernière demande : ', style: TextStyle(color: AppColors.textMuted)),
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Envoyée le ${_formatDate(cert['created_at'] as String?)}',
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
        if (cert['admin_note'] != null && (cert['admin_note'] as String).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Motif : ${cert['admin_note']}',
              style: const TextStyle(fontSize: 12, color: Colors.red),
            ),
          ),
      ],
    );
  }

  String _formatDate(String? iso) {
    if (iso == null) return '';
    try {
      final date = DateTime.parse(iso).toLocal();
      return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
    } catch (_) {
      return iso;
    }
  }
}

class _CertificationFormResult {
  final Uint8List idDocumentBytes;
  final String idDocumentName;
  final Uint8List proofBytes;
  final String proofName;

  const _CertificationFormResult({
    required this.idDocumentBytes,
    required this.idDocumentName,
    required this.proofBytes,
    required this.proofName,
  });
}

class _CertificationSheet extends StatefulWidget {
  const _CertificationSheet();

  @override
  State<_CertificationSheet> createState() => _CertificationSheetState();
}

class _CertificationSheetState extends State<_CertificationSheet> {
  final _picker = ImagePicker();
  XFile? _idDocument;
  XFile? _proof;
  bool _isPicking = false;

  Future<void> _pick(bool isId) async {
    if (_isPicking) return;
    setState(() => _isPicking = true);
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() => isId ? _idDocument = picked : _proof = picked);
      }
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  Future<void> _submit() async {
    final idDoc = _idDocument;
    final proof = _proof;
    if (idDoc == null || proof == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez ajouter les deux documents.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final idBytes = await idDoc.readAsBytes();
    final proofBytes = await proof.readAsBytes();
    if (!mounted) return;
    Navigator.pop(
      context,
      _CertificationFormResult(
        idDocumentBytes: Uint8List.fromList(idBytes),
        idDocumentName: idDoc.name,
        proofBytes: Uint8List.fromList(proofBytes),
        proofName: proof.name,
      ),
    );
  }

  Widget _docPicker({
    required String label,
    required String hint,
    required IconData icon,
    required XFile? file,
    required bool isId,
  }) {
    return InkWell(
      onTap: _isPicking ? null : () => _pick(isId),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    file?.name ?? hint,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (file != null)
              const Icon(Icons.check_circle, color: Colors.green)
            else
              const Icon(Icons.add_photo_alternate, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Demander la certification',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Vos documents sont transmis de façon sécurisée à l’administration Immo242.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 20),
            _docPicker(
              label: 'Pièce d’identité',
              hint: 'Photo ou scan de votre CNI / passeport',
              icon: Icons.badge,
              file: _idDocument,
              isId: true,
            ),
            const SizedBox(height: 12),
            _docPicker(
              label: 'Justificatif de résidence',
              hint: 'Facture ou attestation de domicile',
              icon: Icons.home,
              file: _proof,
              isId: false,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _isPicking ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('Envoyer la demande'),
            ),
          ],
        ),
      ),
    );
  }
}
