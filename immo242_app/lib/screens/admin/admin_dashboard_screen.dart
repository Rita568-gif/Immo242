import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/admin_provider.dart';
import 'admin_users_tab.dart';
import 'admin_properties_tab.dart';
import 'admin_visits_tab.dart';
import 'admin_refunds_tab.dart';
import 'admin_verifications_tab.dart';

class AdminDashboardScreen extends StatelessWidget {
  final String token;

  const AdminDashboardScreen({super.key, required this.token});

  // Tokens couleurs Immo242
  static const Color primary = Color(0xFF0284C7);
  static const Color primaryLight = Color(0xFF38BDF8);
  static const Color bg = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color textMain = Color(0xFF0F172A);
  static const Color textMuted = Color(0xFF64748B);
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AdminProvider(token: token)..loadDashboard(),
      child: DefaultTabController(
        length: 6,
        child: Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: primary,
            foregroundColor: Colors.white,
            title: const Row(
              children: [
                Icon(Icons.shield, size: 24),
                SizedBox(width: 8),
                Text(
                  'Immo242 — Administration',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Rafraîchir',
                onPressed: () {
                  context.read<AdminProvider>().loadDashboard();
                },
              ),
            ],
            bottom: const TabBar(
              indicatorColor: Colors.white,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              tabs: [
                Tab(icon: Icon(Icons.dashboard), text: 'Dashboard'),
                Tab(icon: Icon(Icons.people), text: 'Utilisateurs'),
                Tab(icon: Icon(Icons.home_work), text: 'Annonces'),
                Tab(icon: Icon(Icons.fact_check), text: 'Visites'),
                Tab(
                  icon: Icon(Icons.currency_exchange),
                  text: 'Remboursements',
                ),
                Tab(icon: Icon(Icons.verified_user), text: 'Vérifications'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _DashboardTab(),
              AdminUsersTab(),
              AdminPropertiesTab(),
              AdminVisitsTab(),
              AdminRefundsTab(),
              AdminVerificationsTab(token: token),
            ],
          ),
        ),
      ),
    );
  }
}

// ================= DASHBOARD TAB =================
class _DashboardTab extends StatelessWidget {
  const _DashboardTab();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdminProvider>();

    if (provider.isLoading && provider.stats.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () => provider.loadDashboard(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Vue d\'ensemble',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AdminDashboardScreen.textMain,
            ),
          ),
          const SizedBox(height: 16),
          if (provider.statsError != null)
            Card(
              color: Colors.red.shade50,
              child: ListTile(
                title: const Text('Impossible de charger les statistiques'),
                subtitle: Text(provider.statsError!),
                trailing: IconButton(
                  tooltip: 'Réessayer',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => provider.loadDashboard(),
                ),
              ),
            ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.5,
            children: [
              _StatCard(
                title: 'Utilisateurs',
                value: '${provider.stats['total_users'] ?? 0}',
                icon: Icons.people,
                color: AdminDashboardScreen.primary,
              ),
              _StatCard(
                title: 'Annonces',
                value: '${provider.stats['total_properties'] ?? 0}',
                icon: Icons.home_work,
                color: AdminDashboardScreen.primaryLight,
              ),
              _StatCard(
                title: 'Déblocages payés',
                value: '${provider.stats['total_unlocks'] ?? 0}',
                icon: Icons.lock_open,
                color: AdminDashboardScreen.success,
              ),
              _StatCard(
                title: 'Propriétaires vérifiés',
                value: '${provider.stats['verified_landlords'] ?? 0}',
                icon: Icons.verified_user,
                color: AdminDashboardScreen.warning,
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Text(
            'Activité récente',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AdminDashboardScreen.textMain,
            ),
          ),
          const SizedBox(height: 8),
          if (provider.visits.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'Aucune activité récente',
                    style: TextStyle(color: AdminDashboardScreen.textMuted),
                  ),
                ),
              ),
            )
          else
            ...provider.visits
                .take(5)
                .map(
                  (visit) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: _statusColor(visit.visitStatus)
                            .withOpacity(0.15),
                        child: Icon(
                          _statusIcon(visit.visitStatus),
                          color: _statusColor(visit.visitStatus),
                        ),
                      ),
                      title: Text(
                        visit.propertyTitle ?? 'Bien supprimé',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${visit.tenantName ?? "Locataire"} • ${visit.amountPaidXaf.toStringAsFixed(0)} XAF',
                        style: const TextStyle(
                          color: AdminDashboardScreen.textMuted,
                        ),
                      ),
                      trailing: _StatusChip(
                        status: visit.visitStatus,
                        color: _statusColor(visit.visitStatus),
                      ),
                    ),
                  ),
                ),
        ],
      ),
    );
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'COMPLETED':
        return AdminDashboardScreen.success;
      case 'IN_PROGRESS':
        return AdminDashboardScreen.warning;
      case 'UNLOCKED':
        return AdminDashboardScreen.primary;
      default:
        return AdminDashboardScreen.textMuted;
    }
  }

  IconData _statusIcon(String s) {
    switch (s) {
      case 'COMPLETED':
        return Icons.check_circle;
      case 'IN_PROGRESS':
        return Icons.directions_walk;
      case 'UNLOCKED':
        return Icons.lock_open;
      default:
        return Icons.lock;
    }
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminDashboardScreen.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              color: AdminDashboardScreen.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  final Color color;

  const _StatusChip({required this.status, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
