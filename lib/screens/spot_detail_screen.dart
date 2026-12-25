import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/security/privacy_guard.dart';
import '../models/spot_model.dart';
import '../services/location_service.dart';

class SpotDetailScreen extends StatefulWidget {
  final SpotModel spot;
  final DateTime? lastVoteAtForThisSpot;

  /// Server ka jawab: null = sab theek, warna error ka message.
  final Future<String?> Function(SpotModel updatedSpot, DateTime votedAt)?
      onSpotUpdated;

  const SpotDetailScreen({
    super.key,
    required this.spot,
    this.lastVoteAtForThisSpot,
    this.onSpotUpdated,
  });

  @override
  State<SpotDetailScreen> createState() => _SpotDetailScreenState();
}

class _SpotDetailScreenState extends State<SpotDetailScreen> {
  final LocationService _locationService = LocationService();

  late SpotModel _spot;
  late SpotAlert _selectedAlert;
  DateTime? _lastVoteAt;
  bool _isSubmitting = false;
  String? _feedbackMessage;
  bool _isFeedbackError = false;

  @override
  void initState() {
    super.initState();
    _spot = widget.spot;
    _selectedAlert = widget.spot.activeAlert;
    _lastVoteAt = widget.lastVoteAtForThisSpot;
  }

  @override
  void didUpdateWidget(covariant SpotDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isSubmitting) return;

    final bool spotChanged = widget.spot.id != oldWidget.spot.id ||
        widget.spot.currentStatus != oldWidget.spot.currentStatus ||
        widget.spot.confidenceScore != oldWidget.spot.confidenceScore ||
        widget.spot.activeAlert != oldWidget.spot.activeAlert ||
        widget.spot.lastVerifiedAt != oldWidget.spot.lastVerifiedAt ||
        widget.spot.expiresAt != oldWidget.spot.expiresAt ||
        widget.spot.distanceMeters != oldWidget.spot.distanceMeters;

    final bool voteTimeChanged =
        widget.lastVoteAtForThisSpot != oldWidget.lastVoteAtForThisSpot;

    if (!spotChanged && !voteTimeChanged) return;

