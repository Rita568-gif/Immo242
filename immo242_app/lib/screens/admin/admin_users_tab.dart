import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/user_model.dart';
import '../../providers/admin_provider.dart';
import 'admin_dashboard_screen.dart';

class AdminUsersTab extends StatefulWidget {
  const AdminUsersTab({super.key});

  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<AdminUsersTab> {
  String _filter = 'ALL';
  final _searchCtrl = TextEditingController();
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdminProvider>();

    final filtered = provider.users.where((u) {
      final matchRole = _filter == 'ALL' || u.role == _filter;
      final matchSearch =
          _search.isEmpty ||
          u.fullName.toLowerCase().contains(_search.toLowerCase()) ||
          u.phoneNumber.contains(_search);
      return matchRole && matchSearch;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                  hintText: 'Rechercher nom ou téléphone...',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: AdminDashboardScreen.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: ['ALL', 'TENANT', 'LANDLORD', 'ADMIN']
                      .map(
                        (r) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(r == 'ALL' ? 'Tous' : r),
                            selected: _filter == r,
                            selectedColor: AdminDashboardScreen.primary,
                            labelStyle: TextStyle(
                              color: _filter == r
                                  ? Colors.white
                                  : AdminDashboardScreen.textMain,
                            ),
                            onSelected: (_) {
                              setState(() => _filter = r);
                              provider
                                  .refreshUsers(roleFilter: r)
                                  .catchError((_) {});
                            },
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => provider.refreshUsers(roleFilter: _filter),
            child: provider.usersLoading && provider.users.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(
                        height: 240,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ],
                  )
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      if (provider.usersError != null)
                        Card(
                          color: Colors.red.shade50,
                          child: ListTile(
                            title: const Text(
                              'Impossible de charger les utilisateurs',
                            ),
                            subtitle: Text(provider.usersError!),
                            trailing: IconButton(
                              tooltip: 'Réessayer',
                              icon: const Icon(Icons.refresh),
                              onPressed: () => provider
                                  .refreshUsers(roleFilter: _filter)
                                  .catchError((_) {}),
                            ),
                          ),
                        ),
                      if (filtered.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 32),
                          child: Center(
                            child: Text(
                              provider.usersError == null
                                  ? 'Aucun utilisateur'
                                  : 'Réessayez après avoir vérifié la connexion.',
                            ),
                          ),
                        )
                      else
                        ...filtered.map((user) => _UserCard(user: user)),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _UserCard extends StatelessWidget {
  final UserModel user;
  const _UserCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<AdminProvider>();
    final roleColor = _roleColor(user.role);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: roleColor.withOpacity(0.15),
          child: Icon(_roleIcon(user.role), color: roleColor),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                user.fullName,
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (user.isIdentityVerified)
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(
                  Icons.verified,
                  color: AdminDashboardScreen.success,
                  size: 18,
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(user.phoneNumber),
            Text(
              '${user.role} • Inscrit le ${_formatDate(user.createdAt)}',
              style: const TextStyle(
                fontSize: 11,
                color: AdminDashboardScreen.textMuted,
              ),
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (action) => _onAction(context, action, provider),
          itemBuilder: (_) => [
            if (user.role == 'LANDLORD' && !user.isIdentityVerified)
              const PopupMenuItem(
                value: 'verify',
                child: Row(
                  children: [
                    Icon(
                      Icons.verified,
                      color: AdminDashboardScreen.success,
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Text('Vérifier propriétaire'),
                  ],
                ),
              ),
            const PopupMenuItem(
              value: 'change_role',
              child: Row(
                children: [
                  Icon(Icons.swap_horiz, size: 18),
                  SizedBox(width: 8),
                  Text('Changer le rôle'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(Icons.delete, color: Colors.red, size: 18),
                  SizedBox(width: 8),
                  Text('Supprimer', style: TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    String action,
    AdminProvider provider,
  ) async {
    try {
      if (action == 'verify') {
        await provider.verifyLandlord(user.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Propriétaire vérifié ✅')),
          );
        }
      } else if (action == 'delete') {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Supprimer l\'utilisateur ?'),
            content: Text(
              'Cette action supprimera ${user.fullName} et toutes ses données.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
        );
        if (confirm == true) {
          await provider.deleteUser(user.id);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Utilisateur supprimé')),
            );
          }
        }
      } else if (action == 'change_role') {
        final newRole = await showDialog<String>(
          context: context,
          builder: (_) => SimpleDialog(
            title: const Text('Nouveau rôle'),
            children: ['TENANT', 'LANDLORD', 'ADMIN']
                .map(
                  (r) => SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, r),
                    child: Text(r),
                  ),
                )
                .toList(),
          ),
        );
        if (newRole != null) {
          await provider.updateUserRole(user.id, newRole);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Rôle mis à jour : $newRole')),
            );
          }
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Action impossible : $e')));
      }
    }
  }

  Color _roleColor(String r) {
    switch (r) {
      case 'ADMIN':
        return Colors.purple;
      case 'LANDLORD':
        return AdminDashboardScreen.primary;
      default:
        return AdminDashboardScreen.primaryLight;
    }
  }

  IconData _roleIcon(String r) {
    switch (r) {
      case 'ADMIN':
        return Icons.admin_panel_settings;
      case 'LANDLORD':
        return Icons.vpn_key;
      default:
        return Icons.person;
    }
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
