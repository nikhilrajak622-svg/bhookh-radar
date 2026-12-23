class AppConstants {
  AppConstants._();

  /// Status update karne ke liye maximum allowed distance (meters mein)
  static const double maxVerificationRadiusMeters = 200.0;

  /// Nearby radar spots dikhane ka default radius (km mein)
  static const double defaultRadarRadiusKm = 5.0;

  /// Ek "Open" status kitne ghante baad auto-expire hoga
  static const int spotStatusExpiryHours = 2;

  /// Ek hi spot par dobara vote karne ka cooldown (minutes mein)
  static const int voteCooldownMinutes = 15;

  /// Ek din mein maximum kitne naye spots add kiye ja sakte hain
  static const int maxNewSpotsPerDay = 3;

  /// Earth radius meters mein (Haversine formula ke liye)
  static const double earthRadiusMeters = 6371000.0;
}
