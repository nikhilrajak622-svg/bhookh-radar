import 'package:flutter/material.dart';

import '../models/spot_model.dart';
import 'spot_rules.dart';

enum Freshness { fresh, recent, stale }

/// Spot kitna taaza verified hai: 0-10 min fresh, 10 min-2 ghante recent, uske baad stale.
Freshness freshnessOf(SpotModel spot, {DateTime? now}) {
  final DateTime? verified = spot.lastVerifiedAt;
  if (verified == null) return Freshness.stale;
  final int mins =
      (now ?? DateTime.now()).toUtc().difference(verified.toUtc()).inMinutes;
  if (mins <= freshMinutes) return Freshness.fresh;
  if (mins <= recentMinutes) return Freshness.recent;
  return Freshness.stale;
}

/// Map pin aur list ka rang: status + freshness se. Purana spot halka (faded) dikhta hai.
Color spotColor(SpotModel spot) {
  final Freshness f = freshnessOf(spot);
  Color base = switch (spot.effectiveStatus) {
    SpotStatus.closed => Colors.redAccent,
    SpotStatus.closingSoon => Colors.orange,
    SpotStatus.needsCheck => Colors.blueGrey,
    SpotStatus.open => switch (f) {
        Freshness.fresh => Colors.green,
        Freshness.recent => Colors.amber,
        Freshness.stale => Colors.blueGrey,
      },
  };
  if (f == Freshness.stale) {
    base = base.withValues(alpha: 0.55);
  }
  return base;
}

/// "Open now": khula ya jald band hone wala, aur haal hi mein (2 ghante ke andar) verified.
bool isOpenNowSpot(SpotModel spot) {
  final SpotStatus st = spot.effectiveStatus;
  final bool open = st == SpotStatus.open || st == SpotStatus.closingSoon;
  return open && freshnessOf(spot) != Freshness.stale;
}

/// Raat ke thele aur chai points.
bool isLateNightCategory(SpotModel spot) =>
    spot.category == SpotCategory.chaiSnacks ||
    spot.category == SpotCategory.paratha;

/// Har category ka icon (pin aur list mein).
IconData categoryIcon(SpotCategory category) => switch (category) {
      SpotCategory.chaiSnacks => Icons.local_cafe,
      SpotCategory.paratha => Icons.restaurant,
      SpotCategory.fullMeal => Icons.dinner_dining,
      SpotCategory.medicalOrPaan => Icons.local_pharmacy,
      SpotCategory.fuelPump => Icons.local_gas_station,
      SpotCategory.evCharging => Icons.ev_station,
    };
