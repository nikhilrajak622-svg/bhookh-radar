import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/net_guard.dart';

/// Guest (anonymous) aur Google login, aur profile ke stats.
class SupabaseAuthService extends ChangeNotifier {
  SupabaseAuthService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client {
    _sub = _client.auth.onAuthStateChange.listen((AuthState _) {
      notifyListeners();
    });
  }

  final SupabaseClient _client;
  StreamSubscription<AuthState>? _sub;

  User? get user => _client.auth.currentUser;

  /// Bina Google login wala user (guest).
  bool get isGuest {
    final User? u = user;
    return u == null || u.isAnonymous;
  }

  String? get email => user?.email;

  String? get fullName {
    final Map<String, dynamic>? meta = user?.userMetadata;
    final Object? raw = meta?['full_name'] ?? meta?['name'];
    final String? text = raw?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  /// Google se wapas isi page par aane ka address.
  String? _redirectUrl() {
    if (!kIsWeb) return null;
    final Uri base = Uri.base;
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: base.path.isEmpty ? '/' : base.path,
    ).toString();
  }

  /// Guest ko Google se jodta hai (user id aur spots wahi rehte hain).
  /// Agar ye Google account pehle se kisi aur user se juda hai, to us account mein sign in hota hai.
  /// Return: null = sab theek (page Google par chala jaata hai), warna error ka text.
  Future<String?> signInWithGoogle() async {
    final String? redirect = _redirectUrl();
    try {
      if (isGuest && user != null) {
        await _client.auth.linkIdentity(
          OAuthProvider.google,
          redirectTo: redirect,
        );
      } else {
        await _client.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: redirect,
        );
      }
      return null;
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('already')) {
        try {
          await _client.auth.signInWithOAuth(
            OAuthProvider.google,
            redirectTo: redirect,
          );
          return null;
        } catch (e2) {
          return e2.toString();
        }
      }
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  /// Sign out ke baad turant naya guest user ban jaata hai.
  Future<void> signOut() async {
    await _client.auth.signOut();
    try {
      await _client.auth.signInAnonymously();
    } catch (e) {
      debugPrint('GUEST LOGIN ERROR: $e');
    }
  }

  /// Profile ke aankde. Na mile to null.
  Future<Map<String, int>?> fetchStats() async {
    try {
      final dynamic res = await withTimeout(_client.rpc('my_stats'));
      if (res is! Map) return null;
      int toInt(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);
      return <String, int>{
        'spots_added': toInt(res['spots_added']),
        'reports_sent': toInt(res['reports_sent']),
        'updates_made': toInt(res['updates_made']),
      };
    } catch (e) {
      debugPrint('STATS ERROR: $e');
      return null;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
