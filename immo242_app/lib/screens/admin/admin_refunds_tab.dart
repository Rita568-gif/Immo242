import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/visit_unlock_model.dart';
import '../../providers/admin_provider.dart';
import 'admin_dashboard_screen.dart';

class AdminRefundsTab extends StatefulWidget {
  const AdminRefundsTab({super.key});

  @override
  State<AdminRefundsTab> createState() => _AdminRefundsTabState();
}

class _AdminRefundsTabState extends State<AdminRefundsTab> {
  String _view = 'eligible'; // eligible | history

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AdminProvider>().loadRefundData();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdminProvider>();

    return Column(
      children: [
        // Sélecteur de vue
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: _SegmentButton(
                  label: 'Éligibles (${provider.refundEligibleVisits.length})',
                  active: _view == 'eligible',
                  onTap: () => setState(() => _view = 'eligible'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SegmentButton(
                  label: 'Historique (${provider.refundHistory.length})',
                  active: _view == 'history',
                  onTap: () => setState(() => _view = 'history'),
                ),
              ),
            ],
          ),
        ),

        // Alerte si déblocages expirés
        if (_view == 'eligible' && provider.expiredCount > 0)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AdminDashboardScreen.warning.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AdminDashboardScreen.warning.withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber,
                    color: AdminDashboardScreen.warning),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${provider.expiredCount} déblocage(s) expiré(s) '
                    'en attente de remboursement ou prolongation.',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),

        Expanded(
          child: RefreshIndicator(
            onRefresh: () => provider.loadRefundData(),
            child: _view == 'eligible'
                ? _buildEligibleList(provider)
                : _buildHistoryList(provider),
          ),
        ),
      ],
    );
  }

  Widget _buildEligibleList(AdminProvider provider) {
    if (provider.refundEligibleVisits.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline,
                size: 60, color: AdminDashboardScreen.success),
            SizedBox(height: 12),
            Text('Aucun remboursement en attente',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600)),
            Text('Tous les déblocages sont à jour.',
                style: TextStyle(color: AdminDashboardScreen.textMuted)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: provider.refundEligibleVisits.length,
      itemBuilder: (_, i) => _EligibleRefundCard(
        visit: provider.refundEligibleVisits[i],
      ),
    );
  }

  Widget _buildHistoryList(AdminProvider provider) {
    if (provider.refundHistory.isEmpty) {
      return const Center(
        child: Text('Aucun remboursement effectué',
            style: TextStyle(color: AdminDashboardScreen.textMuted)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: provider.refundHistory.length,
      itemBuilder: (_, i) => _HistoryRefundCard(
        visit: provider.refundHistory[i],
      ),
    );
  }
}

// ============ SEGMENT BUTTON ============
class _SegmentButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active
              ? AdminDashboardScreen.primary
              : AdminDashboardScreen.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? AdminDashboardScreen.primary
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active
                  ? Colors.white
                  : AdminDashboardScreen.textMain,
            ),
          ),
        ),
      ),
    );
  }
}

// ============ CARTE ÉLIGIBLE ============
class _EligibleRefundCard extends StatelessWidget {
  final VisitUnlockModel visit;
  const _EligibleRefundCard({required this.visit});

