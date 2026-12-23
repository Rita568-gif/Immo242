// lib/screens/owner_dashboard_screen.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../models/property.dart';
import '../services/api.dart';
import '../theme.dart';
import 'owner_profile_tab.dart';

// Couleurs d'état du cahier des charges
const Color _kInProgress = Color(0xFFF59E0B); // Ambre : "Visite en cours"
const Color _kValidated = Color(0xFF16A34A); // Vert : "Visite validée"

const Map<String, String> _propertyTypes = {
  'APARTMENT': 'Appartement',
  'HOUSE': 'Maison / Villa',
  'STUDIO': 'Studio',
  'LAND': 'Terrain',
  'COMMERCIAL': 'Local commercial',
};

String _errorMessage(Object error) =>
    error.toString().replaceFirst('Exception: ', '');

// ==========================================
// ÉCRAN PRINCIPAL
// ==========================================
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
    _OwnerVisitsTab(token: widget.token),
    OwnerProfileTab(token: widget.token),
  ];

  static const _titles = ['Mes Biens', 'Visites', 'Mon Profil'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          _titles[_currentIndex],
          style: const TextStyle(
            color: AppColors.textMain,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppColors.card,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textMain),
        actions: [
          IconButton(
            tooltip: 'Déconnexion',
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      // IndexedStack : garde l'état de chaque onglet (pas de rechargement)
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textMuted,
        backgroundColor: AppColors.card,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_work),
            label: 'Annonces',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.verified_user),
            label: 'Visites',
          ),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profil'),
        ],
      ),
      floatingActionButton: _currentIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () => _propertiesKey.currentState?.showCreateForm(),
              backgroundColor: AppColors.primary,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text(
                'Publier',
                style: TextStyle(color: Colors.white),
              ),
            )
          : null,
    );
  }
}

