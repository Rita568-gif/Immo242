// lib/screens/home_screen.dart
import 'dart:ui';

import 'package:flutter/material.dart';

import '../models/property.dart';
import '../theme.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // IDs des biens débloqués par l'utilisateur courant
  final Set<String> _unlockedPropertyIds = {};

  // Liste de fausses données (Mocks) pour tester le design
  final List<Property> _properties = [
    Property(
      id: '1',
      title: 'Appartement 3 chambres - Centre Ville',
      price: 250000,
      neighborhood: 'Centre-Ville',
      city: 'Brazzaville',
      propertyType: 'APARTMENT',
      visitCount: 5,
      imageUrl: 'https://images.unsplash.com/photo-1522708323590-d24dbb6b0267?w=500&q=80',
      isArchived: false,
    ),
    Property(
      id: '2',
      title: 'Villa moderne avec jardin',
      price: 600000,
      neighborhood: 'Bacongo',
      city: 'Brazzaville',
      propertyType: 'HOUSE',
      visitCount: 12,
      imageUrl: 'https://images.unsplash.com/photo-1600596542815-ffad4c1539a9?w=500&q=80',
      isArchived: false,
    ),
    Property(
      id: '3',
      title: 'Studio meublé - Proche plage',
      price: 120000,
      neighborhood: 'Mpaka',
      city: 'Pointe-Noire',
      propertyType: 'STUDIO',
      visitCount: 2,
      imageUrl: 'https://images.unsplash.com/photo-1502672260266-1c1ef2d93688?w=500&q=80',
      isArchived: false,
    ),
  ];

  void _onUnlockPressed(Property property) {
    // Point d'entrée futur : vérifier connexion / OTP +242 / paiement Mobile Money
    setState(() {
      _unlockedPropertyIds.add(property.id);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Informations débloquées pour : ${property.title}'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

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
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _properties.length,
        itemBuilder: (context, index) {
          final property = _properties[index];
          final isUnlocked = _unlockedPropertyIds.contains(property.id);
          return _buildPropertyCard(property, isUnlocked: isUnlocked);
        },
      ),
    );
  }

  Widget _buildPropertyCard(Property property, {required bool isUnlocked}) {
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
          // Image de l'annonce floutée si non débloquée + bouton "Débloquer"
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: SizedBox(
              height: 180,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(
                      sigmaX: isUnlocked ? 0 : 8,
                      sigmaY: isUnlocked ? 0 : 8,
                    ),
                    child: Image.network(
                      property.imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: Colors.grey.shade200,
                        alignment: Alignment.center,
                        child: const Icon(Icons.home_work_outlined, size: 40),
                      ),
                    ),
                  ),
                  if (!isUnlocked) ...[
                    Container(color: Colors.black.withValues(alpha: 0.22)),
                    Center(
                      child: ElevatedButton.icon(
                        onPressed: () => _onUnlockPressed(property),
                        icon: const Icon(Icons.lock_open, size: 18),
                        label: const Text('Débloquer'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Titre/Nom (flouté si verrouillé) et Prix (toujours visible)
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
                // Localisation (floutée si verrouillé) et type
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
                // Coordonnées du propriétaire (masquées ou floutées avant déblocage)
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
                          ? const Text(
                              'Contact propriétaire disponible après validation',
                              style: TextStyle(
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
                // Compteur de visites et bouton de détail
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
                              // Ouvrir la page détail complète une fois débloqué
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
