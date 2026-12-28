import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../core/constants/app_constants.dart';
import '../core/i18n/lang_controller.dart';
import '../core/security/privacy_guard.dart';
import '../core/spot_visuals.dart';
import '../core/utils/distance_calculator.dart';
import '../models/spot_model.dart';
import '../models/spot_report.dart';
import '../services/location_service.dart';

class SpotDetailScreen extends StatefulWidget {
  final SpotModel spot;
  final DateTime? lastVoteAtForThisSpot;

  /// Sirf spot banane wala status badal ya delete kar sakta hai.
  final bool isOwner;

  /// Server ka jawab: null = sab theek, warna error ka message.
  final Future<String?> Function(SpotModel updatedSpot, DateTime votedAt)?
      onSpotUpdated;

  /// Delete ka jawab: null = ho gaya, warna error ka message.
  final Future<String?> Function()? onDelete;

  /// Quick report ka jawab: null = bhej diya, warna error ka message.
  final Future<String?> Function(SpotReportKind kind, double lat, double lng)?
      onReport;

  const SpotDetailScreen({
    super.key,
    required this.spot,
    this.lastVoteAtForThisSpot,
    this.isOwner = false,
    this.onSpotUpdated,
    this.onDelete,
    this.onReport,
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
    if (_isSubmitting || !widget.isOwner) return;
    final LangController lang = LangScope.read(context);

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
            ? lang.t('det.farAway', <String, String>{
                'd': '${geoResult.distanceMeters.round()}',
                'm': '${AppConstants.maxVerificationRadiusMeters.round()}',
              })
            : geoResult.message;
        _isFeedbackError = true;
      });
      return;
    }

    // 3. Confidence badhao; expiry waisi hi rehti hai (spot ki 1 ghante ki zindagi)
    final bool isSameStatusAndNotExpired =
        !_spot.isExpired && _spot.currentStatus == newStatus;
    final int currentConfidence =
        _spot.confidenceScore < 0 ? 0 : _spot.confidenceScore;
    final int nextConfidence =
        isSameStatusAndNotExpired ? currentConfidence + 1 : 1;

    final DateTime nowUtc = DateTime.now().toUtc();
    final double? nextDistance =
        hasValidDistance ? geoResult.distanceMeters : _spot.distanceMeters;

    final SpotModel updated = _spot.copyWith(
      currentStatus: newStatus,
      confidenceScore: nextConfidence,
      activeAlert: _selectedAlert,
      lastVerifiedAt: nowUtc,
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
      serverError = lang.t('err.sync');
    }
    if (!mounted) return;

    setState(() {
      _isSubmitting = false;
      if (serverError == null) {
        _lastVoteAt = nowUtc;
        final String statusName = lang.statusLabel(newStatus);
        _feedbackMessage = hasValidDistance
            ? lang.t('det.updatedVerified', <String, String>{
                's': statusName,
                'd': '${geoResult.distanceMeters.round()}',
              })
            : lang.t('det.updated', <String, String>{'s': statusName});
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

  String _formatVerified(LangController lang) {
    final DateTime? v = _spot.lastVerifiedAt;
    if (v == null) return lang.t('time.unverified');
    final Duration diff = DateTime.now().difference(v.toLocal());
    if (diff.isNegative || diff.inMinutes < 1) return lang.t('time.justNow');
    if (diff.inMinutes < 60) {
      return lang.t('time.minAgo', <String, String>{'n': '${diff.inMinutes}'});
    }
    return lang.t('time.hourAgo', <String, String>{'n': '${diff.inHours}'});
  }

  Future<void> _submitReport(SpotReportKind kind) async {
    if (_isSubmitting || widget.isOwner) return;
    final LangController lang = LangScope.read(context);

    setState(() {
      _isSubmitting = true;
      _feedbackMessage = null;
      _isFeedbackError = false;
    });

    final LocationResult loc = await _locationService.getCurrentLocation();
    if (!mounted) return;

    final Position? pos = loc.position;
    if (!loc.isSuccess || pos == null) {
      setState(() {
        _isSubmitting = false;
        _feedbackMessage = loc.message ?? lang.t('add.gpsError');
        _isFeedbackError = true;
      });
      return;
    }

    final double meters = DistanceCalculator.calculateMeters(
      startLat: pos.latitude,
      startLng: pos.longitude,
      endLat: _spot.latitude,
      endLng: _spot.longitude,
    );
    if (meters.isNaN || meters.isInfinite) {
      setState(() {
        _isSubmitting = false;
        _feedbackMessage = lang.t('add.gpsError');
        _isFeedbackError = true;
      });
      return;
    }
    if (meters > AppConstants.maxVerificationRadiusMeters) {
      setState(() {
        _isSubmitting = false;
        _feedbackMessage = lang.t('det.farAway', <String, String>{
          'd': '${meters.round()}',
          'm': '${AppConstants.maxVerificationRadiusMeters.round()}',
        });
        _isFeedbackError = true;
      });
      return;
    }

    String? error;
    try {
      error = await widget.onReport?.call(kind, pos.latitude, pos.longitude);
    } catch (_) {
      error = lang.t('err.sync');
    }
    if (!mounted) return;

    setState(() {
      _isSubmitting = false;
      if (error == null) {
        _feedbackMessage = lang.t('det.reportThanks');
        _isFeedbackError = false;
      } else {
        _feedbackMessage = error;
        _isFeedbackError = true;
      }
    });

    // Server ki naya state screen par laao
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isSubmitting) return;
      setState(() => _spot = widget.spot);
    });
  }

  Future<void> _confirmAndDelete() async {
    if (_isSubmitting || !widget.isOwner) return;
    final LangController lang = LangScope.read(context);

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(lang.t('del.title')),
        content: Text(lang.t('del.body')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(lang.t('del.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(lang.t('del.confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isSubmitting = true;
      _feedbackMessage = null;
      _isFeedbackError = false;
    });

    String? error;
    try {
      error = await widget.onDelete?.call();
    } catch (_) {
      error = lang.t('err.sync');
    }
    if (!mounted) return;

    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _isSubmitting = false;
      _feedbackMessage = error;
      _isFeedbackError = true;
    });
  }

  String _formatDistanceText(LangController lang) {
    final double? d = _spot.distanceMeters;
    if (d == null || d.isNaN || d.isInfinite || d < 0) {
      return lang.t('dist.unknown');
    }
    if (d < 1000) {
      return lang.t('dist.m', <String, String>{'n': '${d.round()}'});
    }
    return lang.t(
      'dist.km',
      <String, String>{'n': (d / 1000).toStringAsFixed(1)},
    );
  }

  String _formatExpiryText(LangController lang) {
    final DateTime? exp = _spot.expiresAt;
    if (exp == null) return lang.t('det.expiryNone');
    final Duration remaining = exp.toUtc().difference(DateTime.now().toUtc());
    if (remaining.isNegative || remaining.inMinutes <= 0) {
      return lang.t('det.expired');
    }
    final int hrs = remaining.inHours;
    final int mins = remaining.inMinutes.remainder(60);
    final String span = hrs > 0 ? '${hrs}h ${mins}m' : '${mins}m';
    return lang.t('det.validFor', <String, String>{'t': span});
  }

  @override
  Widget build(BuildContext context) {
    final LangController lang = LangScope.of(context);
    final SpotStatus effective = _spot.effectiveStatus;
    final String? alertBadge = lang.alertBadge(_spot.activeAlert);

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
                          backgroundColor: spotColor(_spot),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            lang.statusLabel(effective),
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Chip(
                          label: Text(
                            lang.t('det.confidence', <String, String>{
                              'n': '${_spot.confidenceScore}',
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(lang.t('det.category', <String, String>{
                      'v': lang.categoryLabel(_spot.category),
                    })),
                    const SizedBox(height: 4),
                    Text(lang.t('det.location', <String, String>{
                      'v': _formatDistanceText(lang),
                    })),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        CircleAvatar(
                          radius: 5,
                          backgroundColor: spotColor(_spot),
                        ),
                        const SizedBox(width: 6),
                        Text(lang.t('det.verified', <String, String>{
                          't': _formatVerified(lang),
                        })),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(_formatExpiryText(lang)),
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

            if (!widget.isOwner) ...<Widget>[
              Text(
                lang.t('det.reportTitle', <String, String>{
                  'm': '${AppConstants.maxVerificationRadiusMeters.round()}',
                }),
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
                    child: FilledButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => _submitReport(SpotReportKind.open),
                      child: Text(lang.t('rep.open')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: _isSubmitting
                          ? null
                          : () => _submitReport(SpotReportKind.closed),
                      child: Text(lang.t('rep.closed')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: _isSubmitting
                          ? null
                          : () => _submitReport(SpotReportKind.crowded),
                      child: Text(lang.t('rep.crowded')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                lang.t('det.ownerOnly'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ] else ...<Widget>[
              // Alert Tag Selector
              Text(
                lang.t('det.alertTitle'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: SpotAlert.values.map((SpotAlert alert) {
                  return ChoiceChip(
                    label: Text(lang.alertChip(alert)),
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
                lang.t('det.liveTitle', <String, String>{
                  'm': '${AppConstants.maxVerificationRadiusMeters.round()}',
                }),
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
                      label: Text(lang.t('det.btnOpen')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _isSubmitting
                          ? null
                          : () => _submitStatusUpdate(SpotStatus.closingSoon),
                      icon: const Icon(Icons.schedule),
                      label: Text(lang.t('det.btnClosingSoon')),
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
                  label: Text(lang.t('det.btnClosed')),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: _isSubmitting ? null : _confirmAndDelete,
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(lang.t('det.btnDelete')),
                ),
              ),
            ],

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
