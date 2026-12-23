import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import 'controllers/auth_controller.dart';
import 'controllers/bhookh_radar_controller.dart';
import 'models/spot_model.dart';
import 'repositories/auth_repository.dart';
import 'screens/add_spot_screen.dart';
import 'screens/map_radar_screen.dart';
import 'screens/spot_detail_screen.dart';
import 'services/user_activity_tracker.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BhookhRadarApp());
}

class BhookhRadarApp extends StatefulWidget {
  final TileProvider? mapTileProvider;

  const BhookhRadarApp({
    super.key,
    this.mapTileProvider,
  });

  @override
  State<BhookhRadarApp> createState() => _BhookhRadarAppState();
}

class _BhookhRadarAppState extends State<BhookhRadarApp> {
  final AuthController _authController = AuthController(
    repository: LocalAuthRepository(),
  );
  final UserActivityTracker _activityTracker = UserActivityTracker();
  late final BhookhRadarController _controller = BhookhRadarController(
    authController: _authController,
    activityTracker: _activityTracker,
  );
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  bool _isBootstrapped = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      await _authController.initialize();
      await _activityTracker.loadFromStorage();
    } catch (_) {
      // Safe fallback if local storage read fails
    } finally {
      if (mounted) {
        setState(() {
          _isBootstrapped = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _authController.dispose();
    super.dispose();
  }

  void _openAddSpot() {
    final NavigatorState? nav = _navigatorKey.currentState;
    if (nav == null || !mounted) return;

    try {
      nav.push<SpotModel>(
        MaterialPageRoute<SpotModel>(
          builder: (_) => AddSpotScreen(
            recentSpotCreationTimes: _controller.recentSpotCreations,
            onSpotCreated: (SpotModel createdSpot, DateTime createdAt) {
              _controller
                  .addSpot(createdSpot, createdAt)
                  .catchError((_) => false);
            },
          ),
        ),
      );
    } catch (_) {
      // Safe fallback if navigator transition is busy
    }
  }

  void _openSpotDetail(SpotModel spot) {
    final NavigatorState? nav = _navigatorKey.currentState;
    if (nav == null || !mounted) return;

    try {
      nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ListenableBuilder(
            listenable: _controller,
            builder: (BuildContext context, _) {
              final SpotModel latestSpot =
                  _controller.findSpotById(spot.id) ?? spot;
              return SpotDetailScreen(
                spot: latestSpot,
                lastVoteAtForThisSpot: _controller.lastVoteAtForSpot(spot.id),
                onSpotUpdated: (SpotModel updatedSpot, DateTime votedAt) {
                  _controller
                      .updateSpot(updatedSpot, votedAt)
                      .catchError((_) => false);
                },
              );
            },
          ),
        ),
      );
    } catch (_) {
      // Safe fallback if navigator transition is busy
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Bhookh Radar',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepOrange),
        useMaterial3: true,
      ),
      home: !_isBootstrapped
          ? const Scaffold(
              body: Center(
                child: CircularProgressIndicator(),
              ),
            )
          : ListenableBuilder(
              listenable: Listenable.merge(<Listenable>[
                _controller,
                _authController,
              ]),
              builder: (BuildContext context, _) {
                return MapRadarScreen(
                  initialSpots: _controller.spots,
                  onAddSpotTap: _openAddSpot,
                  onSpotSelected: _openSpotDetail,
                  tileProvider: widget.mapTileProvider,
                );
              },
            ),
    );
  }
}
