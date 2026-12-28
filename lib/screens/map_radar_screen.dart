import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' hide DistanceCalculator;
import 'package:url_launcher/url_launcher.dart';

import '../core/constants/app_constants.dart';
import '../core/i18n/lang_controller.dart';
import '../core/spot_visuals.dart';
import '../core/utils/distance_calculator.dart';
import '../models/spot_model.dart';
import '../services/location_service.dart';
import '../ui/glass.dart';
import '../ui/ui_tokens.dart';
import '../widgets/selected_spot_card.dart';
import '../widgets/spot_pin.dart';
import '../widgets/spot_tile.dart';

class MapRadarScreen extends StatefulWidget {
  final List<SpotModel>? initialSpots;
  final void Function(SpotModel spot)? onSpotSelected;
  final TileProvider? tileProvider;

  const MapRadarScreen({
    super.key,
    this.initialSpots,
    this.onSpotSelected,
    this.tileProvider,
  });

  @override
  State<MapRadarScreen> createState() => _MapRadarScreenState();
}

class _MapRadarScreenState extends State<MapRadarScreen> {
  final LocationService _locationService = LocationService();
  final MapController _mapController = MapController();

  // Default fallback coordinate (Dibrugarh) if GPS is unavailable initially
  static const LatLng _fallbackCenter = LatLng(27.4728, 94.9120);

  LatLng _currentCenter = _fallbackCenter;
  bool _hasUserFix = false;
  bool _isLoading = true;
  bool _locationFailed = false;
  String? _locationFailMessage;
  double _selectedRadiusKm = AppConstants.defaultRadarRadiusKm;
  bool _openNowOnly = false;
  bool _lateNightOnly = false;
  SpotModel? _activeSpot;
  List<SpotModel> _allSpots = <SpotModel>[];

  @override
  void initState() {
    super.initState();
    _allSpots = _computeSortedSpots(
      widget.initialSpots ?? const <SpotModel>[],
      _currentCenter,
    );
    _refreshLocationAndSpots();
  }