    if (!mounted) return;
    setState(() {
      _spot = widget.spot;
      if (widget.spot.activeAlert != oldWidget.spot.activeAlert) {
        _selectedAlert = widget.spot.activeAlert;
      }
      _lastVoteAt = widget.lastVoteAtForThisSpot;
    });
  }

  Future<void> _submitStatusUpdate(SpotStatus newStatus) async {
    if (_isSubmitting) return;

    // 1. Check 15-minute cooldown first
    final ActionLimitResult cooldownCheck =
        PrivacyGuard.canSubmitVerification(lastVoteAtForSpot: _lastVoteAt);
    if (!cooldownCheck.allowed) {
      if (!mounted) return;
      setState(() {
        _feedbackMessage = cooldownCheck.message;
        _isFeedbackError = true;
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _isSubmitting = true;
      _feedbackMessage = null;
      _isFeedbackError = false;
    });

    // 2. Verify user is within 200m of the spot
    final GeofenceCheckResult geoResult =
        await _locationService.verifyUserNearSpot(
      spotLat: _spot.latitude,
      spotLng: _spot.longitude,
      maxRadiusMeters: AppConstants.maxVerificationRadiusMeters,
    );

    if (!mounted) return;

    final bool hasValidDistance = !geoResult.distanceMeters.isNaN &&
        !geoResult.distanceMeters.isInfinite &&
        geoResult.distanceMeters >= 0;
    final bool outsideRadius = hasValidDistance &&
        geoResult.distanceMeters > AppConstants.maxVerificationRadiusMeters;

    if (!geoResult.isAllowed || outsideRadius) {
      setState(() {
        _isSubmitting = false;
        _feedbackMessage = outsideRadius
            ? 'Aap spot se ${geoResult.distanceMeters.round()}m door hain. ${AppConstants.maxVerificationRadiusMeters.round()}m ke andar aakar update karein.'
            : geoResult.message;
        _isFeedbackError = true;
      });
      return;
    }

    // 3. Compute updated confidence score & expiry in UTC
    final bool isSameStatusAndNotExpired =
        !_spot.isExpired && _spot.currentStatus == newStatus;
    final int currentConfidence =
        _spot.confidenceScore < 0 ? 0 : _spot.confidenceScore;
    final int nextConfidence =
        isSameStatusAndNotExpired ? currentConfidence + 1 : 1;

    final DateTime nowUtc = DateTime.now().toUtc();
    final DateTime nextExpiryUtc = newStatus == SpotStatus.closed
        ? nowUtc.add(const Duration(hours: 4))
        : nowUtc.add(
            const Duration(hours: AppConstants.spotStatusExpiryHours),
          );

    final double? nextDistance =
        hasValidDistance ? geoResult.distanceMeters : _spot.distanceMeters;

    final SpotModel updated = _spot.copyWith(
      currentStatus: newStatus,
      confidenceScore: nextConfidence,
      activeAlert: _selectedAlert,
      lastVerifiedAt: nowUtc,
      expiresAt: nextExpiryUtc,
      distanceMeters: nextDistance,
    );

    // Turant screen par dikhao, par server ka jawab aane tak buttons band rakho
    setState(() {
      _spot = updated;
    });

    String? serverError;
    try {
      serverError = await widget.onSpotUpdated?.call(updated, nowUtc);
    } catch (_) {
      serverError = 'Server se sync nahi hua. Dobara try karo.';
    }
    if (!mounted) return;

    setState(() {
      _isSubmitting = false;
      if (serverError == null) {
        _lastVoteAt = nowUtc;
        _feedbackMessage = hasValidDistance
            ? 'Status "${newStatus.label}" update ho gaya (${geoResult.distanceMeters.round()}m se verified).'
            : 'Status "${newStatus.label}" update ho gaya.';
        _isFeedbackError = false;
      } else {
        _feedbackMessage = serverError;
        _isFeedbackError = true;
      }
    });

    // Server wali asli state se screen ko milao (galat vote ho to wapas purani dikhe)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isSubmitting) return;
      setState(() => _spot = widget.spot);
    });
  }

  String _formatDistanceText() {
    final double? d = _spot.distanceMeters;
    if (d == null || d.isNaN || d.isInfinite || d < 0) {
      return 'Distance unknown';
    }
    if (d < 1000) {
      return '${d.round()} m door';
    }
    return '${(d / 1000).toStringAsFixed(1)} km door';
  }

  String _formatExpiryText() {
    final DateTime? exp = _spot.expiresAt;
    if (exp == null) return 'Expiry set nahi hai';
    final Duration remaining = exp.toUtc().difference(DateTime.now().toUtc());
    if (remaining.isNegative || remaining.inMinutes <= 0) {
      return 'Status expire ho chuka hai — naya check zaroori';
    }
    final int hrs = remaining.inHours;
    final int mins = remaining.inMinutes.remainder(60);
    if (hrs > 0) {
      return 'Agle ${hrs}h ${mins}m tak valid';
    }
    return 'Agle ${mins}m tak valid';
  }

  @override
  Widget build(BuildContext context) {
    final SpotStatus effective = _spot.effectiveStatus;
    final String? alertBadge = _spot.activeAlert.badgeLabel;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _spot.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Status Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        CircleAvatar(
                          radius: 10,
                          backgroundColor: _spot.statusColor,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            effective.label,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Chip(
                          label: Text('Confidence: ${_spot.confidenceScore}'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text('Category: ${_spot.category.label}'),
                    const SizedBox(height: 4),
                    Text('Location: ${_formatDistanceText()}'),
                    const SizedBox(height: 4),
                    Text(_formatExpiryText()),
                    if (alertBadge != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Chip(
                        avatar:
                            const Icon(Icons.warning_amber_rounded, size: 18),
                        label: Text(alertBadge),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Alert Tag Selector
            Text(
              'Crowd / Police Alert (Optional)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: SpotAlert.values.map((SpotAlert alert) {
                final String chipLabel = switch (alert) {
                  SpotAlert.none => 'No Alert',
                  SpotAlert.policeRound => 'Police Round',
                  SpotAlert.heavyRush => 'Heavy Rush',
                };
                return ChoiceChip(
                  label: Text(chipLabel),
                  selected: _selectedAlert == alert,
                  onSelected: _isSubmitting
                      ? null
                      : (bool selected) {
                          if (!selected || !mounted) return;
                          setState(() => _selectedAlert = alert);
                        },
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Live Status Update Buttons (200m Geofenced)
            Text(
              'Live Status Update (${AppConstants.maxVerificationRadiusMeters.round()}m ke andar hone par)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (_isSubmitting) ...<Widget>[
              const Center(child: CircularProgressIndicator()),
              const SizedBox(height: 12),
            ],
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _isSubmitting
                        ? null
                        : () => _submitStatusUpdate(SpotStatus.open),
                    icon: const Icon(Icons.check_circle),
                    label: const Text('Khula Hai'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _isSubmitting
                        ? null
                        : () => _submitStatusUpdate(SpotStatus.closingSoon),
                    icon: const Icon(Icons.schedule),
                    label: const Text('Jald Band'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isSubmitting
                    ? null
                    : () => _submitStatusUpdate(SpotStatus.closed),
                icon: const Icon(Icons.cancel),
                label: const Text('Band Hai Mark Karein'),
              ),
            ),

            if (_feedbackMessage != null) ...<Widget>[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: _isFeedbackError
                      ? Colors.red.withValues(alpha: 0.12)
                      : Colors.green.withValues(alpha: 0.12),
                ),
                child: Text(
                  _feedbackMessage!,
                  style: TextStyle(
                    color:
                        _isFeedbackError ? Colors.red[800] : Colors.green[800],
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