  @override
  Widget build(BuildContext context) {
    final hours = visit.hoursSinceExpiry ?? 0;
    final extended = visit.pinExtendedCount;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AdminDashboardScreen.warning.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.schedule,
                      color: AdminDashboardScreen.warning, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        visit.propertyTitle ?? 'Bien supprimé',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${visit.neighborhood ?? ""}, ${visit.city ?? ""}',
                        style: const TextStyle(
                            fontSize: 11,
                            color: AdminDashboardScreen.textMuted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AdminDashboardScreen.warning.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Expiré +${hours.toStringAsFixed(0)}h',
                    style: const TextStyle(
                      color: AdminDashboardScreen.warning,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 18),
            _infoRow('Locataire', visit.tenantName ?? 'Inconnu'),
            _infoRow('Téléphone', visit.tenantPhone ?? 'N/A'),
            _infoRow('Montant payé',
                '${visit.amountPaidXaf.toStringAsFixed(0)} XAF'),
            _infoRow('Fournisseur', visit.paymentProvider),
            _infoRow('PIN expiré le', _formatDateTime(visit.pinExpiresAt)),
            if (extended > 0)
              _infoRow('Prolongations', '$extended fois'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _handleExtend(context),
                    icon: const Icon(Icons.update, size: 18),
                    label: const Text('Prolonger +72h'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AdminDashboardScreen.primary,
                      side: const BorderSide(
                          color: AdminDashboardScreen.primary),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _handleRefund(context),
                    icon: const Icon(Icons.replay, size: 18),
                    label: const Text('Rembourser'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AdminDashboardScreen.success,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 12,
                    color: AdminDashboardScreen.textMuted)),
            Text(value,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w500)),
          ],
        ),
      );

  Future<void> _handleRefund(BuildContext context) async {
    final provider = context.read<AdminProvider>();

    // Génère une référence automatique
    final refCtrl = TextEditingController(
      text: 'REFUND_${DateTime.now().millisecondsSinceEpoch}',
    );

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Confirmer le remboursement'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Rembourser ${visit.amountPaidXaf.toStringAsFixed(0)} XAF à '
              '${visit.tenantName ?? "le locataire"} '
              'via ${visit.paymentProvider}.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: refCtrl,
              decoration: const InputDecoration(
                labelText: 'Référence de remboursement',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AdminDashboardScreen.success,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final result = await provider.processRefund(visit.id, refCtrl.text.trim());
    if (!context.mounted) return;

    if (result['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AdminDashboardScreen.success,
          content: Text(
            'Remboursement effectué ✅ '
            '(${visit.amountPaidXaf.toStringAsFixed(0)} XAF)',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red,
          content: Text('Erreur : ${result['error']}'),
        ),
      );
    }
  }

  Future<void> _handleExtend(BuildContext context) async {
    final provider = context.read<AdminProvider>();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Prolonger le PIN'),
        content: Text(
          'Un nouveau PIN sera généré et valide pendant 72h '
          'pour ${visit.tenantName ?? "le locataire"}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Prolonger'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final result = await provider.extendPin(visit.id);
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AdminDashboardScreen.primary,
        content: Text(
          'PIN prolongé ✅ Nouveau code : ${result['new_pin']} '
          '(valide 72h)',
        ),
      ),
    );
  }

  String _formatDateTime(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

// ============ CARTE HISTORIQUE ============
class _HistoryRefundCard extends StatelessWidget {
  final VisitUnlockModel visit;
  const _HistoryRefundCard({required this.visit});

  @override
  Widget build(BuildContext context) {
    final status = visit.refundStatus ?? 'UNKNOWN';
    final color = _refundColor(status);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(_refundIcon(status), color: color),
        ),
        title: Text(
          visit.propertyTitle ?? 'Bien supprimé',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${visit.tenantName ?? "Locataire"} • '
                '${(visit.refundAmountXaf ?? visit.amountPaidXaf).toStringAsFixed(0)} XAF'),
            if (visit.refundReference != null)
              Text(
                'Réf: ${visit.refundReference}',
                style: const TextStyle(fontSize: 11),
              ),
            if (visit.refundedAt != null)
              Text(
                'Remboursé le ${_formatDateTime(visit.refundedAt!)}',
                style: const TextStyle(
                    fontSize: 11, color: AdminDashboardScreen.textMuted),
              ),
          ],
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            status,
            style: TextStyle(
                color: color, fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }

  Color _refundColor(String s) {
    switch (s) {
      case 'PROCESSED': return AdminDashboardScreen.success;
      case 'PENDING': return AdminDashboardScreen.warning;
      case 'FAILED':
      case 'REJECTED': return Colors.red;
      default: return AdminDashboardScreen.textMuted;
    }
  }

  IconData _refundIcon(String s) {
    switch (s) {
      case 'PROCESSED': return Icons.check_circle;
      case 'PENDING': return Icons.hourglass_top;
      case 'FAILED':
      case 'REJECTED': return Icons.error;
      default: return Icons.help;
    }
  }

  String _formatDateTime(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}