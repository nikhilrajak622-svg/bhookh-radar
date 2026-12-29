import 'package:flutter/material.dart';

import 'ui_tokens.dart';

ThemeData buildAppTheme() {
  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF4A5A6A),
    brightness: Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Ui.mist,
    // Sab pages ke liye ek jaisa, tez zoom-fade transition
    pageTransitionsTheme: PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        for (final TargetPlatform p in TargetPlatform.values)
          p: const ZoomPageTransitionsBuilder(),
      },
    ),
  );
}
