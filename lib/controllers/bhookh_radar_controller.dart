import 'package:flutter/foundation.dart';
import '../models/spot_model.dart';
import '../services/spot_repository.dart';
import '../services/user_activity_tracker.dart';
import 'auth_controller.dart';

class BhookhRadarController extends ChangeNotifier {
  BhookhRadarController({
    SpotRepository? repository,
    List<SpotModel>? initialSpots,
    AuthController? authController,
    UserActivityTracker? activityTracker,
  })  : _authController = authController,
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

  bool _isSyncing = false;
  String? _lastError;

  List<SpotModel> get spots => List<SpotModel>.unmodifiable(_spots);

  List<DateTime> get recentSpotCreations =>
      List<DateTime>.unmodifiable(_recentSpotCreations);

  bool get isSyncing => _isSyncing;

  String? get lastError => _lastError;

  String get activeUserId => _resolveUserId(null);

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
        ..addAll(fetched);
    } catch (_) {
      _lastError = 'Spots load nahi hue. Internet check karo.';
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Chupchap server se list dobara lo (realtime aur sync ke liye).
  Future<void> refreshFromServer() async {
    try {
      final List<SpotModel> fetched = await _repository.fetchSpots();
      _spots
        ..clear()
        ..addAll(fetched);
    } catch (_) {
      // purani list dikhti rahegi
    }
    notifyListeners();
  }

  String _friendlyError(Object e) {
    final String t = e.toString();
    if (t.contains('daily limit')) {
      return 'Aaj ki spot limit poori ho chuki hai.';
    }
    if (t.contains('cooldown')) {
      return 'Is spot ka status abhi update nahi ho sakta, thodi der baad try karo.';
    }
    if (t.contains('login required')) {
      return 'Login nahi hua. App dobara kholo.';
    }
    return 'Server se sync nahi hua. Dobara try karo.';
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
      _lastError = '24 ghante ki spot creation limit poori ho chuki hai.';
      notifyListeners();
      return false;
    }

    final int existingIndex =
        _spots.indexWhere((SpotModel s) => s.id == newSpot.id);
    if (existingIndex >= 0) {
      _spots[existingIndex] = newSpot;
    } else {
      _spots.insert(0, newSpot);
    }
    _recentSpotCreations.add(createdUtc);
    await _activityTracker.recordSpotCreated(
      userId: effectiveUserId,
      now: createdUtc,
    );
    _lastError = null;
    notifyListeners();

    try {
      await _repository.createSpot(
        spot: newSpot,
        createdAtUtc: createdUtc,
        userHash: effectiveUserId,
      );
      await refreshFromServer();
      return true;
    } catch (e) {
      _lastError = _friendlyError(e);
      await refreshFromServer();
      return false;
    }
  }

  Future<bool> updateSpot(
    SpotModel updatedSpot,
    DateTime votedAt, {
    String? userHash,
  }) async {
    final String effectiveUserId = _resolveUserId(userHash);
    final DateTime votedUtc = votedAt.toUtc();

    if (!_activityTracker.canUpdateStatus(
      spotId: updatedSpot.id,
      userId: effectiveUserId,
      now: votedUtc,
    )) {
      final Duration waitTime = _activityTracker.remainingStatusCooldown(
        spotId: updatedSpot.id,
        userId: effectiveUserId,
        now: votedUtc,
      );
      final int mins = waitTime.inMinutes.clamp(1, 60);
      _lastError =
          'Is spot ka status update karne ke liye $mins min baaki hain.';
      notifyListeners();
      return false;
    }

    final int index =
        _spots.indexWhere((SpotModel s) => s.id == updatedSpot.id);
    if (index >= 0) {
      _spots[index] = updatedSpot;
      _lastVoteBySpotId[updatedSpot.id] = votedUtc;
      await _activityTracker.recordStatusUpdate(
        spotId: updatedSpot.id,
        userId: effectiveUserId,
        now: votedUtc,
      );
      _lastError = null;
      notifyListeners();
    }

    try {
      await _repository.updateSpotStatus(
        updatedSpot: updatedSpot,
        votedAtUtc: votedUtc,
        userHash: effectiveUserId,
      );
      await refreshFromServer();
      return true;
    } catch (e) {
      _lastError = _friendlyError(e);
      await refreshFromServer();
      return false;
    }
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
