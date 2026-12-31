import 'dart:async';

import 'package:flutter/foundation.dart';
import '../core/i18n/lang_controller.dart';
import '../core/net_guard.dart';
import '../models/spot_model.dart';
import '../models/spot_report.dart';
import '../services/spot_repository.dart';
import '../services/user_activity_tracker.dart';
import 'auth_controller.dart';

class BhookhRadarController extends ChangeNotifier {
  BhookhRadarController({
    SpotRepository? repository,
    List<SpotModel>? initialSpots,
    AuthController? authController,
    UserActivityTracker? activityTracker,
    Translate? translate,
  })  : _authController = authController,
        _translate = translate,
        _activityTracker = activityTracker ?? UserActivityTracker(),
        _repository = repository ??
            InMemorySpotRepository(
              initialSpots: initialSpots ?? _defaultSeedSpots(),
            ) {
    final List<SpotModel> seedList = initialSpots ?? _defaultSeedSpots();
    _spots.addAll(seedList);
  }

  final SpotRepository _repository;
  final List<SpotModel> _spots = <SpotModel>[];
  final Map<String, DateTime> _lastVoteBySpotId = <String, DateTime>{};
  final List<DateTime> _recentSpotCreations = <DateTime>[];
  final AuthController? _authController;
  final UserActivityTracker _activityTracker;
  final Translate? _translate;

  // Server par bojh kam karne ke liye
  final CircuitBreaker _breaker = CircuitBreaker();
  final Debouncer _refreshDebouncer =
      Debouncer(const Duration(milliseconds: 600));
  Future<void>? _inFlightRefresh;
  DateTime? _lastFetchAt;
  bool _disposed = false;

  bool _isSyncing = false;
  String? _lastError;

  List<SpotModel> get spots => List<SpotModel>.unmodifiable(_spots);

  List<DateTime> get recentSpotCreations =>
      List<DateTime>.unmodifiable(_recentSpotCreations);

  bool get isSyncing => _isSyncing;

  String? get lastError => _lastError;

  String get activeUserId => _resolveUserId(null);

  String _t(String key, [Map<String, String>? args]) =>
      _translate?.call(key, args) ?? key;

  bool canCreateNewSpot({String? userHash, DateTime? now}) {
    return _activityTracker.canCreateSpot(
      userId: _resolveUserId(userHash),
      now: now,
    );
  }

  Duration remainingCooldownForSpot(
    String spotId, {
    String? userHash,
    DateTime? now,
  }) {
    return _activityTracker.remainingStatusCooldown(
      spotId: spotId,
      userId: _resolveUserId(userHash),
      now: now,
    );
  }

  DateTime? lastVoteAtForSpot(String spotId) => _lastVoteBySpotId[spotId];

  String _resolveUserId(String? explicitUserHash) {
    final String? authUid = _authController?.currentUserId;
    if (authUid != null && authUid.trim().isNotEmpty) {
      return authUid.trim();
    }
    if (explicitUserHash != null && explicitUserHash.trim().isNotEmpty) {
      return explicitUserHash.trim();
    }
    return 'anonymous_local_user';
  }

  SpotModel? findSpotById(String spotId) {
    for (final SpotModel s in _spots) {
      if (s.id == spotId) return s;
    }
    return null;
  }

