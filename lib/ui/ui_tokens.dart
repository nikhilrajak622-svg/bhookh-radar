import 'package:flutter/material.dart';

/// App ke rang aur naap, ek hi jagah.
class Ui {
  Ui._();

  static const Color accent =
      Color(0xFFB9F26B); // lime: active button, highlight
  static const Color brandGreen = Color(0xFF2F6B3A);
  static const Color ink = Color(0xFF10201A);
  static const Color mist = Color(0xFFF1F5F2);
  static const Color glassDark = Color(0xA60F1A14); // ~65% dark
  static const Color glassLight = Color(0xB3FFFFFF);
}

/// Neeche wale pill nav ke liye chhodi gayi jagah (sheet aur cards isse upar rehte hain).
double shellInset(BuildContext context) =>
    88 + MediaQuery.paddingOf(context).bottom;
