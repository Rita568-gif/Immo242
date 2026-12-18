// lib/screens/admin/admin_verifications_tab.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../services/api.dart';
import '../../theme.dart';
import 'admin_dashboard_screen.dart';

/// Onglet admin : examen des demandes de certification des propriétaires.
/// Consomme GET /admin/verifications et PATCH /admin/verifications/:id.
class AdminVerificationsTab extends StatefulWidget {
  final String token;

  const AdminVerificationsTab({super.key, required this.token});

  @override
  State<AdminVerificationsTab> createState() => _AdminVerificationsTabState();
}

class _AdminVerificationsTabState extends State<AdminVerificationsTab> {
  List<dynamic> _items = [];
  bool _isLoading = true;
  String? _error;
  String _status = 'PENDING';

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
      final res = await http
          .get(
            Uri.parse('$backendUrl/admin/verifications?status=$_status'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200 || data['success'] != true) {
        throw Exception(data['message'] ?? 'Chargement impossible.');
      }
      setState(() {
        _items = (data['verifications'] as List?) ?? [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _snack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  Future<void> _review(Map<String, dynamic> item, String status) async {
    String? reason;
    if (status == 'REJECTED') {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Refuser la certification'),
          content: TextField(
            controller: ctrl,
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
      if (ok != true) return;
      reason = ctrl.text.trim();
      if (reason.isEmpty) {
        _snack('Le motif du refus est obligatoire.', isError: true);
        return;
      }
    } else {
      final ok = await showDialog<bool>(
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
      if (ok != true) return;
    }

    try {
      final res = await http
          .patch(
            Uri.parse('$backendUrl/admin/verifications/${item['id']}'),
            headers: _headers,
            body: jsonEncode({'status': status, 'reason': reason}),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200 || data['success'] != true) {
        throw Exception(data['message'] ?? 'Traitement impossible.');
      }
      _snack(status == 'APPROVED' ? 'Certification approuvée.' : 'Certification refusée.');
      _load();
    } catch (e) {
      _snack('Erreur : ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    }
  }

  void _viewDocuments(Map<String, dynamic> item) {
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
                  'Documents — ${item['ownerName'] ?? 'Propriétaire'}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item['ownerPhone'] ?? ''}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 16),
                const Text('Carte d’identité', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                _docImage(item['idCardUrl'] as String?),
                const SizedBox(height: 16),
                const Text('Preuve de logement', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                _docImage(item['proofUrl'] as String?),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Fermer'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _docImage(String? url) {
    if (url == null || url.isEmpty) {
      return const Text('Document indisponible (lien expiré ?).');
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

  String _statusLabel(String? s) => switch (s) {
        'PENDING' => 'En attente',
        'APPROVED' => 'Approuvée',
        'REJECTED' => 'Refusée',
        _ => s ?? '',
      };

  Color _statusColor(String? s) => switch (s) {
        'PENDING' => Colors.orange,
        'APPROVED' => Colors.green,
        'REJECTED' => Colors.red,
        _ => AppColors.textMuted,
      };

  String _fmtDate(String? iso) {
    if (iso == null) return '';
    try {
      final d = DateTime.parse(iso).toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      return '${two(d.day)}/${two(d.month)}/${d.year} à ${two(d.hour)}h${two(d.minute)}';
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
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
                        selected: _status == s,
                        selectedColor: AdminDashboardScreen.primary,
                        labelStyle: TextStyle(
                          color: _status == s
                              ? Colors.white
                              : AdminDashboardScreen.textMain,
                        ),
                        onSelected: (_) => setState(() {
                          _status = s;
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
                  : _items.isEmpty
                      ? const Center(child: Text('Aucune demande dans cette catégorie.'))
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: _items.length,
                            itemBuilder: (_, i) {
                              final item = _items[i] as Map<String, dynamic>;
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              item['ownerName'] ?? 'Propriétaire',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _statusColor(item['status'])
                                                  .withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              _statusLabel(item['status'] as String?),
                                              style: TextStyle(
                                                color: _statusColor(item['status']),
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${item['ownerPhone'] ?? ''} • Envoyée le ${_fmtDate(item['createdAt'] as String?)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AdminDashboardScreen.textMuted,
                                        ),
                                      ),
                                      if (item['rejectionReason'] != null)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 4),
                                          child: Text(
                                            'Motif : ${item['rejectionReason']}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.red,
                                            ),
                                          ),
                                        ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton.icon(
                                              onPressed: () => _viewDocuments(item),
                                              icon: const Icon(Icons.visibility, size: 18),
                                              label: const Text('Documents'),
                                            ),
                                          ),
                                          if (item['status'] == 'PENDING') ...[
                                            const SizedBox(width: 8),
                                            FilledButton.icon(
                                              onPressed: () => _review(item, 'APPROVED'),
                                              icon: const Icon(Icons.check, size: 18),
                                              label: const Text('OK'),
                                              style: FilledButton.styleFrom(
                                                backgroundColor: Colors.green,
                                                foregroundColor: Colors.white,
                                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            FilledButton.icon(
                                              onPressed: () => _review(item, 'REJECTED'),
                                              icon: const Icon(Icons.close, size: 18),
                                              label: const Text('Non'),
                                              style: FilledButton.styleFrom(
                                                backgroundColor: Colors.red,
                                                foregroundColor: Colors.white,
                                                padding: const EdgeInsets.symmetric(horizontal: 12),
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
    );
  }
}
