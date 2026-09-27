import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/connect/connect_page.dart';
import '../features/guides/guides_page.dart';
import '../features/map/map_screen.dart';
import '../features/profiles/profile_page.dart';
import '../features/rides/ride_catalog_store.dart';
import '../features/rides/ride_list_tile.dart';
import '../features/rides/ride_sync_watcher.dart';
import '../features/rides/rides_page.dart';
import '../features/routes/route_builder_controller.dart';
import '../features/routes/routes_page.dart';
import '../features/routes/track_detail_page.dart';
import '../features/stories/stories_page.dart';
import '../features/stories/story_catalog_store.dart';
import '../features/stories/story_detail_page.dart';
import '../shared/services/activity_api_service.dart';
import '../shared/services/api_service.dart';
import '../shared/services/auth_service.dart';
import '../shared/services/profile_avatar_cache.dart';
import '../shared/services/theme_service.dart';
import '../shared/widgets/app_banner.dart';
import '../widgets/overlay_chrome_button.dart';
import 'map_bottom_chrome.dart';
import 'map_top_chrome.dart';
import 'shell_overlay_panel.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.themeService});

  final ThemeService themeService;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final ApiService _apiService = ApiService();
  final ActivityApiService _activityApi = ActivityApiService();

  bool _builderActive = false;
  bool _restoreRoutesAfterBuilder = false;
  bool _profileOpen = false;
  bool _profileMounted = false;
  bool _communityOpen = false;
  bool _communityMounted = false;
  bool _routesOpen = false;
  bool _routesMounted = false;
  bool _storiesOpen = false;
  bool _storiesMounted = false;
  String _storiesKind = StoryKind.travel;
  String? _storiesReturn;
  String? _detailReturn;
  bool _guidesOpen = false;
  bool _guidesMounted = false;
  bool _ridesOpen = false;
  bool _ridesMounted = false;
  int _ridesSelectedCount = 0;
  int _routesSelectedCount = 0;
  bool _trackOpen = false;
  bool _trackIsRoute = false;
  ActivityListItem? _trackItem;
  final GlobalKey<TrackDetailPageState> _trackKey =
      GlobalKey<TrackDetailPageState>();
  bool _storyOpen = false;
  String? _storyDetailId;
  String _storyDetailKind = StoryKind.travel;
  Map<String, dynamic>? _storyDetailInitial;
  VoidCallback? _storyDetailOnDeleted;

  int _profileRebuildKey = 0;
  Map<String, dynamic>? _hudProfile;
  final GlobalKey<ConnectPageState> _connectKey = GlobalKey<ConnectPageState>();
  final GlobalKey<RoutesPageState> _routesKey = GlobalKey<RoutesPageState>();
  final GlobalKey<StoriesPageState> _storiesKey = GlobalKey<StoriesPageState>();
  final GlobalKey<StoriesPageState> _plannedStoriesKey =
      GlobalKey<StoriesPageState>();
  final GlobalKey<GuidesPageState> _guidesKey = GlobalKey<GuidesPageState>();
  final GlobalKey<RidesPageState> _ridesKey = GlobalKey<RidesPageState>();
  final GlobalKey<MapScreenState> _mapKey = GlobalKey<MapScreenState>();

  bool get _pageOverlayOpen =>
      _profileOpen ||
      _communityOpen ||
      _routesOpen ||
      _storiesOpen ||
      _guidesOpen ||
      _ridesOpen;

  bool get _detailOpen => _trackOpen || _storyOpen;

  bool get _anyOverlayOpen => _pageOverlayOpen || _detailOpen;

  @override
  void initState() {
    super.initState();
    RideMapRefresh.tick.addListener(_onRidesChanged);
    RideViewRequest.tick.addListener(_onRideViewRequest);
    RouteViewRequest.tick.addListener(_onRouteViewRequest);
    TrackDetailRequest.tick.addListener(_onTrackDetailRequest);
    StoryDetailRequest.tick.addListener(_onStoryDetailRequest);
    RideSyncWatcher.instance.start();
    unawaited(RideCatalogStore.instance.hydrate());
    unawaited(StoryCatalogStore.instance.hydrate());
    _loadHudProfile();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppBanner.bind(context);
    });
  }

  @override
  void dispose() {
    RideMapRefresh.tick.removeListener(_onRidesChanged);
    RideViewRequest.tick.removeListener(_onRideViewRequest);
    RouteViewRequest.tick.removeListener(_onRouteViewRequest);
    TrackDetailRequest.tick.removeListener(_onTrackDetailRequest);
    StoryDetailRequest.tick.removeListener(_onStoryDetailRequest);
    super.dispose();
  }

  void _onRidesChanged() => _loadHudProfile();

  void _onRideViewRequest() {
    final item = RideViewRequest.item;
    if (item == null) return;
    _viewRide(item);
  }

  void _onRouteViewRequest() {
    final item = RouteViewRequest.item;
    if (item == null) return;
    _closeOverlays();
    unawaited(_mapKey.currentState?.showCatalogRoute(item));
  }

  void _onTrackDetailRequest() {
    final item = TrackDetailRequest.item;
    if (item == null) return;
    _openTrack(item, isRoute: TrackDetailRequest.isRoute);
  }

  void _onStoryDetailRequest() {
    final storyId = StoryDetailRequest.storyId;
    if (storyId == null) return;
    final fromTrack = _trackOpen;
    final back = _listOrigin();
    setState(() {
      if (!fromTrack) _detailReturn = back;
      _hideLists();
      _storyDetailId = storyId;
      _storyDetailKind = StoryDetailRequest.kind;
      _storyDetailInitial = StoryDetailRequest.initialStoryData;
      _storyDetailOnDeleted = StoryDetailRequest.onDeleted;
      _storyOpen = true;
      if (!fromTrack) _trackOpen = false;
    });
  }

  void _openTrack(ActivityListItem item, {required bool isRoute}) {
    final back = _listOrigin();
    setState(() {
      _detailReturn = back;
      _hideLists();
      _trackItem = item;
      _trackIsRoute = isRoute;
      _trackOpen = true;
      _storyOpen = false;
    });
  }

  void _closeTrack() {
    if (!_trackOpen) return;
    final back = _detailReturn;
    _detailReturn = null;
    if (!_storyOpen) _mapKey.currentState?.clearDetail();
    setState(() {
      _trackOpen = false;
      _applyList(back);
    });
  }

  void _closeStory() {
    if (!_storyOpen) return;
    final restoreTrack = _trackOpen;
    final back = _detailReturn;
    if (!restoreTrack) _detailReturn = null;
    if (!restoreTrack) _mapKey.currentState?.clearDetail();
    setState(() {
      _storyOpen = false;
      _storyDetailId = null;
      _storyDetailInitial = null;
      _storyDetailOnDeleted = null;
      if (!restoreTrack) _applyList(back);
    });
    if (restoreTrack) _trackKey.currentState?.republishMap();
  }

  /// Rides, routes, or travels list that is open behind a detail.
  String? _listOrigin() {
    if (_ridesOpen) return 'rides';
    if (_routesOpen) return 'routes';
    if (_storiesOpen) return 'stories';
    return null;
  }

  void _hideLists() {
    _profileOpen = false;
    _communityOpen = false;
    _routesOpen = false;
    _storiesOpen = false;
    _guidesOpen = false;
    _ridesOpen = false;
  }

  void _applyList(String? origin) {
    if (origin == 'rides') {
      _ridesOpen = true;
      _ridesMounted = true;
    } else if (origin == 'routes') {
      _routesOpen = true;
      _routesMounted = true;
    } else if (origin == 'stories') {
      _storiesOpen = true;
      _storiesMounted = true;
    }
  }

  void _editTrack(TrackBuilderSeed seed) {
    _restoreRoutesAfterBuilder = false;
    _mapKey.currentState?.startBuilder(seed: seed);
  }

  Future<void> _loadHudProfile() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      if (mounted) setState(() => _hudProfile = null);
      return;
    }
    try {
      final profile = await _apiService.getProfile(AuthService.userId!);
      try {
        final stats = await _activityApi.getStats();
        final km = stats['all_time'] is Map
            ? (stats['all_time'] as Map)['km']
            : null;
        if (km != null) profile['km_ridden'] = km;
      } catch (_) {}
      ProfileAvatarCache.retain((profile['image_url'] as String?) ?? '');
      if (mounted) setState(() => _hudProfile = profile);
    } catch (_) {
      if (mounted && _hudProfile == null) {
        setState(() => _hudProfile = null);
      }
    }
  }

  void _onRideSelectionCountChanged(int count) {
    if (_ridesSelectedCount == count) return;
    setState(() => _ridesSelectedCount = count);
  }

  void _closeOverlays() {
    setState(() {
      _profileOpen = false;
      _communityOpen = false;
      _routesOpen = false;
      _storiesOpen = false;
      _guidesOpen = false;
      _ridesOpen = false;
      _storiesReturn = null;
    });
  }

  void _openTravelsFrom(String origin, {required String kind}) {
    setState(() => _storiesReturn = origin);
    _openOnly(stories: true, storiesKind: kind);
  }

  void _closeStories() {
    final back = _storiesReturn;
    if (back == 'routes') {
      _storiesReturn = null;
      _openOnly(routes: true);
      return;
    }
    if (back == 'rides') {
      _storiesReturn = null;
      _openOnly(rides: true);
      return;
    }
    _closeOverlays();
  }

  void _openOnly({
    bool profile = false,
    bool community = false,
    bool routes = false,
    bool stories = false,
    String? storiesKind,
    bool guides = false,
    bool rides = false,
  }) {
    setState(() {
      if (storiesKind != null) _storiesKind = storiesKind;
      _profileOpen = profile;
      if (profile) _profileMounted = true;
      _communityOpen = community;
      if (community) _communityMounted = true;
      _routesOpen = routes;
      if (routes) _routesMounted = true;
      _storiesOpen = stories;
      if (stories) _storiesMounted = true;
      _guidesOpen = guides;
      if (guides) _guidesMounted = true;
      _ridesOpen = rides;
      if (rides) _ridesMounted = true;
    });
  }

  void _onAuthChanged() {
    setState(() => _profileRebuildKey++);
    if (!AuthService.isLoggedIn) ProfileAvatarCache.release();
    _loadHudProfile();
  }

  void _viewRide(ActivityListItem item) {
    _openTrack(item, isRoute: false);
  }

  void _startRouteBuilder() {
    _restoreRoutesAfterBuilder = true;
    _closeOverlays();
    _mapKey.currentState?.startBuilder();
  }

  void _onBuilderActiveChanged(bool active) {
    if (_builderActive == active) return;
    setState(() => _builderActive = active);
  }

  void _onBuilderStopped(bool saved) {
    if (_trackOpen) {
      _trackKey.currentState?.republishMap();
      return;
    }
    if (!_restoreRoutesAfterBuilder) return;
    _restoreRoutesAfterBuilder = false;
    _openOnly(routes: true);
    if (saved) unawaited(_routesKey.currentState?.reload());
  }

  @override
  Widget build(BuildContext context) {
    AppBanner.bind(context);
    return PopScope(
      canPop: !_anyOverlayOpen && !_builderActive,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_builderActive) {
          _mapKey.currentState?.stopBuilder();
          return;
        }
        if (_storyOpen) {
          _closeStory();
          return;
        }
        if (_trackOpen) {
          _closeTrack();
          return;
        }
        if (_storiesOpen) {
          _closeStories();
          return;
        }
        if (_anyOverlayOpen) {
          _closeOverlays();
          return;
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value:
            _pageOverlayOpen && Theme.of(context).brightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.black,
          resizeToAvoidBottomInset: false,
          body: Stack(
            fit: StackFit.expand,
            children: [
              MapScreen(
                key: _mapKey,
                showControls: !_pageOverlayOpen && !_detailOpen,
                freezeGestures: _pageOverlayOpen,
                onBuilderActiveChanged: _onBuilderActiveChanged,
                onBuilderStopped: _onBuilderStopped,
              ),
              if (_profileMounted)
                Offstage(
                  offstage: !_profileOpen,
                  child: TickerMode(
                    enabled: _profileOpen,
                    child: ShellOverlayPanel(
                      onClose: _closeOverlays,
                      child: ProfilePage(
                        key: ValueKey(_profileRebuildKey),
                        themeService: widget.themeService,
                        initialProfile: _hudProfile,
                        onAuthSuccess: _onAuthChanged,
                        onLogout: _onAuthChanged,
                        onProfileUpdated: _loadHudProfile,
                      ),
                    ),
                  ),
                ),
              if (_communityMounted)
                Offstage(
                  offstage: !_communityOpen,
                  child: TickerMode(
                    enabled: _communityOpen,
                    child: ShellOverlayPanel(
                      onClose: _closeOverlays,
                      onCreate: () => _connectKey.currentState?.createTopic(),
                      child: ConnectPage(key: _connectKey),
                    ),
                  ),
                ),
              if (_routesMounted)
                Offstage(
                  offstage: !_routesOpen,
                  child: TickerMode(
                    enabled: _routesOpen,
                    child: ShellOverlayPanel(
                      opaque: false,
                      onClose: _closeOverlays,
                      actions: [
                        OverlayChromeButton(
                          onPressed: () => _routesKey.currentState?.upload(),
                          icon: Icons.upload_rounded,
                          label: 'Upload',
                        ),
                        if (_routesSelectedCount > 0)
                          OverlayChromeButton(
                            onPressed: () =>
                                _routesKey.currentState?.addToPlannedTravel(),
                            icon: Icons.auto_stories_rounded,
                            label: 'Add to travel',
                            labelMaxLines: 2,
                            tooltip: 'Add to planned travel',
                          )
                        else
                          OverlayChromeButton(
                            onPressed: () => _routesKey.currentState?.create(),
                            icon: Icons.add_rounded,
                            label: 'New',
                          ),
                        OverlayChromeButton(
                          onPressed: _closeOverlays,
                          icon: Icons.close_rounded,
                          label: 'Close',
                        ),
                      ],
                      child: RoutesPage(
                        key: _routesKey,
                        onStartBuilder: _startRouteBuilder,
                        onOpenTravels: () =>
                            _openTravelsFrom('routes', kind: StoryKind.planned),
                        onSelectionCountChanged: (count) {
                          if (_routesSelectedCount == count) return;
                          setState(() => _routesSelectedCount = count);
                        },
                      ),
                    ),
                  ),
                ),
              if (_storiesMounted)
                Offstage(
                  offstage: !_storiesOpen,
                  child: TickerMode(
                    enabled: _storiesOpen,
                    child: ShellOverlayPanel(
                      opaque: false,
                      onClose: _closeStories,
                      onCreate: () =>
                          (_storiesKind == StoryKind.planned
                                  ? _plannedStoriesKey
                                  : _storiesKey)
                              .currentState
                              ?.create(),
                      child: _storiesKind == StoryKind.planned
                          ? StoriesPage(
                              key: _plannedStoriesKey,
                              kind: StoryKind.planned,
                            )
                          : StoriesPage(
                              key: _storiesKey,
                              kind: StoryKind.travel,
                            ),
                    ),
                  ),
                ),
              if (_guidesMounted)
                Offstage(
                  offstage: !_guidesOpen,
                  child: TickerMode(
                    enabled: _guidesOpen,
                    child: ShellOverlayPanel(
                      opaque: false,
                      onClose: _closeOverlays,
                      onCreate: () => _guidesKey.currentState?.create(),
                      child: GuidesPage(key: _guidesKey),
                    ),
                  ),
                ),
              if (_ridesMounted)
                Offstage(
                  offstage: !_ridesOpen,
                  child: TickerMode(
                    enabled: _ridesOpen,
                    child: ShellOverlayPanel(
                      opaque: false,
                      onClose: _closeOverlays,
                      actions: [
                        if (_ridesSelectedCount > 0)
                          OverlayChromeButton(
                            onPressed: () =>
                                _ridesKey.currentState?.addToStory(),
                            icon: Icons.auto_stories_rounded,
                            label: 'Add to travel',
                            labelMaxLines: 2,
                            tooltip: 'Add to travel',
                          )
                        else ...[
                          OverlayChromeButton(
                            onPressed: () => _ridesKey.currentState?.upload(),
                            icon: Icons.upload_rounded,
                            label: 'Upload',
                          ),
                          OverlayChromeButton(
                            onPressed: () => _ridesKey.currentState?.sync(),
                            icon: Icons.sync_rounded,
                            label: 'Sync',
                          ),
                        ],
                        OverlayChromeButton(
                          onPressed: () => _ridesKey.currentState?.openFilter(),
                          icon: Icons.filter_alt_rounded,
                          label: 'Filter',
                        ),
                        OverlayChromeButton(
                          onPressed: _closeOverlays,
                          icon: Icons.close_rounded,
                          label: 'Close',
                        ),
                      ],
                      child: RidesPage(
                        key: _ridesKey,
                        onViewRide: _viewRide,
                        onSelectionCountChanged: _onRideSelectionCountChanged,
                        onOpenTravels: () =>
                            _openTravelsFrom('rides', kind: StoryKind.travel),
                      ),
                    ),
                  ),
                ),
              if (_trackOpen && _trackItem != null)
                Offstage(
                  offstage: _builderActive || _storyOpen,
                  child: TrackDetailPage(
                    key: _trackKey,
                    item: _trackItem!,
                    isRoute: _trackIsRoute,
                    onEdit: _editTrack,
                    onClose: _closeTrack,
                    onRecenter: () => _mapKey.currentState?.recenterDetail(),
                    onMapChanged: (view) =>
                        _mapKey.currentState?.showDetail(view),
                  ),
                ),
              if (_storyOpen && _storyDetailId != null)
                StoryDetailPage(
                  key: ValueKey('$_storyDetailKind:$_storyDetailId'),
                  storyId: _storyDetailId!,
                  kind: _storyDetailKind,
                  initialStoryData: _storyDetailInitial,
                  onClose: _closeStory,
                  onRecenter: () => _mapKey.currentState?.recenterDetail(),
                  onMapChanged: (view) =>
                      _mapKey.currentState?.showDetail(view),
                  onDeleted: () {
                    _storyDetailOnDeleted?.call();
                    _closeStory();
                  },
                ),
              if (!_anyOverlayOpen && !_builderActive) ...[
                const MapTopFade(),
                MapBottomChrome(
                  onOpenRides: () => _openOnly(rides: true),
                  onOpenRoutes: () => _openOnly(routes: true),
                ),
              ],
              MapTopChrome(
                visible: !_anyOverlayOpen && !_builderActive,
                profile: _hudProfile,
                onOpenProfile: () => _openOnly(profile: true),
                onOpenCommunity: () => _openOnly(community: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
