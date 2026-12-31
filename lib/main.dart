import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'controllers/auth_controller.dart';
import 'controllers/bhookh_radar_controller.dart';
import 'core/i18n/lang_controller.dart';
import 'models/spot_model.dart';
import 'models/spot_report.dart';
import 'repositories/auth_repository.dart';
import 'screens/add_spot_screen.dart';
import 'screens/home_shell.dart';
import 'screens/map_radar_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/spot_detail_screen.dart';
import 'services/supabase_auth_service.dart';
import 'services/supabase_spot_repository.dart';
import 'services/user_activity_tracker.dart';
import 'ui/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );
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
  final LangController _lang = LangController();
  final AuthController _authController = AuthController(
    repository: LocalAuthRepository(),
  );
  final UserActivityTracker _activityTracker = UserActivityTracker();
  final SupabaseSpotRepository _spotRepository = SupabaseSpotRepository();
  final SupabaseAuthService _auth = SupabaseAuthService();
  late final BhookhRadarController _controller = BhookhRadarController(
    repository: _spotRepository,
    initialSpots: const <SpotModel>[],
    authController: _authController,
    activityTracker: _activityTracker,
    translate: _lang.t,
  );
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  final ValueNotifier<String?> _selectedSpotId = ValueNotifier<String?>(null);
  Timer? _refreshTimer;
  Timer? _pruneTimer;
  bool _isBootstrapped = false;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_onAuthChanged);
    _bootstrap();
  }

  /// Login badalne par (Google ya sign out) spots dobara lo, taaki "mera spot" sahi dikhe.
  void _onAuthChanged() {
    if (!_isBootstrapped) return;
    _controller.refreshFromServer();
  }

  Future<void> _bootstrap() async {
    try {
      await _authController.initialize();
      await _activityTracker.loadFromStorage();
    } catch (_) {
      // Safe fallback if local storage read fails
    }

    String? loginMessage;
    try {
      await _spotRepository.ensureSignedIn();
    } catch (e) {
      debugPrint('LOGIN ERROR: $e');
      loginMessage = _lang.t('login.error', <String, String>{'error': '$e'});
    }

    // App turant dikhao; spots peeche se aate hain (tab tak skeleton dikhta hai)
    if (!mounted) return;
    setState(() => _isBootstrapped = true);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _showMessage(loginMessage),
    );

    // Realtime band ho jaye to bhi list har minute apne aap naya ho
    _refreshTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _controller.refreshFromServer(),
    );
    // Expire hue spots khule hue app mein bhi khud gayab ho jayein
    _pruneTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _controller.pruneExpired(),
    );

    await _controller.loadInitialSpots();
    // Realtime events 600 ms mein jod kar ek hi fetch banate hain
    _spotRepository.listenForChanges(_controller.scheduleRefresh);
    if (!mounted) return;
    if (loginMessage == null) _showMessage(_controller.lastError);
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _auth.dispose();
    _refreshTimer?.cancel();
    _pruneTimer?.cancel();
    _spotRepository.stopListening();
    _controller.dispose();
    _authController.dispose();
    _lang.dispose();
    _selectedSpotId.dispose();
    super.dispose();
  }

  void _showMessage(String? message) {
    if (message == null || message.isEmpty) return;
    _messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openAddSpot() {
    final NavigatorState? nav = _navigatorKey.currentState;
    if (nav == null || !mounted) return;

    try {
      nav.push<SpotModel>(
        MaterialPageRoute<SpotModel>(
          builder: (_) => AddSpotScreen(
            recentSpotCreationTimes: _controller.recentSpotCreations,
            onSpotCreated: (SpotModel createdSpot, DateTime createdAt) async {
              final bool ok = await _controller
                  .addSpot(createdSpot, createdAt)
                  .catchError((_) => false);
              if (!ok) _showMessage(_controller.lastError);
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
                isOwner: _controller.isOwner(latestSpot.id),
                onReport: (SpotReportKind kind, double lat, double lng) async {
                  final bool ok = await _controller
                      .reportSpot(latestSpot.id, kind, lat, lng)
                      .catchError((_) => false);
                  if (ok) return null;
                  return _controller.lastError ?? _lang.t('err.sync');
                },
                onDelete: () async {
                  final bool ok = await _controller
                      .deleteSpot(latestSpot.id)
                      .catchError((_) => false);
                  if (ok) {
                    _showMessage(_lang.t('del.done'));
                    return null;
                  }
                  return _controller.lastError ?? _lang.t('err.sync');
                },
                lastVoteAtForThisSpot: _controller.lastVoteAtForSpot(spot.id),
                onSpotUpdated: (SpotModel updatedSpot, DateTime votedAt) async {
                  final bool ok = await _controller
                      .updateSpot(updatedSpot, votedAt)
                      .catchError((_) => false);
                  if (ok) return null;
                  return _controller.lastError ?? _lang.t('err.updateFailed');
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
    return LangScope(
      controller: _lang,
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        scaffoldMessengerKey: _messengerKey,
        title: 'Bhookh Radar',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        // Bade font wale phone par bhi layout na toote
        builder: (BuildContext context, Widget? child) {
          final MediaQueryData mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: mq.textScaler.clamp(
                minScaleFactor: 0.9,
                maxScaleFactor: 1.25,
              ),
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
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
                  return HomeShell(
                    selection: _selectedSpotId,
                    onAddSpotTap: _openAddSpot,
                    explore: MapRadarScreen(
                      selection: _selectedSpotId,
                      isLoading: _controller.isSyncing,
                      initialSpots: _controller.spots,
                      onSpotSelected: _openSpotDetail,
                      tileProvider: widget.mapTileProvider,
                    ),
                    profile: ProfileScreen(auth: _auth),
                  );
                },
              ),
      ),
    );
  }
}
