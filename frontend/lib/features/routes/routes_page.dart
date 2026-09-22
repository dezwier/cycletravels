import 'package:flutter/material.dart';

import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shell/shell_overlay_panel.dart';
import '../rides/ride_list_tile.dart';

class RoutesPage extends StatefulWidget {
  const RoutesPage({super.key, this.onStartBuilder});

  final VoidCallback? onStartBuilder;

  @override
  State<RoutesPage> createState() => RoutesPageState();
}

class RoutesPageState extends State<RoutesPage> {
  final ApiService _apiService = ApiService();
  bool _isLoadingRoutes = true;
  List<ActivityListItem> _routes = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    AuthService.loginListenable.addListener(_onAuthChanged);
    _loadRoutes();
  }

  @override
  void dispose() {
    AuthService.loginListenable.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() => _loadRoutes();

  Future<void> _loadRoutes() async {
    if (!AuthService.isLoggedIn) {
      setState(() {
        _routes = [];
        _isLoadingRoutes = false;
        _errorMessage = null;
      });
      return;
    }
    setState(() {
      _isLoadingRoutes = true;
      _errorMessage = null;
    });
    try {
      final routes = await _apiService.getAllRoutes();
      setState(() {
        _routes = [for (final json in routes) ActivityListItem.fromJson(json)];
        _isLoadingRoutes = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoadingRoutes = false;
      });
    }
  }

  void create() {
    if (!mounted) return;
    if (!AuthService.isLoggedIn) {
      AppBanner.show(context, 'Please log in to create a route');
      return;
    }
    widget.onStartBuilder?.call();
  }

  Future<void> reload() => _loadRoutes();

  @override
  Widget build(BuildContext context) {
    final bottom = ShellOverlayPanel.contentBottomInset(context);
    if (!AuthService.isLoggedIn) {
      return _Message(bottom: bottom, text: 'Log in to see your routes.');
    }
    if (_errorMessage != null && _routes.isEmpty) {
      return _Message(bottom: bottom, text: _errorMessage!);
    }
    if (_routes.isEmpty && !_isLoadingRoutes) {
      return _Message(
        bottom: bottom,
        text: 'No routes yet. Tap New to draw one on the map.',
      );
    }
    return RefreshIndicator(
      onRefresh: _loadRoutes,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(0, 12, 0, bottom),
        itemCount: _routes.length,
        itemBuilder: (context, index) {
          final item = _routes[index];
          return RideListTile(
            item: item,
            showStory: false,
            onView: () => TrackDetailRequest.show(item, isRoute: true),
          );
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.bottom, required this.text});

  final double bottom;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 48, 24, bottom),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.78),
          fontSize: 15,
        ),
      ),
    );
  }
}
