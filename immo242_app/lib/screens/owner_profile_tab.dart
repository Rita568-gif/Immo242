// lib/screens/owner_profile_tab.dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../services/api.dart';
import '../theme.dart';

const Color _kValidated = Color(0xFF16A34A);
const Color _kPending = Color(0xFFF59E0B);

class OwnerProfileTab extends StatefulWidget {
  final String token;

  const OwnerProfileTab({super.key, required this.token});

  @override
  State<OwnerProfileTab> createState() => _OwnerProfileTabState();
}

class _OwnerProfileTabState extends State<OwnerProfileTab> {
  final _picker = ImagePicker();

  Map<String, dynamic>? _user;
  Map<String, dynamic>? _verification; // null = jamais envoyé
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _loadError;

  XFile? _idCard;
  XFile? _proof;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ${widget.token}',
  };

  String get _status => (_verification?['status'] ?? 'NONE').toString();
  bool get _canSubmit => _status == 'NONE' || _status == 'REJECTED';

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw FormatException(
        'Le serveur a renvoyé une réponse invalide '
        '(HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Réponse invalide du serveur.');
    }
    return decoded;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>?> _get(String path) async {
    final res = await http
        .get(Uri.parse('$backendUrl$path'), headers: _headers)
        .timeout(const Duration(seconds: 20));
    final data = _decodeResponse(res);
    if (res.statusCode != 200 || data['success'] != true) {
      throw Exception(data['message'] ?? 'Erreur de chargement.');
    }
    return data;
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final me = await _get('/me');
      final ver = await _get('/verification/me');
      if (!mounted) return;
      setState(() {
        _user = me?['user'] as Map<String, dynamic>?;
        _verification = ver?['verification'] as Map<String, dynamic>?;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _pick({required bool isIdCard}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Prendre une photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choisir dans la galerie'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1800,
      );
      if (file == null || !mounted) return;
      setState(() => isIdCard ? _idCard = file : _proof = file);
    } catch (_) {
      _snack('Impossible de récupérer l’image.', isError: true);
    }
  }

  Future<void> _submit() async {
    if (_idCard == null || _proof == null) {
      _snack(
        'Ajoutez la carte d’identité ET la preuve de logement.',
        isError: true,
      );
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$backendUrl/verification'),
      );
      request.headers['Authorization'] = 'Bearer ${widget.token}';
      request.files.add(
        http.MultipartFile.fromBytes(
          'idCard',
          await _idCard!.readAsBytes(),
          filename: _idCard!.name,
        ),
      );
      request.files.add(
        http.MultipartFile.fromBytes(
          'proofOfResidence',
          await _proof!.readAsBytes(),
          filename: _proof!.name,
        ),
      );
      final streamed = await request.send().timeout(
        const Duration(seconds: 60),
      );
      final res = await http.Response.fromStream(streamed);
      final data = _decodeResponse(res);
      if (res.statusCode != 201 || data['success'] != true) {
        throw Exception(data['message'] ?? 'Envoi impossible.');
      }
      if (!mounted) return;
      setState(() {
        _verification = data['verification'] as Map<String, dynamic>?;
        _idCard = null;
        _proof = null;
      });
      _snack('Documents envoyés. L’administrateur va les examiner.');
    } catch (e) {
      _snack(
        'Erreur : ${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _snack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : _kValidated,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_loadError != null && _user == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    final name = (_user?['fullName'] ?? _user?['full_name'] ?? 'Propriétaire')
        .toString();
    final phone = (_user?['phoneNumber'] ?? _user?['phone_number'] ?? '')
        .toString();
    final verified =
        _status == 'APPROVED' ||
        _user?['isIdentityVerified'] == true ||
        _user?['is_identity_verified'] == true;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildHeader(name, phone, verified),
          const SizedBox(height: 16),
          _buildVerificationCard(verified),
        ],
      ),
    );
  }

  Widget _buildHeader(String name, String phone, bool verified) {
    return Card(
      color: AppColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: AppColors.primary.withValues(alpha: 0.12),
              child: const Icon(Icons.person, color: AppColors.primary),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: AppColors.textMain,
                    ),
                  ),
                  if (phone.isNotEmpty)
                    Text(
                      phone,
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                  if (verified)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified,
                            size: 16,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Propriétaire vérifié',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerificationCard(bool verified) {
    return Card(
      color: AppColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.shield_outlined, color: AppColors.primary),
                SizedBox(width: 8),
                Text(
                  'Certification de la plateforme',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.textMain,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (verified)
              _banner(
                Icons.verified,
                'Votre compte est certifié. Le badge « Propriétaire vérifié » s’affiche sur vos annonces.',
                AppColors.primary,
              )
            else if (_status == 'PENDING')
              _banner(
                Icons.hourglass_top,
                'Documents envoyés : en cours d’examen par l’administrateur.',
                _kPending,
              )
            else ...[
              if (_status == 'REJECTED')
                _banner(
                  Icons.error_outline,
                  'Demande refusée : ${_verification?['rejectionReason'] ?? 'documents illisibles ou non conformes'}. Vous pouvez renvoyer vos documents.',
                  Colors.red,
                )
              else
                const Text(
                  'Envoyez votre carte d’identité et une preuve de logement pour obtenir le badge « Propriétaire vérifié » et rassurer les visiteurs.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
              const SizedBox(height: 16),
              _docPicker(
                label: 'Carte d’identité (image)',
                hint: 'Recto lisible, sans reflet',
                file: _idCard,
                onTap: () => _pick(isIdCard: true),
              ),
              const SizedBox(height: 12),
              _docPicker(
                label: 'Preuve de logement (image)',
                hint: 'Titre de propriété, facture eau/électricité, bail…',
                file: _proof,
                onTap: () => _pick(isIdCard: false),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _isSubmitting || !_canSubmit ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send),
                label: const Text('Envoyer à l’administrateur'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _banner(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _docPicker({
    required String label,
    required String hint,
    required XFile? file,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          border: Border.all(
            color: file == null ? Colors.grey.shade300 : _kValidated,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: file == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.add_a_photo_outlined,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    hint,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: FutureBuilder<Uint8List>(
                  future: file.readAsBytes(),
                  builder: (context, snap) => snap.hasData
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.memory(snap.data!, fit: BoxFit.cover),
                            Positioned(
                              right: 6,
                              bottom: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'Modifier',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : const Center(child: CircularProgressIndicator()),
                ),
              ),
      ),
    );
  }
}
