import 'package:flutter/material.dart';

import '../features/map/map_ride_info.dart';
import '../shared/services/account_service.dart';
import 'ride_card.dart';
import 'ride_map_view.dart';
import 'travel_panel.dart';
import 'web_account.dart';
import 'web_map_store.dart';

/// The web app: every ride on one map, the travels beside it. Signed out, the
/// example rider's travels.
class WebHome extends StatefulWidget {
  const WebHome({super.key});

  @override
  State<WebHome> createState() => _WebHomeState();
}

class _WebHomeState extends State<WebHome> {
  static const _panelWidth = 340.0;
  static const _gap = 16.0;

  final _store = WebMapStore();
  final _map = RideMapController();
  bool _panelOpen = true;
  bool _fitted = false;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onStore);
    _store.load();
  }

  @override
  void dispose() {
    _store.removeListener(_onStore);
    _store.dispose();
    super.dispose();
  }

  bool get _wide => MediaQuery.sizeOf(context).width >= 720;

  double get _leftInset => _panelOpen && _wide ? _panelWidth + _gap : 0;

  void _onStore() {
    _map.setRides(_store.rides);
    _map.setTravel(_store.travelId);
    _map.select(_store.selected?.id);
    if (_store.loading) {
      _fitted = false;
    } else if (!_fitted) {
      _fitted = true;
      final bounds = _store.allBounds;
      if (bounds != null) _map.fit(bounds, leftPadding: _leftInset);
    }
    if (mounted) setState(() {});
  }

  void _chooseTravel(String? id) {
    _store.chooseTravel(id);
    final bounds = id == null ? _store.allBounds : _store.travel?.bounds;
    if (bounds != null) _map.fit(bounds, leftPadding: _leftInset);
    if (!_wide) setState(() => _panelOpen = false);
  }

  void _onRide(MapRideInfo ride) => _store.select(ride);

  @override
  Widget build(BuildContext context) {
    final wide = _wide;
    final size = MediaQuery.sizeOf(context);
    final panelWidth = wide ? _panelWidth : size.width - 2 * _gap;
    final ride = _store.selected;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: RideMapView(
              controller: _map,
              onRide: _onRide,
              onEmpty: () => _store.select(null),
            ),
          ),
          if (_panelOpen)
            Positioned(
              left: _gap,
              top: _gap,
              bottom: wide ? _gap : size.height * 0.35,
              width: panelWidth,
              child: TravelPanel(
                store: _store,
                onTravel: _chooseTravel,
                onSignIn: AccountService.available ? () => showSignInDialog(context) : null,
                onUpload: _store.isExample ? null : () => uploadRides(context, _store),
              ),
            ),
          Positioned(
            left: _panelOpen ? (wide ? _panelWidth + 2 * _gap : null) : _gap,
            right: _panelOpen && !wide ? _gap + 8 : null,
            top: _panelOpen && !wide ? _gap + 8 : _gap,
            child: _PanelToggle(
              open: _panelOpen,
              onPressed: () => setState(() => _panelOpen = !_panelOpen),
            ),
          ),
          if (!_panelOpen || wide)
            Positioned(top: _gap, right: _gap, child: WebAccountBar(store: _store)),
          if (ride != null)
            Positioned(
              left: _leftInset + _gap,
              right: _gap,
              bottom: 36,
              child: Center(
                child: RideCard(
                  ride: ride,
                  onClose: () => _store.select(null),
                  onTravel: ride.storyId == null ? null : () => _chooseTravel(ride.storyId),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PanelToggle extends StatelessWidget {
  const _PanelToggle({required this.open, required this.onPressed});

  final bool open;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      onPressed: onPressed,
      tooltip: open ? 'Hide travels' : 'Show travels',
      icon: Icon(open ? Icons.chevron_left : Icons.menu),
    );
  }
}
