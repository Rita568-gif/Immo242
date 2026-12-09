// lib/main.dart
import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'theme.dart';

void main() {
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
