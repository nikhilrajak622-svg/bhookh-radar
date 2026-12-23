import 'local_json_store.dart';

class UserActivityTracker {
  UserActivityTracker({
    this.maxSpotsPer24Hours = 5,
    this.statusCooldown = const Duration(minutes: 15),
    LocalJsonStore? store,
  }) : _store = store ?? LocalJsonStore.forNamespace('user_activity');

  final int maxSpotsPer24Hours;
  final Duration statusCooldown;
  final LocalJsonStore _store;

  /// userId -> list of timestamps when spots were created
  final Map<String, List<DateTime>> _spotCreationHistory = {};

  /// "${userId}_$spotId" -> last status update timestamp
  final Map<String, DateTime> _lastStatusUpdateAt = {};

  String _normalizeUserId(String? userId) {
    if (userId == null || userId.trim().isEmpty) {
      return 'anonymous_default';
    }
    return userId.trim();
  }

  String _cooldownKey(String? userId, String spotId) {
    return '${_normalizeUserId(userId)}_$spotId';
  }

  Future<void> loadFromStorage() async {
    final JsonMap saved = await _store.readMap();

    _spotCreationHistory.clear();
    final Object? rawCreations = saved['spotCreationHistory'];
    if (rawCreations is Map) {
      for (final MapEntry<Object?, Object?> entry in rawCreations.entries) {
        final String? userKey = entry.key?.toString();
        final Object? items = entry.value;
        if (userKey == null || items is! List) continue;

        final List<DateTime> parsed = <DateTime>[];
        for (final Object? item in items) {
          if (item is String) {
            final DateTime? dt = DateTime.tryParse(item);
            if (dt != null) parsed.add(dt);
          }
        }
        if (parsed.isNotEmpty) {
          _spotCreationHistory[userKey] = parsed;
        }
      }
    }

    _lastStatusUpdateAt.clear();
    final Object? rawCooldowns = saved['lastStatusUpdateAt'];
    if (rawCooldowns is Map) {
      for (final MapEntry<Object?, Object?> entry in rawCooldowns.entries) {
        final String? cooldownKey = entry.key?.toString();
        final Object? val = entry.value;
        if (cooldownKey != null && val is String) {
          final DateTime? dt = DateTime.tryParse(val);
          if (dt != null) {
            _lastStatusUpdateAt[cooldownKey] = dt;
          }
        }
      }
    }
  }

  Future<void> _persist() async {
    final Map<String, List<String>> encodedCreations = <String, List<String>>{};
    for (final MapEntry<String, List<DateTime>> entry
        in _spotCreationHistory.entries) {
      encodedCreations[entry.key] =
          entry.value.map((DateTime dt) => dt.toIso8601String()).toList();
    }

    final Map<String, String> encodedCooldowns = <String, String>{};
    for (final MapEntry<String, DateTime> entry
        in _lastStatusUpdateAt.entries) {
      encodedCooldowns[entry.key] = entry.value.toIso8601String();
    }

    await _store.writeMap(<String, dynamic>{
      'spotCreationHistory': encodedCreations,
      'lastStatusUpdateAt': encodedCooldowns,
    });
  }

  /// Check karta hai ki kya user pichle 24 ghante mein naya spot add kar sakta hai.
  bool canCreateSpot({String? userId, DateTime? now}) {
    final currentTime = now ?? DateTime.now();
    final key = _normalizeUserId(userId);
    final cutoff = currentTime.subtract(const Duration(hours: 24));

    final recentSpots = (_spotCreationHistory[key] ?? [])
        .where((timestamp) => timestamp.isAfter(cutoff))
        .toList();

    _spotCreationHistory[key] = recentSpots;
    return recentSpots.length < maxSpotsPer24Hours;
  }

  /// Spot successfully create hone ke baad timestamp record karein.
  Future<void> recordSpotCreated({String? userId, DateTime? now}) async {
    final currentTime = now ?? DateTime.now();
    final key = _normalizeUserId(userId);
    final cutoff = currentTime.subtract(const Duration(hours: 24));

    final updated = (_spotCreationHistory[key] ?? [])
        .where((timestamp) => timestamp.isAfter(cutoff))
        .toList()
      ..add(currentTime);

    _spotCreationHistory[key] = updated;
    await _persist();
  }

  /// Batata hai ki is user ke liye is spot par abhi cooldown active hai ya nahi.
  Duration remainingStatusCooldown({
    required String spotId,
    String? userId,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final key = _cooldownKey(userId, spotId);
    final lastUpdate = _lastStatusUpdateAt[key];

    if (lastUpdate == null) return Duration.zero;

    final elapsed = currentTime.difference(lastUpdate);
    if (elapsed >= statusCooldown) return Duration.zero;

    return statusCooldown - elapsed;
  }

  bool canUpdateStatus({
    required String spotId,
    String? userId,
    DateTime? now,
  }) {
    return remainingStatusCooldown(
          spotId: spotId,
          userId: userId,
          now: now,
        ) ==
        Duration.zero;
  }

  /// Status update hone ke baad timestamp save karein.
  Future<void> recordStatusUpdate({
    required String spotId,
    String? userId,
    DateTime? now,
  }) async {
    final currentTime = now ?? DateTime.now();
    final key = _cooldownKey(userId, spotId);
    _lastStatusUpdateAt[key] = currentTime;
    await _persist();
  }
}
