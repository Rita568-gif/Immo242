import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/property_model.dart';
import '../../providers/admin_provider.dart';
import 'admin_dashboard_screen.dart';

class AdminPropertiesTab extends StatefulWidget {
  const AdminPropertiesTab({super.key});

  @override
  State<AdminPropertiesTab> createState() => _AdminPropertiesTabState();
}

class _AdminPropertiesTabState extends State<AdminPropertiesTab> {
  String _filter = 'ALL';

  Future<void> _refreshProperties(AdminProvider provider) async {
    try {
      await provider.refreshProperties(statusFilter: _filter);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impossible de charger les annonces : $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdminProvider>();
    final filtered = provider.properties
        .where((p) => _filter == 'ALL' || p.status == _filter)
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['ALL', 'AVAILABLE', 'RENTED', 'ARCHIVED']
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
            onRefresh: () => _refreshProperties(provider),
            child: filtered.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: 220,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                provider.propertiesError ??
                                    'Aucune annonce pour ce filtre.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              TextButton.icon(
                                onPressed: () => _refreshProperties(provider),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Réessayer'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) => _PropertyCard(property: filtered[i]),
                  ),
          ),
        ),
      ],
    );
  }
}

class _PropertyCard extends StatelessWidget {
  final PropertyModel property;
  const _PropertyCard({required this.property});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<AdminProvider>();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (property.photosPublic.isNotEmpty)
            Image.network(
              property.photosPublic.first,
              height: 140,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                height: 140,
                color: Colors.grey.shade200,
                child: const Icon(Icons.image_not_supported, size: 40),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        property.title,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    _statusChip(property.status),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${property.neighborhood}, ${property.city}',
                  style: const TextStyle(
                      color: AdminDashboardScreen.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      '${property.priceXaf.toStringAsFixed(0)} XAF',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AdminDashboardScreen.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (property.unlockFeeXaf != null)
                      Text(
                        '• Déblocage: ${property.unlockFeeXaf!.toStringAsFixed(0)} XAF',
                        style: const TextStyle(
                            fontSize: 11, color: AdminDashboardScreen.textMuted),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.person, size: 14, color: AdminDashboardScreen.textMuted),
                    const SizedBox(width: 4),
                    Text(
                      property.landlordName ?? 'Inconnu',
                      style: const TextStyle(
                          fontSize: 12, color: AdminDashboardScreen.textMuted),
                    ),
                    if (property.landlordVerified == true)
                      const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Icon(Icons.verified,
                            size: 14, color: AdminDashboardScreen.success),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (property.status == 'AVAILABLE')
                      TextButton.icon(
                        onPressed: () => provider.updatePropertyStatus(
                            property.id, 'ARCHIVED'),
                        icon: const Icon(Icons.archive, size: 18),
                        label: const Text('Archiver'),
                      ),
                    if (property.status == 'ARCHIVED')
                      TextButton.icon(
                        onPressed: () => provider.updatePropertyStatus(
                            property.id, 'AVAILABLE'),
                        icon: const Icon(Icons.publish, size: 18),
                        label: const Text('Republier'),
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      onPressed: () => _confirmDelete(context, provider),
                      icon: const Icon(Icons.delete, size: 18),
                      label: const Text('Supprimer'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, AdminProvider provider) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer l\'annonce ?'),
        content: Text('L\'annonce "${property.title}" sera supprimée définitivement.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await provider.deleteProperty(property.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Annonce supprimée')),
        );
      }
    }
  }

  Widget _statusChip(String s) {
    Color c;
    switch (s) {
      case 'AVAILABLE': c = AdminDashboardScreen.success; break;
      case 'RENTED': c = AdminDashboardScreen.warning; break;
      default: c = AdminDashboardScreen.textMuted;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(s,
          style: TextStyle(
              color: c, fontSize: 10, fontWeight: FontWeight.w600)),
    );
  }
}
