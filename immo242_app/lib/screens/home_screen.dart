// lib/screens/home_screen.dart
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../models/property.dart';
import '../services/api.dart';
import '../theme.dart';
import 'login_screen.dart';

/// Écran d'accueil présentant la liste filtrable des biens immobiliers.
/// - L'image et le prix restent visibles.
/// - Les informations sensibles (titre, localisation, contact) sont floutées
///   tant que le bien n'a pas été débloqué via la modale de paiement (1 %).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.httpClient});

  final http.Client? httpClient;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final http.Client _httpClient;
  late final bool _ownsHttpClient;

  // ===========================================================================
  // ÉTAT DE L'ÉCRAN, FILTRES ET DONNÉES
  // ===========================================================================

  // Identifiants des biens déjà débloqués par l'utilisateur
  final Set<String> _unlockedPropertyIds = {};

  // Code PIN à 4 chiffres généré pour chaque bien débloqué (clé = property.id)
  final Map<String, String> _propertyPins = {};

  // Critères de recherche / filtrage actifs
  String _selectedCity = 'Toutes';
  String _selectedType = 'Tous';
  double? _maxBudget;
  final TextEditingController _budgetController = TextEditingController();
  bool _isLoading = true;
  String? _loadError;

  // Options proposées dans les filtres
  final List<String> _cities = const ['Toutes', 'Brazzaville', 'Pointe-Noire'];
  final List<String> _propertyTypes = const [
    'Tous',
    'APARTMENT',
    'HOUSE',
    'STUDIO',
  ];

  List<Property> _properties = [];

  /// Retourne la liste des biens correspondant aux filtres actifs.
  List<Property> get _filteredProperties {
    return _properties.where((property) {
      if (property.isArchived) return false;

      final matchesCity =
          _selectedCity == 'Toutes' ||
          property.city.toLowerCase() == _selectedCity.toLowerCase();

      final matchesType =
          _selectedType == 'Tous' ||
          property.propertyType.toLowerCase() == _selectedType.toLowerCase();

      final matchesBudget = _maxBudget == null || property.price <= _maxBudget!;

      return matchesCity && matchesType && matchesBudget;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _ownsHttpClient = widget.httpClient == null;
    _httpClient = widget.httpClient ?? http.Client();
    _loadProperties();
  }

  Future<void> _loadProperties() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final response = await _httpClient
          .get(Uri.parse('$backendUrl/properties/public'))
          .timeout(const Duration(seconds: 20));
      final dynamic payload;
      try {
        payload = jsonDecode(response.body);
      } on FormatException {
        throw FormatException(
          'Le serveur a renvoyé une réponse invalide '
          '(HTTP ${response.statusCode}).',
        );
      }

      if (payload is! Map<String, dynamic>) {
        throw const FormatException('Réponse invalide du serveur.');
      }
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          payload['success'] != true) {
        throw Exception(
          payload['message'] ?? 'Impossible de charger les annonces.',
        );
      }

      final rows = payload['properties'];
      if (rows is! List) {
        throw const FormatException('La liste des annonces est invalide.');
      }
      final properties = rows.map((row) {
        if (row is! Map<String, dynamic>) {
          throw const FormatException('Une annonce reçue est invalide.');
        }
        return Property.fromJson(row);
      }).toList();

      if (!mounted) return;
      setState(() {
        _properties = properties;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _isLoading = false;
      });
    }
  }

  /// Met à jour le budget maximum à partir du champ texte.
  void _onBudgetChanged(String value) {
    final cleaned = value.replaceAll(' ', '').trim();
    setState(() {
      if (cleaned.isEmpty) {
        _maxBudget = null;
      } else {
        _maxBudget = double.tryParse(cleaned);
      }
    });
  }

  /// Réinitialise tous les filtres de recherche.
  void _resetFilters() {
    _budgetController.clear();
    setState(() {
      _selectedCity = 'Toutes';
      _selectedType = 'Tous';
      _maxBudget = null;
    });
  }

  @override
  void dispose() {
    // Libération du contrôleur du champ budget à la destruction de l'écran
    _budgetController.dispose();
    if (_ownsHttpClient) _httpClient.close();
    super.dispose();
  }

  // ===========================================================================
  // LOGIQUE MÉTIER : PAIEMENT (1 %) ET GÉNÉRATION DU CODE PIN
  // ===========================================================================

  /// Ouvre la modale de paiement (1 % du prix) pour débloquer un bien
  /// et demande au backend de créer la visite et son code PIN.
  Future<void> _onUnlockPressed(Property property) async {
    // Calcul des frais de déblocage : 1 % du prix du bien
    final feeXaf = (property.price * 0.01).round();

    // État local de la modale
    String selectedProvider = 'MTN_MOMO';
    final phoneController = TextEditingController(text: '+242 06 ');
    bool isPaying = false;
    String? generatedPin;
    String? errorMessage;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalContext) {
        // StatefulBuilder permet de rafraîchir uniquement l'intérieur de la modale
        return StatefulBuilder(
          builder: (context, setModalState) {
            /// Valide le numéro, simule le paiement puis enregistre le déblocage.
            Future<void> confirmPayment() async {
              final phone = phoneController.text.replaceAll(RegExp(r'\s+'), '');

              if (!RegExp(r'^\+242(04|05|06)\d{7}$').hasMatch(phone)) {
                setModalState(() {
                  errorMessage = 'Entre un numéro valide : +24204, +24205 ou +24206 suivi de 7 chiffres.';
                });
                return;
              }

              // Passage en état de chargement pendant le traitement
              setModalState(() {
                isPaying = true;
                errorMessage = null;
              });

              try {
                await Future.delayed(const Duration(seconds: 1));
                final response = await _httpClient
                    .post(
                      Uri.parse('$backendUrl/visits/unlock'),
                      headers: {'Content-Type': 'application/json'},
                      body: jsonEncode({
                        'property_id': property.id,
                        'phone_number': phone,
                      }),
                    )
                    .timeout(const Duration(seconds: 20));
                final Object? decoded;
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
                if (response.statusCode != 201 || decoded['success'] != true) {
                  final serverMessage = decoded['message'];
                  final errorCode = decoded['code'];
                  final message = serverMessage is String
                      ? serverMessage
                      : 'Impossible de créer la visite.';
                  final codeSuffix =
                      errorCode is String &&
                          errorCode.isNotEmpty &&
                          !message.contains(errorCode)
                      ? ' (code $errorCode)'
                      : '';
                  throw Exception('$message$codeSuffix');
                }

                final visit = decoded['visit'];
                final pin = visit is Map<String, dynamic>
                    ? visit['pinCode']
                    : null;
                if (pin is! String || !RegExp(r'^\d{4}$').hasMatch(pin)) {
                  throw const FormatException(
                    'Le serveur n’a pas renvoyé de code PIN valide.',
                  );
                }
                if (!mounted || !context.mounted) return;

                setState(() {
                  _unlockedPropertyIds.add(property.id);
                  _propertyPins[property.id] = pin;
                });
                setModalState(() {
                  isPaying = false;
                  generatedPin = pin;
                });
              } catch (error) {
                if (!context.mounted) return;
                setModalState(() {
                  isPaying = false;
                  errorMessage = error.toString().replaceFirst(
                    'Exception: ',
                    '',
                  );
                });
              }
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: generatedPin == null
                  // Vue 1 : Formulaire de paiement (1 %)
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Débloquer la visite',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Montant simulé : $feeXaf FCFA (aucun débit réel)',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Sélection de l'opérateur Mobile Money
                        Row(
                          children: [
                            Expanded(
                              child: ChoiceChip(
                                label: const Text('MTN MoMo'),
                                selected: selectedProvider == 'MTN_MOMO',
                                onSelected: isPaying
                                    ? null
                                    : (_) => setModalState(
                                        () => selectedProvider = 'MTN_MOMO',
                                      ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ChoiceChip(
                                label: const Text('Airtel Money'),
                                selected: selectedProvider == 'AIRTEL_MONEY',
                                onSelected: isPaying
                                    ? null
                                    : (_) => setModalState(
                                        () => selectedProvider = 'AIRTEL_MONEY',
                                      ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Champ de saisie du numéro Mobile Money
                        TextField(
                          controller: phoneController,
                          keyboardType: TextInputType.phone,
                          enabled: !isPaying,
                          decoration: const InputDecoration(
                            labelText: 'Numéro Mobile Money',
                            border: OutlineInputBorder(),
                          ),
                        ),

                        // Message d'erreur si le numéro est invalide
                        if (errorMessage != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            errorMessage!,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),

                        // Bouton de validation du paiement
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isPaying ? null : confirmPayment,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: isPaying
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Simuler le déblocage'),
                          ),
                        ),
                      ],
                    )
                  // Vue 2 : Confirmation et affichage du code PIN généré
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.check_circle,
                          color: Color(0xFF16A34A),
                          size: 44,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Simulation terminée — Code PIN de visite',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Encadré mettant en valeur le code PIN à 4 chiffres
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F9FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.primary),
                          ),
                          child: Text(
                            generatedPin!,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 8,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Présente ce code PIN au propriétaire sur place.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Bouton de fermeture de la modale
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => Navigator.pop(modalContext),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('Fermer'),
                          ),
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );

    // Libération propre du contrôleur après fermeture de la modale
    phoneController.dispose();
  }

  // ===========================================================================
  // COMPOSANTS D'AFFICHAGE (FILTRES, FLOUTAGE & CARTE DE BIEN)
  // ===========================================================================

  /// Barre compacte de filtres respectant la charte Immo242 :
  /// ville, budget maximum et type de bien.
  Widget _buildFilterBar() {
    final hasActiveFilter =
        _selectedCity != 'Toutes' ||
        _selectedType != 'Tous' ||
        _maxBudget != null;

    return Container(
      color: AppColors.card,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Ligne 1 : Filtre par ville
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _cities.map((city) {
                final isSelected = _selectedCity == city;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(city),
                    selected: isSelected,
                    backgroundColor: AppColors.background,
                    selectedColor: const Color(0xFFF0F9FF),
                    checkmarkColor: AppColors.primary,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.textMain,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                    side: BorderSide(
                      color: isSelected
                          ? AppColors.primary
                          : const Color(0xFFE2E8F0),
                    ),
                    onSelected: (_) {
                      setState(() => _selectedCity = city);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),

          // Ligne 2 : Budget max + bouton réinitialiser
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _budgetController,
                  keyboardType: TextInputType.number,
                  onChanged: _onBudgetChanged,
                  style: const TextStyle(color: AppColors.textMain),
                  decoration: InputDecoration(
                    hintText: 'Budget max (FCFA)',
                    hintStyle: const TextStyle(color: AppColors.textMuted),
                    isDense: true,
                    prefixIcon: const Icon(
                      Icons.payments_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              if (hasActiveFilter) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _resetFilters,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                  ),
                  icon: const Icon(Icons.clear, size: 16),
                  label: const Text('Réinitialiser'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),

          // Ligne 3 : Filtre par type de bien
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _propertyTypes.map((type) {
                final isSelected = _selectedType == type;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(type),
                    selected: isSelected,
                    backgroundColor: AppColors.background,
                    selectedColor: const Color(0xFFF0F9FF),
                    checkmarkColor: AppColors.primary,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.textMain,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                    side: BorderSide(
                      color: isSelected
                          ? AppColors.primary
                          : const Color(0xFFE2E8F0),
                    ),
                    onSelected: (_) {
                      setState(() => _selectedType = type);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  /// Affiche un texte net si [isUnlocked] est vrai, ou flouté sinon.
  Widget _blurText(
    String text, {
    required bool isUnlocked,
    required TextStyle style,
  }) {
    if (isUnlocked) {
      return Text(
        text,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
      child: Text(
        text,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleProperties = _filteredProperties;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Immo242',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.card,
        foregroundColor: AppColors.primary,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppColors.primary),
            tooltip: 'Actualiser les annonces',
            onPressed: _isLoading ? null : _loadProperties,
          ),
          // Accès rapide vers l'écran de connexion
          IconButton(
            icon: const Icon(Icons.login, color: AppColors.primary),
            tooltip: 'Se connecter',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const LoginScreen()),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Impossible de charger les annonces.',
                            style: TextStyle(
                              color: AppColors.textMain,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _loadError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.textMuted),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: _loadProperties,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Réessayer'),
                          ),
                        ],
                      ),
                    ),
                  )
                : visibleProperties.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _properties.isEmpty
                              ? 'Aucune annonce publiée pour le moment.'
                              : 'Aucun bien ne correspond à ces filtres.',
                          style: const TextStyle(color: AppColors.textMuted),
                        ),
                        if (_properties.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _resetFilters,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.primary,
                            ),
                            child: const Text('Réinitialiser les filtres'),
                          ),
                        ],
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: visibleProperties.length,
                    itemBuilder: (context, index) {
                      final property = visibleProperties[index];
                      final isUnlocked = _unlockedPropertyIds.contains(
                        property.id,
                      );
                      final pin = _propertyPins[property.id];
                      return _buildPropertyCard(
                        property,
                        isUnlocked: isUnlocked,
                        pin: pin,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// Construit la carte complète d'un bien immobilier.
  Widget _buildPropertyCard(
    Property property, {
    required bool isUnlocked,
    String? pin,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Image nette du bien + bouton "Débloquer" tant qu'il est verrouillé
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: SizedBox(
              height: 180,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    property.imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: Colors.grey.shade200,
                      alignment: Alignment.center,
                      child: const Icon(Icons.home_work_outlined, size: 40),
                    ),
                  ),
                  if (!isUnlocked)
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: ElevatedButton.icon(
                        onPressed: () => _onUnlockPressed(property),
                        icon: const Icon(Icons.lock_open, size: 16),
                        label: const Text('Débloquer'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // 2. Informations du bien
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Titre (flouté avant déblocage) et Prix (toujours visible)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: _blurText(
                        property.title,
                        isUnlocked: isUnlocked,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textMain,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${property.price.toInt()} FCFA',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Quartier / ville (floutés avant déblocage) et type de bien
                Row(
                  children: [
                    const Icon(
                      Icons.location_on,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _blurText(
                        '${property.neighborhood}, ${property.city}',
                        isUnlocked: isUnlocked,
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '• ${property.propertyType}',
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Contact propriétaire et rappel du code PIN une fois débloqué
                Row(
                  children: [
                    const Icon(
                      Icons.phone,
                      size: 15,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: isUnlocked
                          ? Text(
                              pin != null
                                  ? 'Contact débloqué • PIN: $pin'
                                  : 'Contact débloqué',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textMain,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )
                          : _blurText(
                              '+242 06 000 00 00',
                              isUnlocked: false,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textMuted,
                              ),
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Compteur de visites et bouton d'action principal
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.remove_red_eye,
                          size: 16,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${property.visitCount} visites',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    ElevatedButton(
                      onPressed: isUnlocked
                          ? () {
                              // À relier plus tard à l'écran de détail complet du bien
                            }
                          : () => _onUnlockPressed(property),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(isUnlocked ? 'Voir le détail' : 'Débloquer'),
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
}
