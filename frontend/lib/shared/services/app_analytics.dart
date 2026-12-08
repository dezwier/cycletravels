import 'package:lfd_analytics/lfd_analytics.dart';

import 'base_api_service.dart';

/// How Cycle Travels is used (shared lfd_analytics, learnfromdata
/// shared/analytics/SPEC.md): `app_open` from the phone; the steps that
/// matter (sign-up, rides and routes added, accounts connected, stories) are
/// recorded by the API. Off in debug builds.
final LfdAnalytics analytics = LfdAnalytics(
  send: (body) => BaseApiService.api.post('/analytics/events', body: body),
);
