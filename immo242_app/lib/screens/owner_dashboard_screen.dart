// lib/screens/owner_dashboard_screen.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../models/property.dart';
import '../services/api.dart';
import '../theme.dart';

class OwnerDashboardScreen extends StatefulWidget {
  final String token;

  const OwnerDashboardScreen({super.key, required this.token});

  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  int _currentIndex = 0;
  final GlobalKey<_OwnerPropertiesTabState> _propertiesKey =
      GlobalKey<_OwnerPropertiesTabState>();

  late final List<Widget> _pages = [
    _OwnerPropertiesTab(key: _propertiesKey, token: widget.token),
    const _OwnerRequestsTab(),
    const _OwnerProfileTab(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          _currentIndex == 0
              ? 'Mes Biens'
              : _currentIndex == 1
              ? 'Demandes de visite'
              : 'Mon Profil',
          style: const TextStyle(
            color: AppColors.textMain,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppColors.card,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textMain),
        actions: [
          // Bouton de déconnexion
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            onPressed: () {
              Navigator.pop(
                context,
              ); // Retourne à l'écran précédent (Accueil ou Login)
            },
          ),
        ],
      ),
      body: _pages[_currentIndex],
      // Barre de navigation en bas
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textMuted,
        backgroundColor: AppColors.card,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_work),
            label: 'Annonces',
          ),
          BottomNavigationBarItem(icon: Icon(Icons.people), label: 'Demandes'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profil'),
        ],
      ),
      // Bouton flottant pour ajouter un bien (visible uniquement sur l'onglet Annonces)
      floatingActionButton: _currentIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () {
                _propertiesKey.currentState?.showCreateForm();
              },
              backgroundColor: AppColors.primary,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text(
                'Ajouter',
                style: TextStyle(color: Colors.white),
              ),
            )
          : null,
    );
  }
}

// ==========================================
// ONGLET 1 : LISTE DES ANNONCES DU PROPRIÉTAIRE
// ==========================================
class _OwnerPropertiesTab extends StatefulWidget {
  final String token;

  const _OwnerPropertiesTab({super.key, required this.token});

  @override
  State<_OwnerPropertiesTab> createState() => _OwnerPropertiesTabState();
}

