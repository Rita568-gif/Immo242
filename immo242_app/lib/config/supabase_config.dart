// lib/config/supabase_config.dart
//
// ⚠️ À RENSEIGNER avec tes clés Supabase (Dashboard Supabase → Settings → API)
// Utilise la clé "anon public" / "publishable" — JAMAIS la service_role
// (elle donne un accès admin total et ne doit pas être dans l'app).
class SupabaseConfig {
  static const String url = 'https://VOTRE-PROJET.supabase.co';
  static const String anonKey = 'VOTRE-CLE-ANON-OU-PUBLISHABLE';

  static bool get isConfigured =>
      url.startsWith('https://') &&
      !url.contains('VOTRE-PROJET') &&
      anonKey.isNotEmpty &&
      !anonKey.contains('VOTRE-CLE');
}
