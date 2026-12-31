import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/net_guard.dart';
import '../models/spot_model.dart';
import '../models/spot_report.dart';
import 'spot_repository.dart';

class SupabaseSpotRepository implements SpotRepository {
  SupabaseSpotRepository({SupabaseClient? client})
      : _db = client ?? Supabase.instance.client;

  final SupabaseClient _db;
  RealtimeChannel? _channel;

  static const int _pageSize = 100;
  static const int _maxPages = 5;

  /// spotId -> jis user ne banaya (server ke created_by se)
  final Map<String, String?> _ownerBySpotId = <String, String?>{};

  String? get currentUserId => _db.auth.currentUser?.id;

  Future<void> ensureSignedIn() async {
    if (_db.auth.currentSession != null) return;
    final AuthResponse res = await withTimeout(_db.auth.signInAnonymously());
    if (res.user == null) {
      throw Exception('Anonymous login did not return a user');
    }
  }

  @override
  bool isOwner(String spotId) {
    final String? owner = _ownerBySpotId[spotId];
    final String? me = currentUserId;
    return owner != null && me != null && owner == me;
  }

  /// Spots 100-100 ke pages mein aate hain (max 5 page), ek saath sab nahi.
  @override
  Future<List<SpotModel>> fetchSpots() async {
    try {
      final String nowIso = DateTime.now().toUtc().toIso8601String();
      final Map<String, SpotModel> byId = <String, SpotModel>{};
      final Map<String, String?> owners = <String, String?>{};

      for (int page = 0; page < _maxPages; page++) {
        final int from = page * _pageSize;
        final dynamic rows = await withTimeout(
          _db
              .from('spots')
              .select()
              .gt('expires_at', nowIso)
              .order('created_at', ascending: false)
              .order('id', ascending: true)
              .range(from, from + _pageSize - 1),
        );
        final List<dynamic> list = rows as List<dynamic>;
        for (final dynamic e in list) {
          final Map<String, dynamic> m = Map<String, dynamic>.from(e as Map);
          final String id = m['id'].toString();
          owners[id] = m['created_by']?.toString();

          // Heavy rush jaise alert 30 minute baad khud hat jaate hain
          final DateTime? alertUntil =
              DateTime.tryParse(m['alert_until']?.toString() ?? '');
          if (alertUntil != null &&
              alertUntil.isBefore(DateTime.now().toUtc())) {
            m['active_alert'] = 'none';
          }
          byId[id] = SpotModel.fromMap(id: id, data: m);
        }
        if (list.length < _pageSize) break;
      }

      _ownerBySpotId
        ..clear()
        ..addAll(owners);
      return byId.values.toList();
    } catch (e) {
      debugPrint('FETCH SPOTS ERROR: $e');
      rethrow;
    }
  }

  bool _isRetryable(Object e) =>
      e is TimeoutException || e.toString().contains('ClientException');

  /// Spot banana. Timeout par ek baar dobara koshish hoti hai, wahi request-id ke saath,
  /// to pehli baar ban chuka ho tab bhi duplicate nahi banta (server request-id pehchanta hai).
  @override
  Future<void> createSpot({
    required SpotModel spot,
    required DateTime createdAtUtc,
    required String userHash,
  }) async {
    final String requestId = newRequestId();
    Future<void> attempt() async {
      await withTimeout(
        _db.rpc('create_spot', params: <String, dynamic>{
          'p_name': spot.name,
          'p_category': spot.category.toFirestoreValue(),
          'p_lat': spot.latitude,
          'p_lng': spot.longitude,
          'p_status': spot.currentStatus.toFirestoreValue(),
          'p_alert': spot.activeAlert.toFirestoreValue(),
          'p_description': spot.description,
          'p_request_id': requestId,
        }),
      );
    }

    try {
      await ensureSignedIn();
      try {
        await attempt();
      } catch (e) {
        if (!_isRetryable(e)) rethrow;
        await attempt();
      }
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
          updatedSpot.expiresAt ?? votedAtUtc.add(const Duration(hours: 12));
      await withTimeout(
        _db.rpc('update_spot_status', params: <String, dynamic>{
          'p_spot_id': updatedSpot.id,
          'p_status': updatedSpot.currentStatus.toFirestoreValue(),
          'p_confidence': updatedSpot.confidenceScore,
          'p_alert': updatedSpot.activeAlert.toFirestoreValue(),
          'p_expires_at': expiry.toUtc().toIso8601String(),
        }),
      );
    } catch (e) {
      debugPrint('UPDATE STATUS ERROR: $e');
      rethrow;
    }
  }

  @override
  Future<void> deleteSpot({required String spotId}) async {
    try {
      await ensureSignedIn();
      await withTimeout(
        _db.rpc('delete_spot', params: <String, dynamic>{
          'p_spot_id': spotId,
        }),
      );
    } catch (e) {
      debugPrint('DELETE SPOT ERROR: $e');
      rethrow;
    }
  }

  @override
  Future<void> reportSpot({
    required String spotId,
    required SpotReportKind kind,
    required double lat,
    required double lng,
  }) async {
    try {
      await ensureSignedIn();
      await withTimeout(
        _db.rpc('report_spot', params: <String, dynamic>{
          'p_spot_id': spotId,
          'p_kind': kind.wireValue,
          'p_lat': lat,
          'p_lng': lng,
        }),
      );
    } catch (e) {
      debugPrint('REPORT SPOT ERROR: $e');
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