class _OwnerPropertiesTabState extends State<_OwnerPropertiesTab> {
  List<Property> _properties = [];
  bool _isLoading = true;
  String? _loadError;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ${widget.token}',
  };

  @override
  void initState() {
    super.initState();
    _loadProperties();
  }

  Future<void> _loadProperties() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final response = await http
          .get(Uri.parse('$backendUrl/properties'), headers: _headers)
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(
          data['message'] ?? 'Impossible de charger les logements.',
        );
      }

      final properties = (data['properties'] as List<dynamic>)
          .map((item) => Property.fromJson(item as Map<String, dynamic>))
          .toList();
      if (mounted) {
        setState(() {
          _properties = properties;
          _isLoading = false;
          _loadError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        final message = _errorMessage(error);
        setState(() {
          _isLoading = false;
          _loadError = message;
        });
        _showMessage('Erreur de chargement : $message', isError: true);
      }
    }
  }

  Future<void> showCreateForm() async {
    final propertyData = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (context) => const _CreatePropertySheet(),
    );
    if (propertyData == null || !mounted) return;

    try {
      final response = await http
          .post(
            Uri.parse('$backendUrl/properties'),
            headers: _headers,
            body: jsonEncode(propertyData),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 201 || data['success'] != true) {
        throw Exception(
          data['message'] ?? 'Impossible d’enregistrer le logement.',
        );
      }

      if (mounted) {
        setState(() {
          _properties.insert(
            0,
            Property.fromJson(data['property'] as Map<String, dynamic>),
          );
        });
        _showMessage('Logement ajouté.');
      }
    } catch (error) {
      _showMessage('Erreur : ${_errorMessage(error)}', isError: true);
    }
  }

  Future<void> _setArchived(Property property, bool isArchived) async {
    if (isArchived) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Archiver ce logement ?'),
          content: const Text(
            'Il restera dans vos logements archivés et pourra être restauré plus tard.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Archiver'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      final response = await http
          .patch(
            Uri.parse('$backendUrl/properties/${property.id}/archive'),
            headers: _headers,
            body: jsonEncode({'isArchived': isArchived}),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(
          data['message'] ?? 'Impossible de modifier le logement.',
        );
      }

      final updatedProperty = Property.fromJson(
        data['property'] as Map<String, dynamic>,
      );
      if (mounted) {
        setState(() {
          _properties = _properties
              .map(
                (item) =>
                    item.id == updatedProperty.id ? updatedProperty : item,
              )
              .toList();
        });
        _showMessage(isArchived ? 'Logement archivé.' : 'Logement restauré.');
      }
    } catch (error) {
      _showMessage('Erreur : ${_errorMessage(error)}', isError: true);
    }
  }

  String _errorMessage(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null && _properties.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _loadProperties,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }
    if (_properties.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.home_work_outlined,
                size: 56,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 12),
              const Text('Aucun logement pour le moment.'),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: showCreateForm,
                icon: const Icon(Icons.add),
                label: const Text('Ajouter un logement'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadProperties,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _properties.length,
        itemBuilder: (context, index) {
          final property = _properties[index];
          final status = property.isArchived ? 'Archivé' : 'Disponible';
          return Card(
            color: AppColors.card,
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: property.imageUrl.isEmpty
                    ? Container(
                        width: 60,
                        height: 60,
                        color: AppColors.background,
                        child: const Icon(Icons.home, color: AppColors.primary),
                      )
                    : Image.network(
                        property.imageUrl,
                        width: 60,
                        height: 60,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          width: 60,
                          height: 60,
                          color: AppColors.background,
                          child: const Icon(
                            Icons.home,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
              ),
              title: Text(
                property.title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMain,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  Text(
                    '${property.price.toStringAsFixed(0)} FCFA',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text('${property.neighborhood}, ${property.city}'),
                  const SizedBox(height: 4),
                  Text(
                    status,
                    style: TextStyle(
                      color: property.isArchived ? Colors.orange : Colors.green,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              trailing: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: AppColors.textMuted),
                onSelected: (value) =>
                    _setArchived(property, value == 'archive'),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: property.isArchived ? 'restore' : 'archive',
                    child: Text(
                      property.isArchived
                          ? 'Restaurer'
                          : 'Archiver (déjà pris)',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CreatePropertySheet extends StatefulWidget {
  const _CreatePropertySheet();

  @override
  State<_CreatePropertySheet> createState() => _CreatePropertySheetState();
}

class _CreatePropertySheetState extends State<_CreatePropertySheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _priceController = TextEditingController();
  final _neighborhoodController = TextEditingController();
  final _cityController = TextEditingController();
  final _imageUrlController = TextEditingController();
  String _propertyType = 'APARTMENT';

  @override
  void dispose() {
    _titleController.dispose();
    _priceController.dispose();
    _neighborhoodController.dispose();
    _cityController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Champ obligatoire' : null;

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, {
      'title': _titleController.text.trim(),
      'price': double.parse(_priceController.text.trim()),
      'neighborhood': _neighborhoodController.text.trim(),
      'city': _cityController.text.trim(),
      'propertyType': _propertyType,
      'imageUrl': _imageUrlController.text.trim(),
    });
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
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Ajouter un logement',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Titre du logement',
                  ),
                  validator: _required,
                  textCapitalization: TextCapitalization.sentences,
                ),
                TextFormField(
                  controller: _priceController,
                  decoration: const InputDecoration(
                    labelText: 'Loyer mensuel (FCFA)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) {
                    final price = double.tryParse(value?.trim() ?? '');
                    return price == null || price <= 0
                        ? 'Entrez un loyer valide'
                        : null;
                  },
                ),
                TextFormField(
                  controller: _neighborhoodController,
                  decoration: const InputDecoration(labelText: 'Quartier'),
                  validator: _required,
                  textCapitalization: TextCapitalization.words,
                ),
                TextFormField(
                  controller: _cityController,
                  decoration: const InputDecoration(labelText: 'Ville'),
                  validator: _required,
                  textCapitalization: TextCapitalization.words,
                ),
                DropdownButtonFormField<String>(
                  initialValue: _propertyType,
                  decoration: const InputDecoration(
                    labelText: 'Type de logement',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'APARTMENT',
                      child: Text('Appartement'),
                    ),
                    DropdownMenuItem(
                      value: 'HOUSE',
                      child: Text('Maison / Villa'),
                    ),
                    DropdownMenuItem(value: 'STUDIO', child: Text('Studio')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _propertyType = value);
                  },
                ),
                TextFormField(
                  controller: _imageUrlController,
                  decoration: const InputDecoration(
                    labelText: 'Lien de la photo (facultatif)',
                  ),
                  keyboardType: TextInputType.url,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Enregistrer le logement'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ==========================================
// ONGLET 2 : DEMANDES DE VISITE REÇUES
// ==========================================
class _OwnerRequestsTab extends StatelessWidget {
  const _OwnerRequestsTab();

  @override
  Widget build(BuildContext context) {
    // Fausses données
    final requests = [
      {
        'name': 'Jean M.',
        'property': 'Appartement 3 chambres',
        'date': 'Aujourd\'hui à 14h00',
      },
    ];

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: requests.length,
      itemBuilder: (context, index) {
        final req = requests[index];
        return Card(
          color: AppColors.card,
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Colors.grey.shade200),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      req['name']!,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'En attente',
                        style: TextStyle(
                          color: Colors.orange,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Pour : ${req['property']}',
                  style: const TextStyle(color: AppColors.textMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  'Prévue : ${req['date']}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {},
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.red),
                          foregroundColor: Colors.red,
                        ),
                        child: const Text('Refuser'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {},
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Accepter'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ==========================================
// ONGLET 3 : PROFIL DU PROPRIÉTAIRE
// ==========================================
class _OwnerProfileTab extends StatelessWidget {
  const _OwnerProfileTab();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        children: [
          const CircleAvatar(
            radius: 50,
            backgroundColor: AppColors.primary,
            child: Icon(Icons.person, size: 50, color: Colors.white),
          ),
          const SizedBox(height: 16),
          const Text(
            'Nom du Propriétaire',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppColors.textMain,
            ),
          ),
          const Text(
            'proprietaire@email.com',
            style: TextStyle(fontSize: 16, color: AppColors.textMuted),
          ),
          const SizedBox(height: 30),
          ListTile(
            leading: const Icon(Icons.edit, color: AppColors.primary),
            title: const Text('Modifier mes informations'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.verified_user, color: AppColors.primary),
            title: const Text('Vérification du compte'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
        ],
      ),
    );
  }
}
