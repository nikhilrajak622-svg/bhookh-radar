import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/spot_model.dart';
import 'spot_repository.dart';

class SupabaseSpotRepository implements SpotRepository {
  SupabaseSpotRepository({SupabaseClient? client})
      : _db = client ?? Supabase.instance.client;

  final SupabaseClient _db;
  RealtimeChannel? _channel;

  Future<void> ensureSignedIn() async {
    if (_db.auth.currentSession != null) return;
    final AuthResponse res = await _db.auth.signInAnonymously();
    if (res.user == null) {
      throw Exception('Anonymous login ne user nahi diya');
    }
  }

  @override
  Future<List<SpotModel>> fetchSpots() async {
    try {
      final dynamic rows = await _db
          .from('spots')
          .select()
          .order('created_at', ascending: false)
          .limit(500);
      return (rows as List).map((dynamic e) {
        final Map<String, dynamic> m = Map<String, dynamic>.from(e as Map);
        return SpotModel.fromMap(id: m['id'].toString(), data: m);
      }).toList();
    } catch (e) {
      debugPrint('FETCH SPOTS ERROR: $e');
      rethrow;
    }
  }

  @override
  Future<void> createSpot({
    required SpotModel spot,
    required DateTime createdAtUtc,
    required String userHash,
  }) async {
    try {
      await ensureSignedIn();
      await _db.rpc('create_spot', params: <String, dynamic>{
        'p_name': spot.name,
        'p_category': spot.category.toFirestoreValue(),
        'p_lat': spot.latitude,
        'p_lng': spot.longitude,
        'p_status': spot.currentStatus.toFirestoreValue(),
        'p_alert': spot.activeAlert.toFirestoreValue(),
      });
    } catch (e) {
      debugPrint('CREATE SPOT ERROR: $e');
      rethrow;
    }
  }

  @override
  Future<void> updateSpotStatus({
    required SpotModel updatedSpot,
    required DateTime votedAtUtc,
    required String userHash,
  }) async {
    try {
      await ensureSignedIn();
      final DateTime expiry =
          updatedSpot.expiresAt ?? votedAtUtc.add(const Duration(hours: 2));
      await _db.rpc('update_spot_status', params: <String, dynamic>{
        'p_spot_id': updatedSpot.id,
        'p_status': updatedSpot.currentStatus.toFirestoreValue(),
        'p_confidence': updatedSpot.confidenceScore,
        'p_alert': updatedSpot.activeAlert.toFirestoreValue(),
        'p_expires_at': expiry.toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('UPDATE STATUS ERROR: $e');
      rethrow;
    }
  }

  /// Kisi bhi phone par spot badalne par onChange chalta hai.
  void listenForChanges(void Function() onChange) {
    _channel?.unsubscribe();
    _channel = _db
        .channel('spots-changes')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'spots',
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  Future<void> stopListening() async {
    await _channel?.unsubscribe();
    _channel = null;
  }
}
