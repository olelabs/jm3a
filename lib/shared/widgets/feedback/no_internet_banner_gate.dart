import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/connectivity_provider.dart';
import '../../../core/router/connectivity_banner_policy.dart';

/// Shows [banner] while the device is offline, except on routes that work
/// without internet (see [kConnectivityIndependentRoutes]). Rebuilds on
/// connectivity changes AND on navigation ([routeChanges]), so moving into
/// or out of offline play updates the banner immediately.
class NoInternetBannerGate extends StatelessWidget {
  const NoInternetBannerGate({
    super.key,
    required this.banner,
    required this.routeChanges,
    required this.currentLocation,
  });

  final Widget banner;
  final Listenable routeChanges;
  final String Function() currentLocation;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: routeChanges,
      builder: (context, _) => Consumer<ConnectivityProvider>(
        builder: (context, connectivity, _) =>
            showNoInternetBanner(
              isOnline: connectivity.isOnline,
              location: currentLocation(),
            )
            ? banner
            : const SizedBox.shrink(),
      ),
    );
  }
}
