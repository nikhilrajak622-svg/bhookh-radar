import '../models/auth_user.dart';
import '../services/local_json_store.dart';

abstract class AuthRepository {
  Future<AuthUser> loadOrCreateUser();

  Future<AuthUser> signInWithEmail({
    required String email,
    required String displayName,
    String? existingGuestUid,
  });

  Future<AuthUser> signOutToGuest({
    String? previousUid,
  });

  Future<AuthUser> updateDisplayName(
    AuthUser user,
    String newName,
  );
}

class LocalAuthRepository implements AuthRepository {
  LocalAuthRepository({LocalJsonStore? store})
      : _store = store ?? LocalJsonStore.forNamespace('auth_user');

  final LocalJsonStore _store;

  @override
  Future<AuthUser> loadOrCreateUser() async {
    final JsonMap saved = await _store.readMap();
    final String? savedUid = saved['uid'] as String?;
    if (savedUid != null && savedUid.trim().isNotEmpty) {
      return AuthUser.fromJson(saved);
    }

    final AuthUser guest = AuthUser(
      uid: 'guest_${DateTime.now().toUtc().millisecondsSinceEpoch}',
      displayName: 'Radar Explorer',
      isGuest: true,
    );
    await _store.writeMap(guest.toJson());
    return guest;
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String displayName,
    String? existingGuestUid,
  }) async {
    final String cleanEmail = email.trim().toLowerCase();
    final String cleanName = displayName.trim().isNotEmpty
        ? displayName.trim()
        : cleanEmail.split('@').first;
    final String uid = (existingGuestUid != null && existingGuestUid.isNotEmpty)
        ? existingGuestUid
        : 'user_${cleanEmail.hashCode.abs()}';

    final AuthUser signedInUser = AuthUser(
      uid: uid,
      displayName: cleanName,
      isGuest: false,
      email: cleanEmail,
    );
    await _store.writeMap(signedInUser.toJson());
    return signedInUser;
  }

  @override
  Future<AuthUser> signOutToGuest({
    String? previousUid,
  }) async {
    final String uid = (previousUid != null && previousUid.startsWith('guest_'))
        ? previousUid
        : 'guest_${DateTime.now().toUtc().millisecondsSinceEpoch}';

    final AuthUser guestUser = AuthUser(
      uid: uid,
      displayName: 'Radar Explorer',
      isGuest: true,
      email: null,
    );
    await _store.writeMap(guestUser.toJson());
    return guestUser;
  }

  @override
  Future<AuthUser> updateDisplayName(
    AuthUser user,
    String newName,
  ) async {
    final AuthUser updated = user.copyWith(displayName: newName.trim());
    await _store.writeMap(updated.toJson());
    return updated;
  }
}
