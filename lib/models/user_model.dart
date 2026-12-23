class AuthUser {
  const AuthUser({
    required this.uid,
    required this.displayName,
    required this.isGuest,
    this.email,
  });

  final String uid;
  final String displayName;
  final bool isGuest;
  final String? email;

  AuthUser copyWith({
    String? uid,
    String? displayName,
    bool? isGuest,
    String? email,
  }) {
    return AuthUser(
      uid: uid ?? this.uid,
      displayName: displayName ?? this.displayName,
      isGuest: isGuest ?? this.isGuest,
      email: email ?? this.email,
    );
  }
}
