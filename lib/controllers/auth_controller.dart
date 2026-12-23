import 'package:flutter/foundation.dart';

import '../models/auth_user.dart';
import '../repositories/auth_repository.dart';

class AuthController extends ChangeNotifier {
  AuthController({required AuthRepository repository})
      : _repository = repository;

  final AuthRepository _repository;

  AuthUser? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;

  AuthUser? get currentUser => _currentUser;
  String? get currentUserId => _currentUser?.uid;
  bool get isGuest => _currentUser?.isGuest ?? true;
  bool get isAuthenticated => _currentUser != null && !_currentUser!.isGuest;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> initialize() async {
    _setLoading(true);
    _errorMessage = null;
    try {
      _currentUser = await _repository.loadOrCreateUser();
    } catch (e) {
      _errorMessage = 'User session initialize nahi ho paaya.';
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> signInWithEmail({
    required String email,
    required String displayName,
  }) async {
    if (!email.contains('@') || !email.contains('.')) {
      _errorMessage = 'Valid email address daalein.';
      notifyListeners();
      return false;
    }

    _setLoading(true);
    _errorMessage = null;
    try {
      _currentUser = await _repository.signInWithEmail(
        email: email,
        displayName: displayName,
        existingGuestUid:
            _currentUser?.isGuest == true ? _currentUser?.uid : null,
      );
      return true;
    } catch (e) {
      _errorMessage = 'Sign in mein problem aayi.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> signOut() async {
    _setLoading(true);
    _errorMessage = null;
    try {
      _currentUser = await _repository.signOutToGuest(
        previousUid: _currentUser?.uid,
      );
    } catch (e) {
      _errorMessage = 'Sign out mein problem aayi.';
    } finally {
      _setLoading(false);
    }
  }

  Future<void> updateName(String newName) async {
    final user = _currentUser;
    if (user == null || newName.trim().isEmpty) return;

    _setLoading(true);
    _errorMessage = null;
    try {
      _currentUser = await _repository.updateDisplayName(user, newName);
    } catch (e) {
      _errorMessage = 'Naam update nahi ho paaya.';
    } finally {
      _setLoading(false);
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