// ==========================================
// ONGLET 1 : ANNONCES DU PROPRIÉTAIRE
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
  bool _showArchivedOnly = false;

  List<Property> get _visibleProperties => _showArchivedOnly
      ? _properties.where((p) => p.isArchived).toList()
      : _properties.where((p) => !p.isArchived).toList();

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
    final propertyData = await showModalBottomSheet<_PropertyFormResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (context) => const _CreatePropertySheet(),
    );
    if (propertyData == null || !mounted) return;

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$backendUrl/properties'),
      );
      request.headers['Authorization'] = 'Bearer ${widget.token}';
      request.fields.addAll({
        'title': propertyData.title,
        'description': propertyData.description,
        'price': propertyData.price.toString(),
        'neighborhood': propertyData.neighborhood,
        'city': propertyData.city,
        'propertyType': propertyData.propertyType,
        'listingType': propertyData.listingType,
        'exactAddress': propertyData.exactAddress,
        if (propertyData.latitude != null)
          'latitude': propertyData.latitude.toString(),
        if (propertyData.longitude != null)
          'longitude': propertyData.longitude.toString(),
      });
      for (final image in propertyData.images) {
        final bytes = await image.readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes('images', bytes, filename: image.name),
        );
      }

      final streamed = await request.send().timeout(
        const Duration(seconds: 60),
      );
      final response = await http.Response.fromStream(streamed);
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
        _showMessage('Annonce publiée gratuitement.');
      }
    } catch (error) {
      _showMessage('Erreur : ${_errorMessage(error)}', isError: true);
    }
  }

  /// Change le statut : AVAILABLE | RENTED | ARCHIVED
  Future<void> _setStatus(Property property, String status) async {
    if (status == 'ARCHIVED' || status == 'RENTED') {
      final isArchive = status == 'ARCHIVED';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            isArchive ? 'Archiver cette annonce ?' : 'Marquer comme pris ?',
          ),
          content: Text(
            isArchive
                ? 'Elle ne sera plus visible du public mais pourra être restaurée.'
                : 'Le bien ne sera plus proposé aux visiteurs (loué / vendu).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirmer'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      final response = await http
          .patch(
            Uri.parse('$backendUrl/properties/${property.id}/status'),
            headers: _headers,
            body: jsonEncode({'status': status}),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(
          data['message'] ?? 'Impossible de modifier le logement.',
        );
      }
      final updated = Property.fromJson(
        data['property'] as Map<String, dynamic>,
      );
      if (mounted) {
        setState(() {
          _properties = _properties
              .map((p) => p.id == updated.id ? updated : p)
              .toList();
        });
        _showMessage('Annonce mise à jour.');
      }
    } catch (error) {
      _showMessage('Erreur : ${_errorMessage(error)}', isError: true);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : _kValidated,
      ),
    );
  }

  (String, Color) _statusInfo(Property p) {
    switch (p.status) {
      case 'RENTED':
        return ('Loué / Vendu', AppColors.textMuted);
      case 'ARCHIVED':
        return ('Archivé', Colors.orange);
      default:
        return ('Disponible', _kValidated);
    }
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

    final visible = _visibleProperties;

    return RefreshIndicator(
      onRefresh: _loadProperties,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Actives'),
                  selected: !_showArchivedOnly,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                    color: !_showArchivedOnly
                        ? Colors.white
                        : AppColors.textMain,
                  ),
                  onSelected: (_) => setState(() => _showArchivedOnly = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Archivées'),
                  selected: _showArchivedOnly,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                    color: _showArchivedOnly
                        ? Colors.white
                        : AppColors.textMain,
                  ),
                  onSelected: (_) => setState(() => _showArchivedOnly = true),
                ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? ListView(
                    // ListView pour que le pull-to-refresh fonctionne aussi à vide
                    children: [
                      const SizedBox(height: 80),
                      const Icon(
                        Icons.home_work_outlined,
                        size: 56,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          _showArchivedOnly
                              ? 'Aucune annonce archivée.'
                              : 'Aucune annonce pour le moment.',
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (!_showArchivedOnly)
                        Center(
                          child: OutlinedButton.icon(
                            onPressed: showCreateForm,
                            icon: const Icon(Icons.add),
                            label: const Text('Publier une annonce'),
                          ),
                        ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: visible.length,
                    itemBuilder: (context, index) =>
                        _buildPropertyCard(visible[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPropertyCard(Property property) {
    final (statusLabel, statusColor) = _statusInfo(property);
    final unlockFee = property.price * 0.01; // 1% du montant
    final isSale = property.listingType == 'SALE';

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
                    child: const Icon(Icons.home, color: AppColors.primary),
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
              '${property.price.toStringAsFixed(0)} FCFA${isSale ? '' : ' / mois'}',
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text('${property.neighborhood}, ${property.city}'),
            const SizedBox(height: 2),
            Text(
              'Frais de déblocage (1%) : ${unlockFee.toStringAsFixed(0)} FCFA',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                const Icon(
                  Icons.visibility,
                  size: 14,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  '${property.visitCount} visite${property.visitCount > 1 ? 's' : ''}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, color: AppColors.textMuted),
          onSelected: (value) => _setStatus(property, value),
          itemBuilder: (context) => [
            if (property.status != 'AVAILABLE')
              const PopupMenuItem(
                value: 'AVAILABLE',
                child: Text('Remettre disponible'),
              ),
            if (property.status == 'AVAILABLE')
              PopupMenuItem(
                value: 'RENTED',
                child: Text(isSale ? 'Marquer comme vendu' : 'Marquer comme loué'),
              ),
            if (property.status != 'ARCHIVED')
              const PopupMenuItem(value: 'ARCHIVED', child: Text('Archiver')),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// FORMULAIRE DE CRÉATION D'ANNONCE
// ==========================================
class _PropertyFormResult {
  final String title;
  final String description;
  final double price;
  final String neighborhood;
  final String city;
  final String propertyType;
  final String listingType;
  final String exactAddress;
  final double? latitude;
  final double? longitude;
  final List<XFile> images;

  const _PropertyFormResult({
    required this.title,
    required this.description,
    required this.price,
    required this.neighborhood,
    required this.city,
    required this.propertyType,
    required this.listingType,
    required this.exactAddress,
    required this.latitude,
    required this.longitude,
    required this.images,
  });
}

class _CreatePropertySheet extends StatefulWidget {
  const _CreatePropertySheet();

  @override
  State<_CreatePropertySheet> createState() => _CreatePropertySheetState();
}

class _CreatePropertySheetState extends State<_CreatePropertySheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  final _neighborhoodController = TextEditingController();
  final _cityController = TextEditingController(text: 'Brazzaville');
  final _addressController = TextEditingController();
  final _latController = TextEditingController();
  final _lngController = TextEditingController();
  final _picker = ImagePicker();
  final List<XFile> _images = [];
  bool _isPicking = false;
  String _propertyType = 'APARTMENT';
  String _listingType = 'RENT';
  double _price = 0;

  static const int _maxImages = 5;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _neighborhoodController.dispose();
    _cityController.dispose();
    _addressController.dispose();
    _latController.dispose();
    _lngController.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Champ obligatoire' : null;

  String? _optionalCoord(String? value, double min, double max) {
    if (value == null || value.trim().isEmpty) return null;
    final v = double.tryParse(value.trim().replaceAll(',', '.'));
    return v == null || v < min || v > max ? 'Valeur invalide' : null;
  }

  Future<void> _pickImages() async {
    if (_isPicking || _images.length >= _maxImages) return;
    setState(() => _isPicking = true);
    try {
      final picked = await _picker.pickMultiImage(imageQuality: 80);
      if (picked.isEmpty || !mounted) return;
      setState(() {
        for (final image in picked) {
          if (_images.length < _maxImages &&
              !_images.any((e) => e.path == image.path)) {
            _images.add(image);
          }
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible de sélectionner les images.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_images.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez ajouter au moins une photo.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    double? parse(TextEditingController c) => c.text.trim().isEmpty
        ? null
        : double.parse(c.text.trim().replaceAll(',', '.'));

    Navigator.pop(
      context,
      _PropertyFormResult(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        price: double.parse(_priceController.text.trim()),
        neighborhood: _neighborhoodController.text.trim(),
        city: _cityController.text.trim(),
        propertyType: _propertyType,
        listingType: _listingType,
        exactAddress: _addressController.text.trim(),
        latitude: parse(_latController),
        longitude: parse(_lngController),
        images: List.unmodifiable(_images),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSale = _listingType == 'SALE';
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
                  'Publier une annonce',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                const Text(
                  'La publication est gratuite. Les visiteurs paient 1% pour débloquer votre adresse et votre contact.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 16),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'RENT', label: Text('Location')),
                    ButtonSegment(value: 'SALE', label: Text('Vente')),
                  ],
                  selected: {_listingType},
                  onSelectionChanged: (s) =>
                      setState(() => _listingType = s.first),
                ),
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(labelText: 'Titre'),
                  validator: _required,
                  maxLength: 150,
                  textCapitalization: TextCapitalization.sentences,
                ),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(labelText: 'Description'),
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                ),
                DropdownButtonFormField<String>(
                  initialValue: _propertyType,
                  decoration: const InputDecoration(labelText: 'Type de bien'),
                  items: _propertyTypes.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _propertyType = value);
                  },
                ),
                TextFormField(
                  controller: _priceController,
                  decoration: InputDecoration(
                    labelText: isSale
                        ? 'Prix de vente (FCFA)'
                        : 'Loyer mensuel (FCFA)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (v) => setState(
                    () => _price = double.tryParse(v.trim()) ?? 0,
                  ),
                  validator: (value) {
                    final price = double.tryParse(value?.trim() ?? '');
                    return price == null || price <= 0
                        ? 'Entrez un montant valide'
                        : null;
                  },
                ),
                if (_price > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Frais de déblocage visiteur (1%) : ${(_price * 0.01).toStringAsFixed(0)} FCFA',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                TextFormField(
                  controller: _cityController,
                  decoration: const InputDecoration(
                    labelText: 'Ville (Brazzaville, Pointe-Noire…)',
                  ),
                  validator: _required,
                  textCapitalization: TextCapitalization.words,
                ),
                TextFormField(
                  controller: _neighborhoodController,
                  decoration: const InputDecoration(
                    labelText: 'Quartier (public)',
                  ),
                  validator: _required,
                  textCapitalization: TextCapitalization.words,
                ),
                TextFormField(
                  controller: _addressController,
                  decoration: const InputDecoration(
                    labelText: 'Adresse exacte (masquée jusqu’au paiement)',
                    helperText: 'Rue, numéro, parcelle, arrondissement…',
                  ),
                  validator: _required,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _latController,
                        decoration: const InputDecoration(
                          labelText: 'Latitude (opt.)',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        validator: (v) => _optionalCoord(v, -90, 90),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _lngController,
                        decoration: const InputDecoration(
                          labelText: 'Longitude (opt.)',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        validator: (v) => _optionalCoord(v, -180, 180),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Photos (max. $_maxImages)',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const Text(
                  'Ajoutez aussi une photo repère (façade, rue) : elle sera floutée automatiquement pour le public.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 8),
                _buildPhotoPicker(),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Publier gratuitement'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoPicker() {
    if (_images.isEmpty) {
      return OutlinedButton.icon(
        onPressed: _isPicking ? null : _pickImages,
        icon: _isPicking
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add_photo_alternate),
        label: Text(_isPicking ? 'Chargement…' : 'Ajouter des photos'),
      );
    }
    return SizedBox(
      height: 110,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _images.length < _maxImages
            ? _images.length + 1
            : _images.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == _images.length) {
            return InkWell(
              onTap: _isPicking ? null : _pickImages,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 110,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.add_a_photo),
              ),
            );
          }
          final image = _images[index];
          return Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: FutureBuilder<Uint8List>(
                  future: image.readAsBytes(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return Container(
                        width: 110,
                        height: 110,
                        color: Colors.grey.shade200,
                      );
                    }
                    return Image.memory(
                      snapshot.data!,
                      width: 110,
                      height: 110,
                      fit: BoxFit.cover,
                    );
                  },
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: InkWell(
                  onTap: () => setState(() => _images.removeAt(index)),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ==========================================
// ONGLET 2 : VISITES (validation du code PIN sur place)
// ==========================================
class _Visit {
  final String id;
  final String propertyTitle;
  final String tenantName;
  final String status; // UNLOCKED | IN_PROGRESS | COMPLETED | CANCELLED
  final DateTime? pinExpiresAt;

  _Visit.fromJson(Map<String, dynamic> j)
    : id = j['id'].toString(),
      propertyTitle = (j['propertyTitle'] ?? '').toString(),
      tenantName = (j['tenantName'] ?? 'Visiteur').toString(),
      status = (j['visitStatus'] ?? 'UNLOCKED').toString(),
      pinExpiresAt = DateTime.tryParse((j['pinExpiresAt'] ?? '').toString());
}

class _OwnerVisitsTab extends StatefulWidget {
  final String token;

  const _OwnerVisitsTab({required this.token});

  @override
  State<_OwnerVisitsTab> createState() => _OwnerVisitsTabState();
}

class _OwnerVisitsTabState extends State<_OwnerVisitsTab> {
  final _pinController = TextEditingController();
  List<Property> _properties = [];
  List<_Visit> _visits = [];
  String? _selectedPropertyId;
  bool _isLoading = true;
  bool _isValidating = false;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ${widget.token}',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final propsRes = await http
          .get(Uri.parse('$backendUrl/properties'), headers: _headers)
          .timeout(const Duration(seconds: 20));
      final propsData = jsonDecode(propsRes.body) as Map<String, dynamic>;
      final props = propsRes.statusCode == 200 && propsData['success'] == true
          ? (propsData['properties'] as List<dynamic>)
                .map((e) => Property.fromJson(e as Map<String, dynamic>))
                .where((p) => p.status == 'AVAILABLE')
                .toList()
          : <Property>[];

      // ⚠️ Endpoint à créer côté backend : visites liées aux biens du propriétaire
      List<_Visit> visits = [];
      try {
        final visitsRes = await http
            .get(Uri.parse('$backendUrl/visits/owner'), headers: _headers)
            .timeout(const Duration(seconds: 20));
        final visitsData = jsonDecode(visitsRes.body) as Map<String, dynamic>;
        if (visitsRes.statusCode == 200 && visitsData['success'] == true) {
          visits = (visitsData['visits'] as List<dynamic>)
              .map((e) => _Visit.fromJson(e as Map<String, dynamic>))
              .toList();
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _properties = props;
        _visits = visits;
        if (_selectedPropertyId != null &&
            !props.any((p) => p.id.toString() == _selectedPropertyId)) {
          _selectedPropertyId = null;
        }
        if (_selectedPropertyId == null && props.length == 1) {
          _selectedPropertyId = props.first.id.toString();
        }
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _snack('Erreur de chargement : ${_errorMessage(error)}', isError: true);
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

  /// POST /api/v1/visits/validate-pin
  Future<void> _validatePin() async {
    final pin = _pinController.text.trim();
    if (_selectedPropertyId == null) {
      _snack('Choisissez le bien visité.', isError: true);
      return;
    }
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      HapticFeedback.heavyImpact();
      _snack('Entrez le code PIN à 4 chiffres.', isError: true);
      return;
    }

    setState(() => _isValidating = true);
    try {
      final response = await http
          .post(
            Uri.parse('$backendUrl/visits/validate-pin'),
            headers: _headers,
            body: jsonEncode({
              'property_id': _selectedPropertyId,
              'pin_code': pin,
            }),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200 && data['success'] == true) {
        _pinController.clear();
        final count = data['updated_visit_count'];
        _snack(
          count != null
              ? 'Code valide ! Visite en cours (total : $count visites).'
              : 'Code valide ! La visite est maintenant en cours.',
        );
        await _load();
      } else {
        HapticFeedback.heavyImpact(); // retour haptique du cahier des charges
        _snack(
          data['message'] ?? 'Code PIN incorrect. Veuillez réessayer.',
          isError: true,
        );
      }
    } catch (error) {
      HapticFeedback.heavyImpact();
      _snack('Erreur : ${_errorMessage(error)}', isError: true);
    } finally {
      if (mounted) setState(() => _isValidating = false);
    }
  }

  Future<void> _completeVisit(_Visit visit) async {
    try {
      final response = await http
          .patch(
            Uri.parse('$backendUrl/visits/${visit.id}/complete'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(data['message'] ?? 'Impossible de terminer la visite.');
      }
      _snack('Visite terminée.');
      await _load();
      if (mounted) _askRating(visit);
    } catch (error) {
      _snack('Erreur : ${_errorMessage(error)}', isError: true);
    }
  }

  /// Évaluation mutuelle sur 5 étoiles (ponctualité, sérieux du visiteur)
  Future<void> _askRating(_Visit visit) async {
    int score = 5;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Évaluer ${visit.tenantName}'),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: List.generate(
              5,
              (i) => IconButton(
                icon: Icon(
                  i < score ? Icons.star : Icons.star_border,
                  color: _kInProgress,
                ),
                onPressed: () => setLocal(() => score = i + 1),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Plus tard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Envoyer'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await http
          .post(
            Uri.parse('$backendUrl/visits/${visit.id}/rating'),
            headers: _headers,
            body: jsonEncode({'score': score}),
          )
          .timeout(const Duration(seconds: 20));
      _snack('Merci pour votre évaluation.');
    } catch (error) {
      _snack('Erreur : ${_errorMessage(error)}', isError: true);
    }
  }

  (String, Color) _visitStatus(String status) {
    switch (status) {
      case 'IN_PROGRESS':
        return ('Visite en cours', _kInProgress);
      case 'COMPLETED':
        return ('Visite validée', _kValidated);
      case 'CANCELLED':
        return ('Annulée', Colors.red);
      default:
        return ('Débloquée (en attente du visiteur)', AppColors.primary);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildPinCard(),
          const SizedBox(height: 20),
          const Text(
            'Historique des visites',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: AppColors.textMain,
            ),
          ),
          const SizedBox(height: 12),
          if (_visits.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'Aucune visite pour le moment.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            )
          else
            ..._visits.map(_buildVisitCard),
        ],
      ),
    );
  }

  Widget _buildPinCard() {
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
                Icon(Icons.lock_outline, color: AppColors.primary),
                SizedBox(width: 8),
                Text(
                  'Valider une visite',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.textMain,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Dès l’arrivée du visiteur, saisissez le code PIN à 4 chiffres de son Pass Visite.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedPropertyId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Bien visité'),
              items: _properties
                  .map(
                    (p) => DropdownMenuItem(
                      value: p.id.toString(),
                      child: Text(p.title, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _selectedPropertyId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pinController,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 4,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, letterSpacing: 16),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                counterText: '',
                hintText: '••••',
              ),
              onSubmitted: (_) => _validatePin(),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _isValidating ? null : _validatePin,
              icon: _isValidating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle),
              label: const Text('Valider le code'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVisitCard(_Visit visit) {
    final (label, color) = _visitStatus(visit.status);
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    visit.tenantName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Pour : ${visit.propertyTitle}',
              style: const TextStyle(color: AppColors.textMuted),
            ),
            if (visit.status == 'UNLOCKED' && visit.pinExpiresAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Code valable jusqu’au ${_fmt(visit.pinExpiresAt!)}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ),
            if (visit.status == 'IN_PROGRESS')
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _completeVisit(visit),
                    icon: const Icon(Icons.flag),
                    label: const Text('Terminer la visite'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _kValidated,
                      side: const BorderSide(color: _kValidated),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _fmt(DateTime d) {
    final l = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.day)}/${two(l.month)} à ${two(l.hour)}h${two(l.minute)}';
  }
}