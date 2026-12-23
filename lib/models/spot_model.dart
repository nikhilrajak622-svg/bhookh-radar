import 'package:flutter/material.dart';

enum SpotStatus {
  open,
  closingSoon,
  closed,
  needsCheck;

  static SpotStatus fromString(String? value) {
    switch (value) {
      case 'open':
        return SpotStatus.open;
      case 'closing_soon':
        return SpotStatus.closingSoon;
      case 'closed':
        return SpotStatus.closed;
      case 'needs_check':
      default:
        return SpotStatus.needsCheck;
    }
  }

  String toFirestoreValue() {
    switch (this) {
      case SpotStatus.open:
        return 'open';
      case SpotStatus.closingSoon:
        return 'closing_soon';
      case SpotStatus.closed:
        return 'closed';
      case SpotStatus.needsCheck:
        return 'needs_check';
    }
  }

  String get label {
    switch (this) {
      case SpotStatus.open:
        return 'Khula Hai';
      case SpotStatus.closingSoon:
        return 'Jald Band Hoga';
      case SpotStatus.closed:
        return 'Band Hai';
      case SpotStatus.needsCheck:
        return 'Check Zaroori';
    }
  }
}

enum SpotCategory {
  chaiSnacks,
  paratha,
  fullMeal,
  medicalOrPaan;

  static SpotCategory fromString(String? value) {
    switch (value) {
      case 'chai_snacks':
        return SpotCategory.chaiSnacks;
      case 'paratha':
        return SpotCategory.paratha;
      case 'full_meal':
        return SpotCategory.fullMeal;
      case 'medical_paan':
        return SpotCategory.medicalOrPaan;
      default:
        return SpotCategory.chaiSnacks;
    }
  }

  String toFirestoreValue() {
    switch (this) {
      case SpotCategory.chaiSnacks:
        return 'chai_snacks';
      case SpotCategory.paratha:
        return 'paratha';
      case SpotCategory.fullMeal:
        return 'full_meal';
      case SpotCategory.medicalOrPaan:
        return 'medical_paan';
    }
  }

  String get label {
    switch (this) {
      case SpotCategory.chaiSnacks:
        return 'Chai / Snacks';
      case SpotCategory.paratha:
        return 'Paratha / Dhaba';
      case SpotCategory.fullMeal:
        return 'Full Meal';
      case SpotCategory.medicalOrPaan:
        return 'Medical / Paan';
    }
  }
}

enum SpotAlert {
  none,
  policeRound,
  heavyRush;

  static SpotAlert fromString(String? value) {
    switch (value) {
      case 'police_round':
        return SpotAlert.policeRound;
      case 'heavy_rush':
        return SpotAlert.heavyRush;
      case 'none':
      default:
        return SpotAlert.none;
    }
  }

  String toFirestoreValue() {
    switch (this) {
      case SpotAlert.none:
        return 'none';
      case SpotAlert.policeRound:
        return 'police_round';
      case SpotAlert.heavyRush:
        return 'heavy_rush';
    }
  }

  String? get badgeLabel {
    switch (this) {
      case SpotAlert.none:
        return null;
      case SpotAlert.policeRound:
        return 'Police Round Alert';
      case SpotAlert.heavyRush:
        return 'Heavy Rush';
    }
  }
}

class SpotModel {
  final String id;
  final String name;
  final SpotCategory category;
  final double latitude;
  final double longitude;
  final SpotStatus currentStatus;
  final int confidenceScore;
  final SpotAlert activeAlert;
  final DateTime? lastVerifiedAt;
  final DateTime? expiresAt;
  final double? distanceMeters; // Optional: runtime par UI ke liye

  const SpotModel({
    required this.id,
    required this.name,
    required this.category,
    required this.latitude,
    required this.longitude,
    required this.currentStatus,
    required this.confidenceScore,
    required this.activeAlert,
    this.lastVerifiedAt,
    this.expiresAt,
    this.distanceMeters,
  });

  /// Agar status ka expiry time nikal gaya ho aur status 'open' ya 'closingSoon' tha,
  /// toh automatically 'needsCheck' treat karega.
  bool get isExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  SpotStatus get effectiveStatus {
    if (isExpired &&
        (currentStatus == SpotStatus.open ||
            currentStatus == SpotStatus.closingSoon)) {
      return SpotStatus.needsCheck;
    }
    return currentStatus;
  }

