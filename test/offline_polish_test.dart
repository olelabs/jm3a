// Offline games polish:
//  1. The app-wide "No internet" banner is not drawn over offline play
//     (connectivity_banner_policy.dart + NoInternetBannerGate), while every
//     other screen keeps it.
//  2. Offline game cards pick their corner suit from a stable identifier
//     (OfflineCardSuit), not from translated badge text — Never Have I Ever
//     used to fall back to 🎲 in Arabic and French.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jma3a/core/l10n/generated/app_localizations.dart';
import 'package:jma3a/core/providers/connectivity_provider.dart';
import 'package:jma3a/core/router/connectivity_banner_policy.dart';
import 'package:jma3a/core/router/route_names.dart';
import 'package:jma3a/core/services/connectivity_service.dart';
import 'package:jma3a/features/offline/presentation/offline_card_suit.dart';
import 'package:jma3a/shared/widgets/feedback/no_internet_banner_gate.dart';
import 'package:provider/provider.dart';

class _FakeConnectivity implements ConnectivityService {
  _FakeConnectivity(this._online);
  bool _online;
  final _ctrl = StreamController<bool>.broadcast();
  @override
  bool get isOnline => _online;
  @override
  Stream<bool> get connectivityStream => _ctrl.stream;
  void set(bool v) {
    _online = v;
    _ctrl.add(v);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

/// Connectivity events arrive through a stream (delivered asynchronously),
/// so flush that delivery before building the next frame.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

const _banner = Text('NO_INTERNET_BANNER', textDirection: TextDirection.ltr);

void main() {
  group('banner policy', () {
    test('hidden on offline play while disconnected', () {
      expect(showNoInternetBanner(isOnline: false, location: RouteNames.offline), isFalse);
      expect(showNoInternetBanner(isOnline: false, location: '${RouteNames.offline}/anything'), isFalse);
      expect(showNoInternetBanner(isOnline: false, location: '${RouteNames.offline}?x=1'), isFalse);
    });

    test('kept on every other screen while disconnected', () {
      for (final loc in [RouteNames.home, RouteNames.settings, RouteNames.notifications, '/user/abc', '/marketplace/pack/1', '']) {
        expect(showNoInternetBanner(isOnline: false, location: loc), isTrue, reason: loc);
      }
    });

    test('a look-alike path is not exempt', () {
      expect(showNoInternetBanner(isOnline: false, location: '${RouteNames.offline}ish'), isTrue);
    });

    test('never shown while connected', () {
      for (final loc in [RouteNames.offline, RouteNames.home]) {
        expect(showNoInternetBanner(isOnline: true, location: loc), isFalse);
      }
    });
  });

  group('NoInternetBannerGate', () {
    testWidgets('follows both navigation and connectivity', (tester) async {
      final connectivity = _FakeConnectivity(false);
      final location = ValueNotifier<String>(RouteNames.home);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ConnectivityProvider(connectivityService: connectivity),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: NoInternetBannerGate(
              banner: _banner,
              routeChanges: location,
              currentLocation: () => location.value,
            ),
          ),
        ),
      );
      expect(find.text('NO_INTERNET_BANNER'), findsOneWidget, reason: 'offline on Home');

      location.value = RouteNames.offline;
      await tester.pump();
      expect(find.text('NO_INTERNET_BANNER'), findsNothing, reason: 'offline play');

      connectivity.set(true);
      await _settle(tester);
      connectivity.set(false);
      await _settle(tester);
      expect(find.text('NO_INTERNET_BANNER'), findsNothing, reason: 'still offline play after a flap');

      location.value = RouteNames.home;
      await tester.pump();
      expect(find.text('NO_INTERNET_BANNER'), findsOneWidget, reason: 'back on Home');

      connectivity.set(true);
      await _settle(tester);
      expect(find.text('NO_INTERNET_BANNER'), findsNothing, reason: 'connection restored');
    });
  });

  group('offline card suit', () {
    test('every game has its own stable glyph', () {
      expect(OfflineCardSuit.truth.glyph, '🤔');
      expect(OfflineCardSuit.dare.glyph, '🔥');
      expect(OfflineCardSuit.neverHaveIEver.glyph, '🍹');
      expect(OfflineCardSuit.meme.glyph, '😂');
      expect(OfflineCardSuit.values.map((s) => s.glyph), isNot(contains('🎲')));
    });

    test('suit does not depend on the language', () {
      // The old lookup searched the translated badge for English words; the
      // Arabic / French Never Have I Ever badge contains none of them.
      for (final code in ['en', 'ar', 'fr']) {
        final badge = lookupAppLocalizations(Locale(code)).offlineNeverHaveIEverBadge;
        expect(badge, isNotEmpty, reason: code);
      }
      expect(OfflineCardSuit.neverHaveIEver.glyph, '🍹');
    });

    test('every game card passes an explicit suit; nothing derives it from text', () {
      final src = File('lib/features/offline/presentation/screens/offline_play_screen.dart').readAsStringSync();
      expect(src.contains('_suitFor'), isFalse);
      expect(RegExp(r'_GameCard\(').allMatches(src).length, 4); // 3 call sites + constructor
      expect(RegExp(r'suit: OfflineCardSuit\.neverHaveIEver').hasMatch(src), isTrue);
      expect(RegExp(r'suit: OfflineCardSuit\.meme').hasMatch(src), isTrue);
      expect(RegExp(r'suit: isTruth \? OfflineCardSuit\.truth : OfflineCardSuit\.dare').hasMatch(src), isTrue);
    });
  });
}
