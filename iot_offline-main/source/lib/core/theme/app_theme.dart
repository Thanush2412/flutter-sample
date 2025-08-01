import 'package:flutter/material.dart';

class AppTheme {
  static final darkTheme = ThemeData.dark().copyWith(
    scaffoldBackgroundColor: const Color(0xFF000000),
    primaryColor: const Color(0xFF00D1FF),
    colorScheme: const ColorScheme.dark(
      primary: Color(0xFF00D1FF),
      secondary: Color(0xFF00B4D8),
      background: Color(0xFF000000),
      surface: Color(0xFF181818),
      onPrimary: Colors.white,
      onSecondary: Colors.white,
      onBackground: Colors.white,
      onSurface: Colors.white,
    ),
    cardColor: const Color(0xFF181818),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF000000),
      foregroundColor: Colors.white,
      elevation: 0,
      iconTheme: IconThemeData(color: Colors.white),
      titleTextStyle: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
    ),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(color: Colors.white),
      bodyMedium: TextStyle(color: Colors.white70),
      titleLarge: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
    ),
    iconTheme: const IconThemeData(color: Colors.white),
  );

  static const clayContainerColor = Color(0xFF111111);
  static const clayHighlightColor = Color(0xFF181818);
  static const clayShadowColor = Color(0xFF000000);
  static const clayTextColor = Color(0xFFE0E0E0);
  static const clayAccentColor = Color(0xFF00D1FF);
  static const standardBorderRadius = 16.0;
  static const standardElevation = 8.0;
  static const standardSpread = 2.0;
} 