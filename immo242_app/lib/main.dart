// lib/main.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'screens/home_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialise Supabase (utilisé par les écrans admin)
  // Ne se fait que si les clés sont renseignées dans supabase_config.dart
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
    );
  }

  runApp(const Immo242App());
}

class Immo242App extends StatelessWidget {
  const Immo242App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Immo242',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: AppColors.background,
        primaryColor: AppColors.primary,
        fontFamily: 'Roboto', // Tu pourras changer la police plus tard
      ),
      home: const HomeScreen(),
    );
  }
}