  @override
  void didUpdateWidget(covariant MapRadarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSpots != null) {
      _syncSpotsFromWidget(widget.initialSpots!);
    }
  }

  void _syncSpotsFromWidget(List<SpotModel> incomingSpots) {
    final List<SpotModel> sorted =
        _computeSortedSpots(incomingSpots, _currentCenter);

    SpotModel? updatedActive;
    if (_activeSpot != null) {
      for (final SpotModel s in sorted) {
        if (s.id == _activeSpot!.id) {
          updatedActive = s;
          break;
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _allSpots = sorted;
      _activeSpot = updatedActive;
    });
  }

  static List<SpotModel> _computeSortedSpots(
    List<SpotModel> source,
    LatLng center,
  ) {
    final List<SpotModel> updated = source.map((SpotModel spot) {
      final double meters = DistanceCalculator.calculateMeters(
        startLat: center.latitude,
        startLng: center.longitude,
        endLat: spot.latitude,
        endLng: spot.longitude,
      );
      return spot.copyWith(distanceMeters: meters);
    }).toList();

    updated.sort((SpotModel a, SpotModel b) {
      final double da = a.distanceMeters ?? double.infinity;
      final double db = b.distanceMeters ?? double.infinity;
      return da.compareTo(db);
    });

    return updated;
  }

  Future<void> _refreshLocationAndSpots() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _locationFailed = false;
      _locationFailMessage = null;
    });

    final LocationResult result = await _locationService.getCurrentLocation();
    if (!mounted) return;

    if (result.isSuccess && result.position != null) {
      final Position pos = result.position!;
      final LatLng userLatLng = LatLng(pos.latitude, pos.longitude);
      final List<SpotModel> sorted = _computeSortedSpots(_allSpots, userLatLng);
      setState(() {
        _currentCenter = userLatLng;
        _hasUserFix = true;
        _isLoading = false;
        _allSpots = sorted;
      });
      _safeMoveMap(userLatLng, 14.5);
    } else {
      final List<SpotModel> sorted =
          _computeSortedSpots(_allSpots, _currentCenter);
      setState(() {
        _hasUserFix = false;
        _isLoading = false;
        _locationFailed = true;
        _locationFailMessage = result.message;
        _allSpots = sorted;
      });
    }
  }

  void _safeMoveMap(LatLng target, double zoom) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _mapController.move(target, zoom);
      } catch (_) {
        // Ignore if MapController is not attached yet
      }
    });
  }

  void _selectSpot(SpotModel spot) {
    if (!mounted) return;
    setState(() => _activeSpot = spot);
    _safeMoveMap(LatLng(spot.latitude, spot.longitude), 15.5);
  }

  Future<void> _openRoute(SpotModel spot) async {
    final LangController lang = LangScope.read(context);
    final Uri uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${spot.latitude},${spot.longitude}',
    );
    bool opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.t('map.routeError'))),
      );
    }
  }

  List<SpotModel> get _nearbySpots {
    final double maxMeters = _selectedRadiusKm * 1000.0;
    return _allSpots.where((SpotModel spot) {
      final double d = spot.distanceMeters ?? 0.0;
      if (d > maxMeters) return false;
      if (_openNowOnly && !isOpenNowSpot(spot)) return false;
      if (_lateNightOnly &&
          !(isOpenNowSpot(spot) && isLateNightCategory(spot))) {
        return false;
      }
      return true;
    }).toList();
  }

  String _formatDistance(double? meters, LangController lang) {
    if (meters == null || meters.isNaN || meters.isInfinite) {
      return '-- m';
    }
    if (meters < 1000) {
      return lang.t('dist.shortM', <String, String>{'n': '${meters.round()}'});
    }
    return lang.t(
      'dist.shortKm',
      <String, String>{'n': (meters / 1000).toStringAsFixed(1)},
    );
  }

  String _formatLastVerified(DateTime? dt, LangController lang) {
    if (dt == null) return lang.t('time.unverified');
    final Duration diff = DateTime.now().difference(dt.toLocal());
    if (diff.isNegative || diff.inMinutes < 1) return lang.t('time.justNow');
    if (diff.inMinutes < 60) {
      return lang.t('time.minAgo', <String, String>{'n': '${diff.inMinutes}'});
    }
    return lang.t('time.hourAgo', <String, String>{'n': '${diff.inHours}'});
  }

  String _infoLine(SpotModel spot, LangController lang) {
    final String? alert = lang.alertBadge(spot.activeAlert);
    return '${_formatDistance(spot.distanceMeters, lang)} • ${_formatLastVerified(spot.lastVerifiedAt, lang)}'
        '${alert != null ? ' • $alert' : ''}';
  }

  Widget _buildMap(List<SpotModel> visible) {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _currentCenter,
        initialZoom: 14.0,
        onTap: (_, __) {
          if (!mounted) return;
          setState(() => _activeSpot = null);
        },
      ),
      children: <Widget>[
        TileLayer(
          urlTemplate:
              'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.bhookhradar.app',
          tileProvider: widget.tileProvider,
        ),
        if (_hasUserFix)
          CircleLayer(
            circles: <CircleMarker>[
              CircleMarker(
                point: _currentCenter,
                radius: _selectedRadiusKm * 1000,
                useRadiusInMeter: true,
                color: Ui.accent.withValues(alpha: 0.12),
                borderColor: Ui.brandGreen.withValues(alpha: 0.5),
                borderStrokeWidth: 1.5,
              ),
            ],
          ),
        MarkerLayer(
          markers: <Marker>[
            if (_hasUserFix)
              Marker(
                point: _currentCenter,
                width: 28,
                height: 28,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.blueAccent,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.blueAccent.withValues(alpha: 0.4),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
            ...visible.map((SpotModel spot) {
              final bool isSelected = _activeSpot?.id == spot.id;
              final double box = isSelected ? 56 : 46;
              return Marker(
                point: LatLng(spot.latitude, spot.longitude),
                width: box,
                height: box,
                child: GestureDetector(
                  onTap: () => _selectSpot(spot),
                  child: SpotPin(spot: spot, selected: isSelected),
                ),
              );
            }),
          ],
        ),
      ],
    );
  }

  Widget _buildHeader(LangController lang, int count) {
    return Glass(
      radius: 30,
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Ui.accent,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.radar, color: Ui.ink),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Bhookh Radar',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                Text(
                  lang.t('map.nearby', <String, String>{
                    'n': '$count',
                    'km': _selectedRadiusKm.toStringAsFixed(0),
                  }),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
          ),
          PopupMenuButton<double>(
            initialValue: _selectedRadiusKm,
            tooltip: lang.t('map.radarRadius'),
            onSelected: (double value) {
              if (!mounted) return;
              setState(() {
                _selectedRadiusKm = value;
                if (_activeSpot != null &&
                    (_activeSpot!.distanceMeters ?? 0) > value * 1000) {
                  _activeSpot = null;
                }
              });
            },
            itemBuilder: (BuildContext context) =>
                const <PopupMenuEntry<double>>[
              PopupMenuItem<double>(value: 2.0, child: Text('2 km radius')),
              PopupMenuItem<double>(value: 5.0, child: Text('5 km radius')),
              PopupMenuItem<double>(value: 10.0, child: Text('10 km radius')),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '${_selectedRadiusKm.toStringAsFixed(0)} km',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const Icon(Icons.expand_more, size: 18),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: lang.t('map.refreshLocation'),
            color: Colors.white,
            onPressed: _isLoading ? null : _refreshLocationAndSpots,
            icon: const Icon(Icons.my_location),
          ),
        ],
      ),
    );
  }

  Widget _buildSheet(List<SpotModel> visible, LangController lang) {
    final bool filtered = _openNowOnly || _lateNightOnly;
    return DraggableScrollableSheet(
      initialChildSize: 0.32,
      minChildSize: 0.14,
      maxChildSize: 0.85,
      snap: true,
      builder: (BuildContext context, ScrollController controller) {
        return Glass(
          radius: 28,
          padding: EdgeInsets.zero,
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.only(bottom: 16),
            children: <Widget>[
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white38,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        lang.t('sheet.title'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Ui.accent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${visible.length}',
                        style: const TextStyle(
                          color: Ui.ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    filtered
                        ? lang.t('map.emptyFiltered')
                        : lang.t(
                            'map.empty',
                            <String, String>{
                              'km': _selectedRadiusKm.toStringAsFixed(0),
                            },
                          ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                )
              else
                ...visible.map((SpotModel spot) {
                  return SpotTile(
                    spot: spot,
                    selected: _activeSpot?.id == spot.id,
                    subtitle:
                        '${lang.statusLabel(spot.effectiveStatus)} • ${_infoLine(spot, lang)}',
                    onTap: () => _selectSpot(spot),
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final LangController lang = LangScope.of(context);
    final List<SpotModel> visible = _nearbySpots;
    final double inset = shellInset(context);
    final SpotModel? active = _activeSpot;

    return Stack(
      children: <Widget>[
        Positioned.fill(child: _buildMap(visible)),
        Positioned(
          left: 12,
          right: 12,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildHeader(lang, visible.length),
                  if (_isLoading)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: const LinearProgressIndicator(
                          minHeight: 3,
                          color: Ui.accent,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        GlassChip(
                          label: lang.t('map.filterOpenNow'),
                          icon: Icons.bolt,
                          selected: _openNowOnly,
                          onTap: () {
                            if (!mounted) return;
                            setState(() => _openNowOnly = !_openNowOnly);
                          },
                        ),
                        const SizedBox(width: 8),
                        GlassChip(
                          label: lang.t('map.filterLateNight'),
                          icon: Icons.nightlight_round,
                          selected: _lateNightOnly,
                          onTap: () {
                            if (!mounted) return;
                            setState(() => _lateNightOnly = !_lateNightOnly);
                          },
                        ),
                      ],
                    ),
                  ),
                  if (_locationFailed) ...<Widget>[
                    const SizedBox(height: 8),
                    Glass(
                      radius: 18,
                      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                      child: Row(
                        children: <Widget>[
                          const Icon(Icons.info_outline, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _locationFailMessage ?? lang.t('map.gpsFallback'),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          TextButton(
                            onPressed: _refreshLocationAndSpots,
                            style: TextButton.styleFrom(
                              foregroundColor: Ui.accent,
                            ),
                            child: Text(lang.t('map.retry')),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(left: 6, top: 4),
                    child: Text(
                      lang.t('map.attribution'),
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.black.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (active == null)
          Positioned.fill(
            bottom: inset,
            child: _buildSheet(visible, lang),
          ),
        if (active != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: inset,
            child: SelectedSpotCard(
              spot: active,
              categoryLabel: lang.categoryLabel(active.category),
              statusLabel: lang.statusLabel(active.effectiveStatus),
              infoLine: _infoLine(active, lang),
              detailsLabel: lang.t('spot.details'),
              routeLabel: lang.t('spot.route'),
              onClose: () {
                if (!mounted) return;
                setState(() => _activeSpot = null);
              },
              onDetails: () => widget.onSpotSelected?.call(active),
              onRoute: () => _openRoute(active),
            ),
          ),
      ],
    );
  }
}
