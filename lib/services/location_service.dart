import 'package:geolocator/geolocator.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/distance_calculator.dart';

enum LocationErrorType {
  serviceDisabled,
  permissionDenied,
  permissionPermanentlyDenied,
  timeoutOrHardwareError,
}

class LocationResult {
  final Position? position;
  final LocationErrorType? error;
  final String? message;

  const LocationResult._({this.position, this.error, this.message});

  bool get isSuccess => position != null && error == null;

  factory LocationResult.success(Position position) {
    return LocationResult._(position: position);
  }

  factory LocationResult.failure(LocationErrorType error, String message) {
    return LocationResult._(error: error, message: message);
  }
}

class GeofenceCheckResult {
  final bool isAllowed;
  final double distanceMeters;
  final String message;

  const GeofenceCheckResult({
    required this.isAllowed,
    required this.distanceMeters,
    required this.message,
  });
}

class LocationService {
  /// Fetches current GPS position safely with full permission & timeout handling.
  Future<LocationResult> getCurrentLocation() async {
    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return LocationResult.failure(
          LocationErrorType.serviceDisabled,
          'Location services are off. Turn on GPS and try again.',
        );
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return LocationResult.failure(
            LocationErrorType.permissionDenied,
            'Location permission was denied. Please allow it to see nearby spots and verify updates.',
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return LocationResult.failure(
          LocationErrorType.permissionPermanentlyDenied,
          'Location permission is permanently blocked. Enable it in your device settings.',
        );
      }

      try {
        final Position highAccuracyPos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        return LocationResult.success(highAccuracyPos);
      } catch (_) {
        // Fallback to medium accuracy when high accuracy times out indoors
        final Position mediumAccuracyPos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        );
        return LocationResult.success(mediumAccuracyPos);
      }
    } catch (_) {
      return LocationResult.failure(
        LocationErrorType.timeoutOrHardwareError,
        'Getting your location took too long or the GPS signal is weak. Please try again.',
      );
    }
  }

  /// Verifies whether user is close enough to a spot to update its status.
  Future<GeofenceCheckResult> verifyUserNearSpot({
    required double spotLat,
    required double spotLng,
    double maxRadiusMeters = AppConstants.maxVerificationRadiusMeters,
  }) async {
    final double effectiveRadius = (maxRadiusMeters.isNaN ||
            maxRadiusMeters.isInfinite ||
            maxRadiusMeters <= 0)
        ? AppConstants.maxVerificationRadiusMeters
        : maxRadiusMeters;

    final LocationResult locResult = await getCurrentLocation();

    if (!locResult.isSuccess || locResult.position == null) {
      return GeofenceCheckResult(
        isAllowed: false,
        distanceMeters: -1,
        message: locResult.message ?? 'Could not verify your location.',
      );
    }

    final double rawDistance = DistanceCalculator.calculateMeters(
      startLat: locResult.position!.latitude,
      startLng: locResult.position!.longitude,
      endLat: spotLat,
      endLng: spotLng,
    );

    if (rawDistance.isNaN || rawDistance.isInfinite || rawDistance < 0) {
      return const GeofenceCheckResult(
        isAllowed: false,
        distanceMeters: -1,
        message:
            'Could not calculate the distance to the spot. Please try again.',
      );
    }

    if (rawDistance <= effectiveRadius) {
      return GeofenceCheckResult(
        isAllowed: true,
        distanceMeters: rawDistance,
        message: 'Verified: you are ${rawDistance.round()} m from the spot.',
      );
    }

    return GeofenceCheckResult(
      isAllowed: false,
      distanceMeters: rawDistance,
      message:
          'You are ${rawDistance.round()} m from the spot. You need to be within ${effectiveRadius.round()} m to update its status.',
    );
  }
}
