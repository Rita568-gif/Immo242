// lib/screens/admin_certifications_screen.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api.dart';
import '../theme.dart';

class AdminCertificationsScreen extends StatefulWidget {
  final String token;

  const AdminCertificationsScreen({super.key, required this.token});

  @override
  State<AdminCertificationsScreen> createState() =>
      _AdminCertificationsScreenState();
}

class _AdminCertificationsScreenState
    extends State<AdminCertificationsScreen> {
  List<dynamic> _requests = [];
  bool _isLoading = true;
  String? _error;
  String _statusFilter = 'PENDING';

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${widget.token}',
      };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await http
          .get(
            Uri.parse(
              '$backendUrl/certifications/admin?status=$_statusFilter',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(data['message'] ?? 'Impossible de charger les demandes.');
      }
      setState(() {
        _requests = (data['requests'] as List?) ?? [];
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

  Future<void> _review(Map<String, dynamic> request, String decision) async {
    String? note;
    if (decision == 'REJECTED') {
      final noteController = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Refuser la certification'),
          content: TextField(
            controller: noteController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Motif du refus (visible par le propriétaire)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Refuser'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      note = noteController.text.trim();
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Approuver la certification'),
          content: const Text(
            'Le propriétaire sera certifié et notifié de la décision.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Approuver'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      final response = await http
          .patch(
            Uri.parse('$backendUrl/certifications/admin/${request['id']}'),
            headers: _headers,
            body: jsonEncode({'decision': decision, 'note': note}),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(data['message'] ?? 'Impossible de traiter la demande.');
      }
      _showMessage(
        decision == 'APPROVED'
            ? 'Certification approuvée.'
            : 'Certification refusée.',
      );
      _load();
    } catch (e) {
      _showMessage('Erreur : ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    }
  }

  void _viewDocuments(Map<String, dynamic> request) {
    final owner = request['owner'] as Map<String, dynamic>?;
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 600,
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Documents — ${owner?['full_name'] ?? 'Propriétaire'}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 4),
                Text(
                  '${owner?['email'] ?? ''} • ${owner?['phone_number'] ?? ''}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Pièce d’identité',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                _documentImage(request['id_document_url'] as String?),
                const SizedBox(height: 16),
                const Text(
                  'Justificatif de résidence',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                _documentImage(request['proof_of_residence_url'] as String?),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                        label: const Text('Fermer'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _documentImage(String? url) {
    if (url == null || url.isEmpty) {
      return const Text('Document indisponible.');
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        url,
        width: double.infinity,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : const SizedBox(
                height: 200,
                child: Center(child: CircularProgressIndicator()),
              ),
        errorBuilder: (context, error, stack) => Container(
          height: 120,
          alignment: Alignment.center,
          color: Colors.grey.shade200,
          child: const Text('Impossible de charger l’image.'),
        ),
      ),
    );
  }

  String _statusLabel(String? status) => switch (status) {
        'PENDING' => 'En attente',
        'APPROVED' => 'Approuvée',
        'REJECTED' => 'Refusée',
        _ => status ?? '',
      };

  Color _statusColor(String? status) => switch (status) {
        'PENDING' => Colors.orange,
        'APPROVED' => Colors.green,
        'REJECTED' => Colors.red,
        _ => AppColors.textMuted,
      };

  String _formatDate(String? iso) {
    if (iso == null) return '';
    try {
      final date = DateTime.parse(iso).toLocal();
      return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} à ${date.hour.toString().padLeft(2, '0')}h${date.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Certifications propriétaires'),
        backgroundColor: AppColors.card,
        foregroundColor: AppColors.textMain,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['PENDING', 'APPROVED', 'REJECTED']
                    .map(
                      (s) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(_statusLabel(s)),
                          selected: _statusFilter == s,
                          selectedColor: AppColors.primary,
                          labelStyle: TextStyle(
                            color: _statusFilter == s
                                ? Colors.white
                                : AppColors.textMain,
                          ),
                          onSelected: (_) => setState(() {
                            _statusFilter = s;
                            _load();
                          }),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _load,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Réessayer'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _requests.isEmpty
                        ? const Center(
                            child: Text('Aucune demande dans cette catégorie.'),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              itemCount: _requests.length,
                              itemBuilder: (context, index) {
                                final request =
                                    _requests[index] as Map<String, dynamic>;
                                final owner =
                                    request['owner'] as Map<String, dynamic>?;
                                final status = request['status'] as String?;
                                return Card(
                                  color: AppColors.card,
                                  elevation: 0,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: BorderSide(color: Colors.grey.shade200),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    owner?['full_name'] as String? ??
                                                        'Propriétaire',
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 16,
                                                    ),
                                                  ),
                                                  Text(
                                                    '${owner?['email'] ?? ''} • ${owner?['phone_number'] ?? ''}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color:
                                                          AppColors.textMuted,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Container(
                                              padding: const EdgeInsets
                                                  .symmetric(
                                                horizontal: 10,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: _statusColor(status)
                                                    .withValues(alpha: 0.12),
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              child: Text(
                                                _statusLabel(status),
                                                style: TextStyle(
                                                  color: _statusColor(status),
                                                  fontSize: 12,
                                                  fontWeight:
                                                      FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Envoyée le ${_formatDate(request['created_at'] as String?)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                        if (request['admin_note'] != null)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 4),
                                            child: Text(
                                              'Motif : ${request['admin_note']}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Colors.red,
                                              ),
                                            ),
                                          ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                onPressed: () =>
                                                    _viewDocuments(request),
                                                icon: const Icon(
                                                  Icons.visibility,
                                                  size: 18,
                                                ),
                                                label: const Text(
                                                  'Documents',
                                                ),
                                              ),
                                            ),
                                            if (status == 'PENDING') ...[
                                              const SizedBox(width: 8),
                                              FilledButton.icon(
                                                onPressed: () =>
                                                    _review(
                                                  request,
                                                  'APPROVED',
                                                ),
                                                icon: const Icon(
                                                  Icons.check,
                                                  size: 18,
                                                ),
                                                label: const Text('OK'),
                                                style: FilledButton.styleFrom(
                                                  backgroundColor: Colors.green,
                                                  foregroundColor: Colors.white,
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              FilledButton.icon(
                                                onPressed: () =>
                                                    _review(
                                                  request,
                                                  'REJECTED',
                                                ),
                                                icon: const Icon(
                                                  Icons.close,
                                                  size: 18,
                                                ),
                                                label: const Text('Non'),
                                                style: FilledButton.styleFrom(
                                                  backgroundColor: Colors.red,
                                                  foregroundColor: Colors.white,
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