  Future<void> loadInitialSpots() async {
    _isSyncing = true;
    _lastError = null;
    notifyListeners();

    try {
      final List<SpotModel> fetched = await _repository.fetchSpots();
      _spots
        ..clear()
        ..addAll(fetched.where((SpotModel s) => !s.isExpired));
      _breaker.recordSuccess();
      _lastFetchAt = DateTime.now();
    } catch (_) {
      _breaker.recordFailure();
      _lastError = _t('err.loadSpots');
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Realtime events ki baarish mein baar baar server par mat jao: 600 ms mein ek hi baar.
  void scheduleRefresh() {
    _refreshDebouncer.run(() {
      refreshFromServer();
    });
  }

  /// Server se list dobara lo. Ek waqt par ek hi fetch chalta hai,
  /// 3 sec ke andar dobara fetch skip hota hai, aur server baar baar fail ho to kuch der ruk jaata hai.
  /// force: true = kisi badlaav ke baad (naya fetch zaroor chalega).
  Future<void> refreshFromServer({bool force = false}) async {
    final Future<void>? running = _inFlightRefresh;
    if (running != null) {
      if (!force) return running;
      await running; // pehla fetch khatam hone do, phir taaza fetch
    } else if (!force) {
      final DateTime? last = _lastFetchAt;
      if (last != null &&
          DateTime.now().difference(last) < const Duration(seconds: 3)) {
        return;
      }
    }

    final Future<void> job = _doRefresh(force);
    _inFlightRefresh = job;
    try {
      await job;
    } finally {
      if (identical(_inFlightRefresh, job)) _inFlightRefresh = null;
    }
  }

  Future<void> _doRefresh(bool force) async {
    if (!force && !_breaker.allowRequest) return;
    try {
      final List<SpotModel> fetched = await _repository.fetchSpots();
      _spots
        ..clear()
        ..addAll(fetched.where((SpotModel s) => !s.isExpired));
      _breaker.recordSuccess();
      _lastFetchAt = DateTime.now();
    } catch (_) {
      _breaker.recordFailure(); // purani list dikhti rahegi
    }
    notifyListeners();
  }

  String _friendlyError(Object e) {
    if (e is TimeoutException) return _t('err.timeout');
    final String text = e.toString();
    if (text.contains('daily limit')) return _t('err.dailyLimit');
    if (text.contains('cooldown')) return _t('err.cooldown');
    if (text.contains('rate limit')) return _t('err.rateLimit');
    if (text.contains('login required')) return _t('err.loginRequired');
    if (text.contains('not owner')) return _t('err.notOwner');
    if (text.contains('expired')) return _t('err.expired');
    if (text.contains('too far')) return _t('err.tooFar');
    return _t('err.sync');
  }

  Future<bool> addSpot(
    SpotModel newSpot,
    DateTime createdAt, {
    String? userHash,
  }) async {
    final String effectiveUserId = _resolveUserId(userHash);
    final DateTime createdUtc = createdAt.toUtc();

    if (!_activityTracker.canCreateSpot(
      userId: effectiveUserId,
      now: createdUtc,
    )) {
      _lastError = _t('err.localQuota');
      notifyListeners();
      return false;
    }

    // Turant screen par dikhao (server ka jawab aane tak)
    final int existingIndex =
        _spots.indexWhere((SpotModel s) => s.id == newSpot.id);
    if (existingIndex >= 0) {
      _spots[existingIndex] = newSpot;
    } else {
      _spots.insert(0, newSpot);
    }
    _lastError = null;
    notifyListeners();

    try {
      await _repository.createSpot(
        spot: newSpot,
        createdAtUtc: createdUtc,
        userHash: effectiveUserId,
      );
    } catch (e) {
      // Server ne mana kiya: local limit use mat karo, aur atka hua spot hatao
      _lastError = _friendlyError(e);
      _spots.removeWhere((SpotModel s) => s.id == newSpot.id);
      await refreshFromServer(force: true);
      return false;
    }

    // Server ne maan liya, ab local limit gino
    _recentSpotCreations.add(createdUtc);
    try {
      await _activityTracker.recordSpotCreated(
        userId: effectiveUserId,
        now: createdUtc,
      );
    } catch (_) {
      // Local record fail ho to bhi spot ban chuka hai
    }
    await refreshFromServer(force: true);
    return true;
  }

  Future<bool> updateSpot(
    SpotModel updatedSpot,
    DateTime votedAt, {
    String? userHash,
  }) async {
    final String effectiveUserId = _resolveUserId(userHash);
    final DateTime votedUtc = votedAt.toUtc();
    final String spotId = updatedSpot.id;

    if (!_activityTracker.canUpdateStatus(
      spotId: spotId,
      userId: effectiveUserId,
      now: votedUtc,
    )) {
      final Duration waitTime = _activityTracker.remainingStatusCooldown(
        spotId: spotId,
        userId: effectiveUserId,
        now: votedUtc,
      );
      final int mins = waitTime.inMinutes.clamp(1, 60);
      _lastError = _t('err.localCooldown', <String, String>{'mins': '$mins'});
      notifyListeners();
      return false;
    }

    final int index = _spots.indexWhere((SpotModel s) => s.id == spotId);
    final SpotModel? previous = index >= 0 ? _spots[index] : null;
    if (index >= 0) {
      _spots[index] = updatedSpot;
    }
    _lastError = null;
    notifyListeners();

    try {
      await _repository.updateSpotStatus(
        updatedSpot: updatedSpot,
        votedAtUtc: votedUtc,
        userHash: effectiveUserId,
      );
    } catch (e) {
      // Server ne mana kiya: purani status wapas, cooldown mat lagao
      _lastError = _friendlyError(e);
      if (previous != null) {
        final int idx = _spots.indexWhere((SpotModel s) => s.id == spotId);
        if (idx >= 0) _spots[idx] = previous;
      }
      await refreshFromServer(force: true);
      return false;
    }

    _lastVoteBySpotId[spotId] = votedUtc;
    try {
      await _activityTracker.recordStatusUpdate(
        spotId: spotId,
        userId: effectiveUserId,
        now: votedUtc,
      );
    } catch (_) {
      // Local record fail ho to bhi vote ho chuka hai
    }
    await refreshFromServer(force: true);
    return true;
  }

  /// Quick report (Open now / Closed / Crowded). Spot ke paas hona zaroori hai.
  /// Optimistic: screen turant badalti hai, server mana kare to purani state wapas aa jaati hai.
  Future<bool> reportSpot(
    String spotId,
    SpotReportKind kind,
    double lat,
    double lng,
  ) async {
    final int index = _spots.indexWhere((SpotModel s) => s.id == spotId);
    final SpotModel? before = index >= 0 ? _spots[index] : null;
    if (before != null && kind != SpotReportKind.closed) {
      _spots[index] = before.copyWith(
        lastVerifiedAt: DateTime.now().toUtc(),
        activeAlert: kind == SpotReportKind.crowded
            ? SpotAlert.heavyRush
            : before.activeAlert,
      );
      notifyListeners();
    }

    try {
      await _repository.reportSpot(
        spotId: spotId,
        kind: kind,
        lat: lat,
        lng: lng,
      );
    } catch (e) {
      _lastError = _friendlyError(e);
      if (before != null) {
        final int idx = _spots.indexWhere((SpotModel s) => s.id == spotId);
        if (idx >= 0) _spots[idx] = before;
      }
      notifyListeners();
      await refreshFromServer(force: true);
      return false;
    }
    _lastError = null;
    await refreshFromServer(force: true);
    return true;
  }

  /// Kya ye spot is device ke user ne banaya hai?
  bool isOwner(String spotId) => _repository.isOwner(spotId);

  /// Expire ho chuke spots list se hata do (server bhi inhe chhupa deta hai).
  void pruneExpired() {
    final int before = _spots.length;
    _spots.removeWhere((SpotModel s) => s.isExpired);
    if (_spots.length != before) notifyListeners();
  }

  /// Optimistic: spot turant hat jaata hai, server mana kare to wapas aa jaata hai.
  Future<bool> deleteSpot(String spotId) async {
    final int index = _spots.indexWhere((SpotModel s) => s.id == spotId);
    final SpotModel? removed = index >= 0 ? _spots[index] : null;
    if (removed != null) {
      _spots.removeAt(index);
      notifyListeners();
    }

    try {
      await _repository.deleteSpot(spotId: spotId);
    } catch (e) {
      _lastError = _friendlyError(e);
      if (removed != null) {
        _spots.insert(index.clamp(0, _spots.length), removed);
      }
      notifyListeners();
      return false;
    }
    _lastError = null;
    await refreshFromServer(force: true);
    return true;
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _refreshDebouncer.dispose();
    super.dispose();
  }

  void replaceAllSpots(List<SpotModel> newSpots) {
    _spots
      ..clear()
      ..addAll(newSpots);
    notifyListeners();
  }

  static List<SpotModel> _defaultSeedSpots() {
    final DateTime now = DateTime.now().toUtc();
    return <SpotModel>[
      SpotModel(
        id: 'seed_spot_1',
        name: 'Station Road Chai & Maggi',
        category: SpotCategory.chaiSnacks,
        latitude: 27.4750,
        longitude: 94.9145,
        currentStatus: SpotStatus.open,
        confidenceScore: 3,
        activeAlert: SpotAlert.none,
        lastVerifiedAt: now.subtract(const Duration(minutes: 12)),
        expiresAt: now.add(const Duration(hours: 1, minutes: 48)),
      ),
      SpotModel(
        id: 'seed_spot_2',
        name: 'Highway Dhaba & Paratha Point',
        category: SpotCategory.paratha,
        latitude: 27.4695,
        longitude: 94.9080,
        currentStatus: SpotStatus.closingSoon,
        confidenceScore: 2,
        activeAlert: SpotAlert.policeRound,
        lastVerifiedAt: now.subtract(const Duration(minutes: 25)),
        expiresAt: now.add(const Duration(hours: 1, minutes: 35)),
      ),
    ];
  }
}
