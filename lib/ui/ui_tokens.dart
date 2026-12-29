import 'package:flutter/material.dart';

/// App ke rang aur naap, ek hi jagah.
class Ui {
  Ui._();

  /// Selected (frosted-white) glass par text ka rang
  static const Color ink = Color(0xFF10151C);
  static const Color mist = Color(0xFFEEF1F5);
}

/// Neeche wale pill nav ke liye chhodi gayi jagah (sheet aur cards isse upar rehte hain).
double shellInset(BuildContext context) =>
    88 + MediaQuery.paddingOf(context).bottom;
