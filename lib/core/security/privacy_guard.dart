import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../constants/app_constants.dart';

class ActionLimitResult {
  final bool allowed;
  final String message;
  final Duration? remainingCooldown;

  const ActionLimitResult({
    required this.allowed,
    required this.message,
    this.remainingCooldown,
  });
}

class PrivacyGuard {
  PrivacyGuard._();

  /// Generates a non-reversible SHA-256 hash for user IDs with a static app salt.
  /// Note: For even stronger production security, move salt to environment/config.
  static String hashUserId(
    String rawUserId, {
    String salt = 'bhookh_radar_v1_salt',
  }) {
    final String trimmed = rawUserId.trim();
    if (trimmed.isEmpty) {
      return 'anonymous_unknown';
    }
    final List<int> bytes = utf8.encode('$salt::$trimmed');
    final Digest digest = sha256.convert(bytes);
    return 'usr_${digest.toString().substring(0, 16)}';
  }

  /// Cleans user input text (removes control characters, collapses whitespace, enforces length).
  static String sanitizeSpotName(String input, {int maxLength = 50}) {
    final String withoutControlChars = input.replaceAll(
      RegExp(r'[\x00-\x1F\x7F]'),
      '',
    );
    final String collapsedSpaces = withoutControlChars.trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );

    if (collapsedSpaces.length <= maxLength) {
      return collapsedSpaces;
    }
    return collapsedSpaces.substring(0, maxLength).trim();
  }

  /// Validates spot name before submission.
  static String? validateSpotName(String input) {
    final String cleaned = sanitizeSpotName(input);
    if (cleaned.length < 3) {
      return 'Spot ka naam kam se kam 3 characters ka hona chahiye.';
    }
    if (cleaned.length > 50) {
      return 'Spot ka naam 50 characters se zyada nahi ho sakta.';
    }
    return null;
  }

  /// Checks if a user can submit a status update for a spot based on last vote time.
  static ActionLimitResult canSubmitVerification({
    required DateTime? lastVoteAtForSpot,
    DateTime? now,
    int cooldownMinutes = AppConstants.voteCooldownMinutes,
  }) {
    if (lastVoteAtForSpot == null) {
      return const ActionLimitResult(
        allowed: true,
        message: 'Status update allow hai.',
      );
    }

    final DateTime currentTime = (now ?? DateTime.now()).toUtc();
    final DateTime lastVoteUtc = lastVoteAtForSpot.toUtc();
    final Duration elapsed = currentTime.difference(lastVoteUtc);
    final Duration cooldown = Duration(minutes: cooldownMinutes);

    if (elapsed >= cooldown) {
      return const ActionLimitResult(
        allowed: true,
        message: 'Status update allow hai.',
      );
    }

    final Duration remaining = cooldown - elapsed;
    final int minsLeft = remaining.inMinutes;
    final int secsLeft = remaining.inSeconds.remainder(60);

    return ActionLimitResult(
      allowed: false,
      remainingCooldown: remaining,
      message:
          'Is spot par agla update ${minsLeft}m ${secsLeft}s baad kar sakenge.',
    );
  }

  /// Checks if a user can add another new spot today (rolling 24-hour window).
  static ActionLimitResult canAddNewSpot({
    required List<DateTime> recentSpotCreationTimes,
    DateTime? now,
    int maxPerDay = AppConstants.maxNewSpotsPerDay,
  }) {
    final DateTime currentTime = (now ?? DateTime.now()).toUtc();
    final DateTime cutoff = currentTime.subtract(const Duration(hours: 24));

    int countLast24h = 0;
    for (final DateTime dt in recentSpotCreationTimes) {
      if (dt.toUtc().isAfter(cutoff)) {
        countLast24h++;
      }
    }

    if (countLast24h < maxPerDay) {
      return const ActionLimitResult(
        allowed: true,
        message: 'Naya spot add kiya ja sakta hai.',
      );
    }

    return ActionLimitResult(
      allowed: false,
      message:
          'Aap pichle 24 ghanton mein maximum $maxPerDay naye spots add kar chuke hain.',
    );
  }
}
