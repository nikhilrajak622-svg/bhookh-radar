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
import '../ui/glass.dart';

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

  Widget _heading(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    );
  }

  Widget _alertChips(LangController lang) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: SpotAlert.values.map((SpotAlert alert) {
        return GlassChip(
          label: lang.alertChip(alert),
          selected: _selectedAlert == alert,
          onTap: _isSubmitting
              ? null
              : () {
                  if (!mounted) return;
                  setState(() => _selectedAlert = alert);
                },
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final LangController lang = LangScope.of(context);
    final SpotStatus effective = _spot.effectiveStatus;
    final String? alertBadge = lang.alertBadge(_spot.activeAlert);
    final String radius = '${AppConstants.maxVerificationRadiusMeters.round()}';

    return GlassPage(
      title: _spot.name,
      children: <Widget>[
        // Status card
        Glass(
          radius: 26,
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
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  GlassPill(
                    radius: 14,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      lang.t('det.confidence', <String, String>{
                        'n': '${_spot.confidenceScore}',
                      }),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                lang.t('det.category', <String, String>{
                  'v': lang.categoryLabel(_spot.category),
                }),
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 4),
              Text(
                lang.t('det.location', <String, String>{
                  'v': _formatDistanceText(lang),
                }),
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  CircleAvatar(radius: 5, backgroundColor: spotColor(_spot)),
                  const SizedBox(width: 6),
                  Text(
                    lang.t('det.verified', <String, String>{
                      't': _formatVerified(lang),
                    }),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _formatExpiryText(lang),
                style: const TextStyle(color: Colors.white70),
              ),
              if (alertBadge != null) ...<Widget>[
                const SizedBox(height: 12),
                GlassPill(
                  radius: 16,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.warning_amber_rounded, size: 18),
                      const SizedBox(width: 6),
                      Text(alertBadge),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        // Owner ka likha business ka text
        if (_spot.description.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          Glass(
            radius: 26,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _heading(lang.t('det.about')),
                Text(
                  _spot.description,
                  style: const TextStyle(height: 1.4),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),

        if (!widget.isOwner)
          Glass(
            radius: 26,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _heading(lang.t('det.reportTitle', <String, String>{
                  'm': radius,
                })),
                if (_isSubmitting) ...<Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: const LinearProgressIndicator(
                      minHeight: 3,
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: <Widget>[
                    Expanded(
                      child: GlassButton(
                        label: lang.t('rep.open'),
                        dense: true,
                        selected: true,
                        onPressed: _isSubmitting
                            ? null
                            : () => _submitReport(SpotReportKind.open),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GlassButton(
                        label: lang.t('rep.closed'),
                        dense: true,
                        onPressed: _isSubmitting
                            ? null
                            : () => _submitReport(SpotReportKind.closed),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GlassButton(
                        label: lang.t('rep.crowded'),
                        dense: true,
                        onPressed: _isSubmitting
                            ? null
                            : () => _submitReport(SpotReportKind.crowded),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  lang.t('det.ownerOnly'),
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
          )
        else
          Glass(
            radius: 26,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _heading(lang.t('det.alertTitle')),
                _alertChips(lang),
                const SizedBox(height: 22),
                _heading(lang.t('det.liveTitle', <String, String>{
                  'm': radius,
                })),
                if (_isSubmitting) ...<Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: const LinearProgressIndicator(
                      minHeight: 3,
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: <Widget>[
                    Expanded(
                      child: GlassButton(
                        label: lang.t('det.btnOpen'),
                        selected: true,
                        onPressed: _isSubmitting
                            ? null
                            : () => _submitStatusUpdate(SpotStatus.open),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GlassButton(
                        label: lang.t('det.btnClosingSoon'),
                        onPressed: _isSubmitting
                            ? null
                            : () => _submitStatusUpdate(SpotStatus.closingSoon),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: GlassButton(
                    label: lang.t('det.btnClosed'),
                    icon: Icons.cancel,
                    onPressed: _isSubmitting
                        ? null
                        : () => _submitStatusUpdate(SpotStatus.closed),
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: GlassButton(
                    label: lang.t('det.btnDelete'),
                    icon: Icons.delete_outline,
                    destructive: true,
                    onPressed: _isSubmitting ? null : _confirmAndDelete,
                  ),
                ),
              ],
            ),
          ),

        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: _feedbackMessage == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: (_isFeedbackError ? Colors.red : Colors.green)
                          .withValues(alpha: 0.22),
                      border: Border.all(
                        color: _isFeedbackError
                            ? const Color(0xFFFFB4AB)
                            : const Color(0xFFA5D6A7),
                      ),
                    ),
                    child: Text(
                      _feedbackMessage!,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
