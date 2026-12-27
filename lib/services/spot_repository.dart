import '../models/spot_model.dart';

abstract class SpotRepository {
  Future<List<SpotModel>> fetchSpots();

  Future<void> createSpot({
    required SpotModel spot,
    required DateTime createdAtUtc,
    required String userHash,
  });

  Future<void> updateSpotStatus({
    required SpotModel updatedSpot,
    required DateTime votedAtUtc,
    required String userHash,
  });

  /// Sirf spot banane wala hi delete kar sakta hai (server bhi yahi check karta hai).
  Future<void> deleteSpot({required String spotId});

  /// Kya ye spot is device ke user ne banaya hai?
  bool isOwner(String spotId);
}

/// Default local in-memory repository for fast MVP testing without backend setup.
class InMemorySpotRepository implements SpotRepository {
  final List<SpotModel> _storage;

  InMemorySpotRepository({List<SpotModel>? initialSpots})
      : _storage = List<SpotModel>.from(initialSpots ?? const <SpotModel>[]);

  @override
  Future<List<SpotModel>> fetchSpots() async {
    return List<SpotModel>.unmodifiable(_storage);
  }

  @override
  Future<void> createSpot({
    required SpotModel spot,
    required DateTime createdAtUtc,
    required String userHash,
  }) async {
    final int index = _storage.indexWhere((SpotModel s) => s.id == spot.id);
    if (index >= 0) {
      _storage[index] = spot;
    } else {
      _storage.insert(0, spot);
    }
  }

  @override
  Future<void> updateSpotStatus({
    required SpotModel updatedSpot,
    required DateTime votedAtUtc,
    required String userHash,
  }) async {
    final int index =
        _storage.indexWhere((SpotModel s) => s.id == updatedSpot.id);
    if (index >= 0) {
      _storage[index] = updatedSpot;
    }
  }

  @override
  Future<void> deleteSpot({required String spotId}) async {
    _storage.removeWhere((SpotModel s) => s.id == spotId);
  }

  @override
  bool isOwner(String spotId) => true;
}
