import 'route_names.dart';

/// Locations whose features work entirely without internet, so the app-wide
/// "No internet" banner would only obstruct them. Offline / local play
/// (Pass & Play, LAN) lives under [RouteNames.offline]; its setup, lobby and
/// game screens are pushed from there and keep that location.
///
/// Every other screen keeps the banner. Connectivity monitoring itself is
/// unaffected — this only decides where the banner is drawn.
const List<String> kConnectivityIndependentRoutes = [RouteNames.offline];

bool isConnectivityIndependentLocation(String location) =>
    kConnectivityIndependentRoutes.any(
      (r) =>
          location == r ||
          location.startsWith('$r/') ||
          location.startsWith('$r?'),
    );

/// Whether the "No internet" banner should be shown right now.
bool showNoInternetBanner({required bool isOnline, required String location}) =>
    !isOnline && !isConnectivityIndependentLocation(location);
