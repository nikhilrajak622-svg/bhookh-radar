import 'dart:math';

import '../constants/app_constants.dart';

class DistanceCalculator {
  DistanceCalculator._();

  /// Returns distance in meters between two lat/lng coordinates.
  static double calculateMeters({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
  }) {
    final double dLat = _degreesToRadians(endLat - startLat);
    final double dLng = _degreesToRadians(endLng - startLng);

    final double lat1Rad = _degreesToRadians(startLat);
    final double lat2Rad = _degreesToRadians(endLat);

    final double a =
        pow(sin(dLat / 2), 2) +
        pow(sin(dLng / 2), 2) * cos(lat1Rad) * cos(lat2Rad);

    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return AppConstants.earthRadiusMeters * c;
  }

  /// Checks if user is within the allowed geofence radius of a spot.
  static bool isWithinRadius({
    required double userLat,
    required double userLng,
    required double spotLat,
    required double spotLng,
    double radiusMeters = AppConstants.maxVerificationRadiusMeters,
  }) {
    final double distance = calculateMeters(
      startLat: userLat,
      startLng: userLng,
      endLat: spotLat,
      endLng: spotLng,
    );
    return distance <= radiusMeters;
  }

  static double _degreesToRadians(double degrees) {
    return degrees * (pi / 180.0);
  }
}
