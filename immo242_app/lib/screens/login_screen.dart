// lib/screens/login_screen.dart
import 'dart:convert'; // Ajouté pour le JSON

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http; // Ajouté pour les requêtes

import '../services/api.dart';
import '../theme.dart';
import 'admin_certifications_screen.dart';
import 'owner_dashboard_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // Mode : true = connexion, false = inscription
  bool _isLogin = true;
  bool _isLoading = false; // Ajouté pour gérer l'attente

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  void _soumettre() {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || !email.contains('@')) {
      _afficherErreur('Veuillez entrer une adresse e-mail valide');
      return;
    }

    if (password.isEmpty || password.length < 6) {
      _afficherErreur('Le mot de passe doit contenir au moins 6 caractères');
      return;
    }

    if (_isLogin) {
      _seConnecter(email, password);
    } else {
      final confirmPassword = _confirmPasswordController.text;
      if (password != confirmPassword) {
        _afficherErreur('Les mots de passe ne correspondent pas');
        return;
      }
      _creerCompte(email, password);
    }
  }

  // --- CONNEXION AVEC LE BACKEND ---
  Future<void> _seConnecter(String email, String password) async {
    setState(() => _isLoading = true);

    try {
      final response = await http
          .post(
            Uri.parse('$backendUrl/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        _afficherSucces('Connexion réussie !');
        if (!mounted) return;
        final token = data['token'] as String;
        final user = data['user'] as Map<String, dynamic>?;
        final role = user?['role'] as String?;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => role == 'ADMIN'
                ? AdminCertificationsScreen(token: token)
                : OwnerDashboardScreen(token: token),
          ),
        );
      } else {
        _afficherErreur(data['message'] ?? 'Erreur de connexion');
      }
    } catch (e) {
      debugPrint('Erreur connexion API: $e');
      _afficherErreur('Impossible de contacter le serveur ($backendUrl)');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- INSCRIPTION AVEC LE BACKEND ---
  Future<void> _creerCompte(String email, String password) async {
    setState(() => _isLoading = true);

    try {
      final response = await http
          .post(
            Uri.parse('$backendUrl/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body);

      if (response.statusCode == 201 && data['success'] == true) {
        _afficherSucces('Compte propriétaire créé avec succès !');
        if (!mounted) return;
        setState(() {
          _isLogin = true; // Bascule sur l'onglet connexion
          _passwordController.clear();
          _confirmPasswordController.clear();
        });
      } else {
        _afficherErreur(data['message'] ?? 'Erreur lors de la création');
      }
    } catch (e) {
      debugPrint('Erreur inscription API: $e');
      _afficherErreur('Impossible de contacter le serveur ($backendUrl)');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _afficherErreur(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _afficherSucces(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textMain),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              // Titre dynamique
              Text(
                _isLogin
                    ? 'Accédez à votre espace propriétaire'
                    : 'Créez votre compte propriétaire',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMain,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _isLogin ? 'Connectez-vous pour gérer vos biens sur Immo242.' : 'Inscrivez-vous pour publier et gérer vos biens sur Immo242.',
                style: const TextStyle(
                  fontSize: 16,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 30),

              // Toggle Connexion / Inscription
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildTab(
                        label: 'Connexion',
                        isActive: _isLogin,
                        onTap: () => setState(() => _isLogin = true),
                      ),
                    ),
                    Expanded(
                      child: _buildTab(
                        label: 'Inscription',
                        isActive: !_isLogin,
                        onTap: () => setState(() => _isLogin = false),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),

              // Champ e-mail
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: _inputDecoration(
                  label: 'Adresse e-mail',
                  hint: 'exemple@gmail.com',
                  icon: Icons.email,
                ),
              ),
              const SizedBox(height: 20),

              // Champ mot de passe
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                textInputAction: _isLogin
                    ? TextInputAction.done
                    : TextInputAction.next,
                onSubmitted: _isLogin ? (_) => _soumettre() : null,
                decoration: _inputDecoration(
                  label: 'Mot de passe',
                  hint: '••••••••',
                  icon: Icons.lock,
                  suffix: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () {
                      setState(() => _obscurePassword = !_obscurePassword);
                    },
                  ),
                ),
              ),

              // Champ confirmation (uniquement en inscription)
              if (!_isLogin) ...[
                const SizedBox(height: 20),
                TextField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _soumettre(),
                  decoration: _inputDecoration(
                    label: 'Confirmer le mot de passe',
                    hint: '••••••••',
                    icon: Icons.lock,
                    suffix: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: AppColors.textMuted,
                      ),
                      onPressed: () {
                        setState(
                          () => _obscureConfirmPassword =
                              !_obscureConfirmPassword,
                        );
                      },
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 30),

              // Bouton principal
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _soumettre,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          _isLogin ? 'Se connecter' : 'Créer mon compte',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 20),

              // Lien de bascule secondaire
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _isLogin = !_isLogin),
                  child: Text(
                    _isLogin
                        ? "Pas encore de compte ? Inscrivez-vous"
                        : 'Déjà un compte ? Connectez-vous',
                    style: const TextStyle(color: AppColors.primary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTab({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isActive ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isActive ? Colors.white : AppColors.textMuted,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: AppColors.primary),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppColors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
    );
  }
}
