import 'dart:math' as math;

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
import '../widgets/skeleton.dart';
import '../widgets/spot_pin.dart';
import '../widgets/spot_tile.dart';

class MapRadarScreen extends StatefulWidget {
  final List<SpotModel>? initialSpots;
  final void Function(SpotModel spot)? onSpotSelected;
  final TileProvider? tileProvider;

  /// Chune hue spot ki id. HomeShell ka beech wala button isi se + ya x banta hai.
  final ValueNotifier<String?> selection;

  /// Spots abhi load ho rahe hain (list ki jagah skeleton dikhta hai)
  final bool isLoading;

  const MapRadarScreen({
    super.key,
    required this.selection,
    this.isLoading = false,
    this.initialSpots,
    this.onSpotSelected,
    this.tileProvider,
  });

  @override
  State<MapRadarScreen> createState() => _MapRadarScreenState();
}

class _MapRadarScreenState extends State<MapRadarScreen>
    with SingleTickerProviderStateMixin {
  final LocationService _locationService = LocationService();
  final MapController _mapController = MapController();

  // Default fallback coordinate (Dibrugarh) if GPS is unavailable initially
  static const LatLng _fallbackCenter = LatLng(27.4728, 94.9120);

  // Smooth camera move ke liye
  late final AnimationController _moveController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  LatLng _moveFrom = _fallbackCenter;
  LatLng _moveTo = _fallbackCenter;
  double _zoomFrom = 14;
  double _zoomTo = 14;

  LatLng _currentCenter = _fallbackCenter;
  bool _hasUserFix = false;
  bool _isLoading = true;
  bool _locationFailed = false;
  String? _locationFailMessage;
  double _selectedRadiusKm = AppConstants.defaultRadarRadiusKm;
  bool _openNowOnly = false;
  bool _lateNightOnly = false;
  List<SpotModel> _allSpots = <SpotModel>[];

  /// Abhi chuna hua spot (id se dhundh kar, taaki hamesha taaza data mile)
  SpotModel? get _activeSpot {
    final String? id = widget.selection.value;
    if (id == null) return null;
    for (final SpotModel s in _allSpots) {
      if (s.id == id) return s;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _moveController.addListener(_onMoveTick);
    widget.selection.addListener(_onSelectionChanged);
    _allSpots = _computeSortedSpots(
      widget.initialSpots ?? const <SpotModel>[],
      _currentCenter,
    );
    _refreshLocationAndSpots();
  }

  @override
  void dispose() {
    widget.selection.removeListener(_onSelectionChanged);
    _moveController.dispose();
    super.dispose();
  }

  void _onSelectionChanged() {
    if (mounted) setState(() {});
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
    if (!mounted) return;
    setState(() => _allSpots = sorted);

    // Chuna hua spot delete/expire ho gaya ho to selection hata do (build ke baad)
    final String? id = widget.selection.value;
    if (id != null && !sorted.any((SpotModel s) => s.id == id)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.selection.value == id) {
          widget.selection.value = null;
        }
      });
    }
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

  void _onMoveTick() {
    final double t = Curves.easeInOutCubic.transform(_moveController.value);
    final LatLng point = LatLng(
      _moveFrom.latitude + (_moveTo.latitude - _moveFrom.latitude) * t,
      _moveFrom.longitude + (_moveTo.longitude - _moveFrom.longitude) * t,
    );
    final double zoom = _zoomFrom + (_zoomTo - _zoomFrom) * t;
    try {
      _mapController.move(point, zoom);
    } catch (_) {
      // Map abhi attach nahi hua
    }
  }

  /// Camera ko smoothly nayi jagah le jao (map attach na ho to seedha move).
  void _safeMoveMap(LatLng target, double zoom) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final MapCamera cam = _mapController.camera;
        _moveFrom = cam.center;
        _zoomFrom = cam.zoom;
      } catch (_) {
        try {
          _mapController.move(target, zoom);
        } catch (_) {
          // Ignore if MapController is not attached yet
        }
        return;
      }
      _moveTo = target;
      _zoomTo = zoom;
      _moveController.forward(from: 0);
    });
  }

  void _selectSpot(SpotModel spot) {
    if (!mounted) return;
    widget.selection.value = spot.id;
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

  Widget _buildMap(List<SpotModel> visible, SpotModel? active) {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _currentCenter,
        initialZoom: 14.0,
        onTap: (_, __) => widget.selection.value = null,
      ),
      children: <Widget>[
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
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
                color: Colors.blueAccent.withValues(alpha: 0.07),
                borderColor: Colors.blueAccent.withValues(alpha: 0.4),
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
              final bool isSelected = active?.id == spot.id;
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
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        children: <Widget>[
          const GlassIconButton(
            size: 42,
            onTap: null,
            selected: true,
            child: Icon(Icons.radar, size: 22),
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
                final SpotModel? a = _activeSpot;
                if (a != null && (a.distanceMeters ?? 0) > value * 1000) {
                  widget.selection.value = null;
                }
              });
            },
            itemBuilder: (BuildContext context) =>
                const <PopupMenuEntry<double>>[
              PopupMenuItem<double>(value: 2.0, child: Text('2 km radius')),
              PopupMenuItem<double>(value: 5.0, child: Text('5 km radius')),
              PopupMenuItem<double>(value: 10.0, child: Text('10 km radius')),
            ],
            child: GlassPill(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text('${_selectedRadiusKm.toStringAsFixed(0)} km'),
                  const Icon(Icons.expand_more, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GlassIconButton(
            size: 42,
            tooltip: lang.t('map.refreshLocation'),
            onTap: _isLoading ? null : _refreshLocationAndSpots,
            child: const Icon(Icons.my_location, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildSheet(List<SpotModel> visible, LangController lang) {
    final bool filtered = _openNowOnly || _lateNightOnly;
    final bool showSkeleton = widget.isLoading && _allSpots.isEmpty;
    final int bodyCount =
        showSkeleton ? 1 : (visible.isEmpty ? 1 : visible.length);

    return DraggableScrollableSheet(
      initialChildSize: 0.32,
      minChildSize: 0.14,
      maxChildSize: 0.85,
      snap: true,
      builder: (BuildContext context, ScrollController controller) {
        return Glass(
          radius: 28,
          padding: EdgeInsets.zero,
          // ListView.builder: sirf dikhne wale spots bante hain, sab ek saath nahi
          child: ListView.builder(
            controller: controller,
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: 2 + bodyCount,
            itemBuilder: (BuildContext context, int index) {
              if (index == 0) {
                return Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.white38,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }
              if (index == 1) {
                return Padding(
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
                      GlassPill(
                        selected: true,
                        radius: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          showSkeleton ? '...' : '${visible.length}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                );
              }
              if (showSkeleton) {
                return const SpotSkeletonList();
              }
              if (visible.isEmpty) {
                return Padding(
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
                );
              }
              final SpotModel spot = visible[index - 2];
              return SpotTile(
                spot: spot,
                selected: _activeSpot?.id == spot.id,
                subtitle:
                    '${lang.statusLabel(spot.effectiveStatus)} • ${_infoLine(spot, lang)}',
                onTap: () => _selectSpot(spot),
              );
            },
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
    final double sideMargin = math.max(
      12.0,
      (MediaQuery.sizeOf(context).width - Ui.maxContentWidth) / 2,
    );

    return Stack(
      children: <Widget>[
        Positioned.fill(child: _buildMap(visible, active)),
        Positioned(
          left: sideMargin,
          right: sideMargin,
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
                          color: Colors.white,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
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
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                    child: _locationFailed
                        ? Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Glass(
                              radius: 18,
                              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                              child: Row(
                                children: <Widget>[
                                  const Icon(Icons.info_outline, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _locationFailMessage ??
                                          lang.t('map.gpsFallback'),
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  GlassButton(
                                    label: lang.t('map.retry'),
                                    dense: true,
                                    onPressed: _refreshLocationAndSpots,
                                  ),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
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
        // List wali sheet: spot chunne par halki hokar gayab, hatne par wapas
        Positioned.fill(
          left: sideMargin,
          right: sideMargin,
          bottom: inset,
          child: IgnorePointer(
            ignoring: active != null,
            child: AnimatedOpacity(
              opacity: active == null ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: _buildSheet(visible, lang),
            ),
          ),
        ),
        // Chuna hua spot ka card: neeche se slide + fade
        Positioned(
          left: sideMargin,
          right: sideMargin,
          bottom: inset,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (Widget child, Animation<double> anim) {
              return FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.2),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              );
            },
            child: active == null
                ? const SizedBox.shrink(key: ValueKey<String>('none'))
                : SelectedSpotCard(
                    key: ValueKey<String>(active.id),
                    spot: active,
                    categoryLabel: lang.categoryLabel(active.category),
                    statusLabel: lang.statusLabel(active.effectiveStatus),
                    infoLine: _infoLine(active, lang),
                    detailsLabel: lang.t('spot.details'),
                    routeLabel: lang.t('spot.route'),
                    onDetails: () => widget.onSpotSelected?.call(active),
                    onRoute: () => _openRoute(active),
                  ),
          ),
        ),
      ],
    );
  }
}
