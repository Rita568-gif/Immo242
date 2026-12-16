import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/visit_unlock_model.dart';
import '../../providers/admin_provider.dart';
import 'admin_dashboard_screen.dart';

class AdminVisitsTab extends StatefulWidget {
  const AdminVisitsTab({super.key});

  @override
  State<AdminVisitsTab> createState() => _AdminVisitsTabState();
}

class _AdminVisitsTabState extends State<AdminVisitsTab> {
  String _filter = 'ALL';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdminProvider>();
    final filtered = provider.visits
        .where((v) => _filter == 'ALL' || v.visitStatus == _filter)
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['ALL', 'UNLOCKED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED']
                  .map((s) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s == 'ALL' ? 'Toutes' : s),
                          selected: _filter == s,
                          selectedColor: AdminDashboardScreen.primary,
                          labelStyle: TextStyle(
                            color: _filter == s
                                ? Colors.white
                                : AdminDashboardScreen.textMain,
                          ),
                          onSelected: (_) => setState(() => _filter = s),
                        ),
                      ))
                  .toList(),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => provider.refreshVisits(statusFilter: _filter),
            child: filtered.isEmpty
                ? const Center(child: Text('Aucune visite'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) => _VisitCard(visit: filtered[i]),
                  ),
          ),
        ),
      ],
    );
  }
}

class _VisitCard extends StatelessWidget {
  final VisitUnlockModel visit;
  const _VisitCard({required this.visit});

  @override
  Widget build(BuildContext context) {
    final c = _color(visit.visitStatus);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: c.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_icon(visit.visitStatus), color: c, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        visit.propertyTitle ?? 'Bien supprimé',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Locataire : ${visit.tenantName ?? "Inconnu"}',
                        style: const TextStyle(
                            fontSize: 12, color: AdminDashboardScreen.textMuted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    visit.visitStatus,
                    style: TextStyle(
                        color: c, fontSize: 10, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            _row('Montant payé', '${visit.amountPaidXaf.toStringAsFixed(0)} XAF'),
            _row('Fournisseur', visit.paymentProvider),
            _row('Référence', visit.paymentReference ?? 'N/A'),
            _row('PIN attribué', visit.pinCodeAssigned),
            _row('Expire le', _formatDateTime(visit.pinExpiresAt)),
            if (visit.validatedAt != null)
              _row('Validée le', _formatDateTime(visit.validatedAt!)),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 12, color: AdminDashboardScreen.textMuted)),
            Text(value,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
          ],
        ),
      );

  String _formatDateTime(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Color _color(String s) {
    switch (s) {
      case 'COMPLETED': return AdminDashboardScreen.success;
      case 'IN_PROGRESS': return AdminDashboardScreen.warning;
      case 'UNLOCKED': return AdminDashboardScreen.primary;
      default: return AdminDashboardScreen.textMuted;
    }
  }

  IconData _icon(String s) {
    switch (s) {
      case 'COMPLETED': return Icons.check_circle;
      case 'IN_PROGRESS': return Icons.directions_walk;
      case 'UNLOCKED': return Icons.lock_open;
      default: return Icons.lock;
    }
  }
}