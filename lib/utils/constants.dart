import 'package:flutter/material.dart';

class DemoCredentials {
  // Demo login credentials
  static const String email = 'demo@safezone.com';
  static const String password = 'demo123';

  // You can add more demo users if needed
  static const List<Map<String, String>> demoUsers = [
    {
      'email': 'demo@safezone.com',
      'password': 'demo123',
      'name': 'Demo User',
    },
    {
      'email': 'test@safezone.com',
      'password': 'test123',
      'name': 'Test User',
    },
  ];
}

// App Colors
class AppColors {
  static const Color primary = Color(0xFF2196F3);
  static const Color secondary = Color(0xFF03DAC6);
  static const Color danger = Color(0xFFE53935);
  static const Color success = Color(0xFF4CAF50);
  static const Color warning = Color(0xFFFF9800);
}

// App Strings
class AppStrings {
  static const String appName = 'SafeZone';
  static const String appTagline = 'Stay Safe, Stay Alert';
}
