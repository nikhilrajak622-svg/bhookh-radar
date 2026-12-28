import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' hide DistanceCalculator;

import '../core/constants/app_constants.dart';
import '../core/i18n/lang_controller.dart';
import '../core/spot_visuals.dart';
import '../core/utils/distance_calculator.dart';
import '../models/spot_model.dart';
import '../services/location_service.dart';

class MapRadarScreen extends StatefulWidget {
  final List<SpotModel>? initialSpots;
  final VoidCallback? onAddSpotTap;
  final void Function(SpotModel spot)? onSpotSelected;
  final TileProvider? tileProvider;

  const MapRadarScreen({
    super.key,
    this.initialSpots,
    this.onAddSpotTap,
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
      widget.initialSpots ?? _sampleSpots(),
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

  static List<SpotModel> _sampleSpots() {
    final DateTime now = DateTime.now().toUtc();
    return <SpotModel>[
      SpotModel(
        id: 'spot_1',
        name: 'Station Road Chai & Maggi',
        category: SpotCategory.chaiSnacks,
        latitude: 27.4750,
        longitude: 94.9145,
        currentStatus: SpotStatus.open,
        confidenceScore: 3,
        activeAlert: SpotAlert.none,
        lastVerifiedAt: now.subtract(const Duration(minutes: 12)),
        expiresAt: now.add(const Duration(hours: 1, minutes: 48)),
      ),
      SpotModel(
        id: 'spot_2',
        name: 'Highway Dhaba & Paratha Point',
        category: SpotCategory.paratha,
        latitude: 27.4695,
        longitude: 94.9080,
        currentStatus: SpotStatus.closingSoon,
        confidenceScore: 2,
        activeAlert: SpotAlert.policeRound,
        lastVerifiedAt: now.subtract(const Duration(minutes: 25)),
        expiresAt: now.add(const Duration(hours: 1, minutes: 35)),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final LangController lang = LangScope.of(context);
    final List<SpotModel> visibleSpots = _nearbySpots;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bhookh Radar'),
        actions: <Widget>[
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
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: Text(
                  '${_selectedRadiusKm.toStringAsFixed(0)} km',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: lang.t('map.refreshLocation'),
            onPressed: _isLoading ? null : _refreshLocationAndSpots,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: widget.onAddSpotTap,
        icon: const Icon(Icons.add_location_alt),
        label: Text(lang.t('map.addSpot')),
      ),
      body: Column(
        children: <Widget>[
          if (_locationFailed)
            MaterialBanner(
              content: Text(_locationFailMessage ?? lang.t('map.gpsFallback')),
              leading: const Icon(Icons.info_outline),
              actions: <Widget>[
                TextButton(
                  onPressed: _refreshLocationAndSpots,
                  child: Text(lang.t('map.retry')),
                ),
              ],
            ),
          if (_isLoading) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
            child: Row(
              children: <Widget>[
                FilterChip(
                  label: Text(lang.t('map.filterOpenNow')),
                  selected: _openNowOnly,
                  onSelected: (bool value) {
                    if (!mounted) return;
                    setState(() => _openNowOnly = value);
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(lang.t('map.filterLateNight')),
                  selected: _lateNightOnly,
                  onSelected: (bool value) {
                    if (!mounted) return;
                    setState(() => _lateNightOnly = value);
                  },
                ),
              ],
            ),
          ),
          Expanded(
            flex: 5,
            child: FlutterMap(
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
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.bhookhradar.app',
                  tileProvider: widget.tileProvider,
                ),
                MarkerLayer(
                  markers: <Marker>[
                    if (_hasUserFix)
                      Marker(
                        point: _currentCenter,
                        width: 36,
                        height: 36,
                        child: const Icon(
                          Icons.radio_button_checked,
                          color: Colors.blueAccent,
                          size: 28,
                        ),
                      ),
                    ...visibleSpots.map((SpotModel spot) {
                      final bool isSelected = _activeSpot?.id == spot.id;
                      return Marker(
                        point: LatLng(spot.latitude, spot.longitude),
                        width: isSelected ? 48 : 40,
                        height: isSelected ? 48 : 40,
                        child: GestureDetector(
                          onTap: () {
                            if (!mounted) return;
                            setState(() => _activeSpot = spot);
                          },
                          child: Icon(
                            Icons.location_on,
                            color: spotColor(spot),
                            size: isSelected ? 44 : 36,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            flex: 5,
            child: visibleSpots.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        (_openNowOnly || _lateNightOnly)
                            ? lang.t('map.emptyFiltered')
                            : lang.t(
                                'map.empty',
                                <String, String>{
                                  'km': _selectedRadiusKm.toStringAsFixed(0),
                                },
                              ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 84),
                    itemCount: visibleSpots.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) {
                      final SpotModel spot = visibleSpots[index];
                      final bool isHighlighted = _activeSpot?.id == spot.id;
                      final String? alertText =
                          lang.alertBadge(spot.activeAlert);

                      return ListTile(
                        selected: isHighlighted,
                        leading: CircleAvatar(
                          backgroundColor: spotColor(spot),
                          child: const Icon(
                            Icons.fastfood,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        title: Text(
                          spot.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${lang.statusLabel(spot.effectiveStatus)} • ${_formatDistance(spot.distanceMeters, lang)} • ${_formatLastVerified(spot.lastVerifiedAt, lang)}'
                          '${alertText != null ? ' • $alertText' : ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          if (!mounted) return;
                          setState(() => _activeSpot = spot);
                          _safeMoveMap(
                            LatLng(spot.latitude, spot.longitude),
                            15.5,
                          );
                          widget.onSpotSelected?.call(spot);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