  /// Confidence level ke hisaab se badge color (Green = Verified, Amber = Unverified/Check)
  Color get statusColor {
    switch (effectiveStatus) {
      case SpotStatus.open:
        return confidenceScore >= 2 ? Colors.green : Colors.lightGreen;
      case SpotStatus.closingSoon:
        return Colors.orange;
      case SpotStatus.closed:
        return Colors.redAccent;
      case SpotStatus.needsCheck:
        return Colors.amber;
    }
  }

  /// Safe parser: accepts Map<String, dynamic> with ISO string or epoch ms or DateTime-like values.
  factory SpotModel.fromMap({
    required String id,
    required Map<String, dynamic> data,
    double? distanceMeters,
  }) {
    final dynamic locationRaw = data['location'];
    final Map<String, dynamic> locationMap = locationRaw is Map
        ? Map<String, dynamic>.from(locationRaw)
        : <String, dynamic>{};

    final double lat = _parseDouble(locationMap['lat'] ?? data['lat'], 0.0);
    final double lng = _parseDouble(locationMap['lng'] ?? data['lng'], 0.0);

    final String rawName = (data['name'] ?? 'Unnamed Spot').toString().trim();
    final String safeName = rawName.isEmpty ? 'Unnamed Spot' : rawName;

    final int rawConfidence = _parseInt(data['confidence_score'], 1);
    final int safeConfidence = rawConfidence < 0 ? 0 : rawConfidence;

    return SpotModel(
      id: id,
      name: safeName,
      category: SpotCategory.fromString(data['category']?.toString()),
      latitude: lat,
      longitude: lng,
      currentStatus: SpotStatus.fromString(data['current_status']?.toString()),
      confidenceScore: safeConfidence,
      activeAlert: SpotAlert.fromString(data['active_alert']?.toString()),
      lastVerifiedAt: _parseDateTime(data['last_verified_at']),
      expiresAt: _parseDateTime(data['expires_at']),
      distanceMeters: distanceMeters,
    );
  }

  Map<String, dynamic> toCreateMap({
    required String creatorHash,
    required String geohash,
  }) {
    final DateTime now = DateTime.now().toUtc();
    final DateTime expiry = now.add(const Duration(hours: 2));

    return <String, dynamic>{
      'name': name.trim(),
      'category': category.toFirestoreValue(),
      'location': <String, dynamic>{
        'lat': latitude,
        'lng': longitude,
        'geohash': geohash,
      },
      'current_status': currentStatus.toFirestoreValue(),
      'confidence_score': confidenceScore < 1 ? 1 : confidenceScore,
      'active_alert': activeAlert.toFirestoreValue(),
      'last_verified_at': now.toIso8601String(),
      'expires_at': expiry.toIso8601String(),
      'created_by_hash': creatorHash,
      'created_at': now.toIso8601String(),
    };
  }

  SpotModel copyWith({
    String? id,
    String? name,
    SpotCategory? category,
    double? latitude,
    double? longitude,
    SpotStatus? currentStatus,
    int? confidenceScore,
    SpotAlert? activeAlert,
    DateTime? lastVerifiedAt,
    DateTime? expiresAt,
    double? distanceMeters,
  }) {
    return SpotModel(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      currentStatus: currentStatus ?? this.currentStatus,
      confidenceScore: confidenceScore ?? this.confidenceScore,
      activeAlert: activeAlert ?? this.activeAlert,
      lastVerifiedAt: lastVerifiedAt ?? this.lastVerifiedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      distanceMeters: distanceMeters ?? this.distanceMeters,
    );
  }

  static double _parseDouble(dynamic value, double fallback) {
    if (value is num) {
      final double d = value.toDouble();
      return d.isFinite ? d : fallback;
    }
    if (value is String) {
      final double? parsed = double.tryParse(value);
      if (parsed != null && parsed.isFinite) return parsed;
    }
    return fallback;
  }

  static int _parseInt(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) {
      return DateTime.tryParse(value);
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
    }
    // Agar Firestore Timestamp object aaye toh `.toDate()` method exist karta hai
    try {
      final dynamic dt = value.toDate();
      if (dt is DateTime) return dt;
    } catch (_) {
      // Ignore non-Timestamp objects
    }
    return null;
  }
}
