// Offline / local games must be reachable and behave the same whether the
// device is online or not.
//
// ROOT CAUSE of "I have to turn off the internet to play offline": the
// offline hub (/offline) was only ever entered through guest mode, and the
// usual way to land in guest mode was a cold start with no connection
// (session restore fails → Login → "Continue as guest"). Signed-in users
// had no entry point at all. Now the Rooms screen links to /offline, the
// hub works for signed-in users, and nothing in it reads connectivity.
//
// Uses the REAL AppRouter.createRouter (same harness as
// real_router_regression_test.dart). In tests the offline SQLite store is
// not open, so the hub renders its "no packs downloaded" state; LAN is
// available regardless.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jma3a/core/l10n/generated/app_localizations.dart';
import 'package:jma3a/core/providers/auth_provider.dart';
import 'package:jma3a/core/providers/connectivity_provider.dart';
import 'package:jma3a/core/router/app_router.dart';
import 'package:jma3a/core/router/route_names.dart';
import 'package:jma3a/core/services/connectivity_service.dart';
import 'package:jma3a/core/storage/local_storage_service.dart';
import 'package:jma3a/core/storage/secure_storage_service.dart';
import 'package:jma3a/core/theme/app_theme.dart';
import 'package:jma3a/features/auth/data/auth_repository.dart';
import 'package:jma3a/features/auth/domain/entities/user_entity.dart';
import 'package:jma3a/features/offline/presentation/screens/offline_game_screen.dart';
import 'package:jma3a/shared/widgets/cards/j_card.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockSecureStorageService extends Mock implements SecureStorageService {}

class _FakeConnectivity implements ConnectivityService {
  _FakeConnectivity(this._online);
  bool _online;
  final _ctrl = StreamController<bool>.broadcast();

  @override
  bool get isOnline => _online;

  @override
  Stream<bool> get connectivityStream => _ctrl.stream;

  void set(bool online) {
    _online = online;
    _ctrl.add(online);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

const _signedIn = UserEntity(
  id: 'u1',
  email: 'u1@example.com',
  username: 'u1',
  displayName: 'U One',
  age: 25,
  gender: 'male',
  hasPassword: true,
);

Session _session() => Session(
  accessToken: 'a',
  tokenType: 'bearer',
  refreshToken: 'r',
  user: User(
    id: _signedIn.id,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: DateTime(2026).toIso8601String(),
  ),
);

/// HomeShellScreen needs the full provider tree; this file only asserts on
/// the resolved route and the offline hub (see real_router_regression_test).
Future<void> _ignoringHomeShell(Future<void> Function() body) async {
  final original = FlutterError.onError;
  FlutterError.onError = (_) {};
  try {
    await body();
  } finally {
    FlutterError.onError = original;
  }
}

Future<(dynamic, _FakeConnectivity)> _pumpApp(
  WidgetTester tester, {
  required bool online,
  bool guest = false,
  Locale locale = const Locale('en'),
}) async {
  final repo = _MockAuthRepository();
  when(() => repo.authStateStream).thenAnswer((_) => const Stream.empty());
  when(() => repo.restoreSession()).thenAnswer(
    (_) async => guest ? (null, null) : (_session(), _signedIn),
  );
  final auth = AuthProvider(authRepository: repo, secureStorage: _MockSecureStorageService());
  await auth.initialize();
  if (guest) auth.enterGuestMode();
  final connectivity = _FakeConnectivity(online);
  final router = AppRouter.createRouter(auth);
  // Navigate before the first frame: the real redirect still decides
  // whether this session may stay on /offline (signed-in: yes; guest: yes),
  // without first building Home (which needs the full app services).
  router.go(RouteNames.offline);
  await _ignoringHomeShell(() async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider(create: (_) => ConnectivityProvider(connectivityService: connectivity)),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.light(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  return (router, connectivity);
}

void main() {
  setUpAll(() => dotenv.testLoad(fileInput: ''));
  setUp(() async {
    // The router's first redirect reads this (intro already seen), exactly
    // like real_router_regression_test.dart.
    SharedPreferences.setMockInitialValues({'has_seen_intro': true});
    await LocalStorageService.instance.initialize();
  });

  for (final online in [true, false]) {
    final state = online ? 'connected' : 'disconnected';

    testWidgets('signed-in user opens offline games while $state', (tester) async {
      final (router, _) = await _pumpApp(tester, online: online);
      expect(router.routerDelegate.currentConfiguration.uri.toString(), RouteNames.offline);
      expect(find.byType(OfflineGameScreen), findsOneWidget);
      expect(find.text('Pass & Play'), findsOneWidget);
      expect(find.text('LAN Multiplayer'), findsOneWidget);
      // Local-play marker, never a connectivity claim.
      expect(find.text('Local play'), findsOneWidget);
      expect(find.text('Offline'), findsNothing);
      expect(find.text('Online'), findsNothing);
    });

    testWidgets('LAN can be started while $state (not gated on internet)', (tester) async {
      await _pumpApp(tester, online: online);
      await tester.tap(find.text('LAN Multiplayer'));
      await tester.pumpAndSettle();
      expect(find.text('Join a room'), findsOneWidget);
      expect(find.text('Host a room'), findsOneWidget);
    });
  }

  testWidgets('connectivity changes while on the hub do not interrupt it', (tester) async {
    final (router, connectivity) = await _pumpApp(tester, online: true);
    connectivity.set(false);
    await tester.pumpAndSettle();
    connectivity.set(true);
    await tester.pumpAndSettle();
    connectivity.set(false);
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.toString(), RouteNames.offline);
    expect(find.byType(OfflineGameScreen), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Pass & Play'), findsOneWidget);
  });

  testWidgets('guest keeps the sign-in path; signed-in user is not told to sign in', (tester) async {
    final signIn = lookupAppLocalizations(const Locale('en')).signIn;
    await _pumpApp(tester, online: true, guest: true);
    expect(find.text(signIn), findsOneWidget);

    await _pumpApp(tester, online: true);
    expect(find.text(signIn), findsNothing);
    expect(
      find.text('No packs downloaded yet. Download packs from the Packs tab to play offline.'),
      findsWidgets,
    );
  });

  testWidgets('mode cards use the shared JCard (same design as online rooms)', (tester) async {
    await _pumpApp(tester, online: true);
    final modeCards = find.ancestor(of: find.text('Pass & Play'), matching: find.byType(JCard));
    expect(modeCards, findsOneWidget);
    expect(find.ancestor(of: find.text('LAN Multiplayer'), matching: find.byType(JCard)), findsOneWidget);
  });

  testWidgets('Arabic: hub is right-to-left and fully localized', (tester) async {
    await _pumpApp(tester, online: false, locale: const Locale('ar'));
    final l10n = lookupAppLocalizations(const Locale('ar'));
    expect(Directionality.of(tester.element(find.byType(OfflineGameScreen))), TextDirection.rtl);
    expect(find.text(l10n.offlinePlayTitle), findsOneWidget);
    expect(find.text(l10n.offlinePassAndPlay), findsOneWidget);
    expect(find.text(l10n.offlineLanMultiplayer), findsOneWidget);
    expect(find.text(l10n.offlineLocalPlayBadge), findsOneWidget);
    for (final english in ['Pass & Play', 'LAN Multiplayer', 'Local play', 'Offline', 'Online']) {
      expect(find.text(english), findsNothing, reason: english);
    }
    expect(tester.takeException(), isNull);
  });

  test('offline feature imports no network client (local play needs no internet)', () {
    final banned = RegExp(
      r'''import\s+'(package:supabase_flutter|package:dio|package:http/|package:connectivity_plus|[^']*core/network/|[^']*connectivity_(service|provider)\.dart|[^']*service_locator\.dart)''',
    );
    final offenders = <String>[];
    for (final f in Directory('lib/features/offline').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      for (final line in f.readAsLinesSync()) {
        if (line.trimLeft().startsWith('//')) continue;
        if (banned.hasMatch(line)) offenders.add('${f.path}: $line');
      }
    }
    expect(offenders, isEmpty);
  });

  test('every supported language has every offline string', () {
    final arb = {
      for (final l in ['en', 'ar', 'fr'])
        l: File('lib/core/l10n/app_$l.arb').readAsStringSync(),
    };
    final keys = RegExp(r'^\s*"((offline|roomsOfflineGames)\w*)"\s*:', multiLine: true)
        .allMatches(arb['en']!)
        .map((m) => m.group(1)!)
        .toSet();
    expect(keys.length, greaterThan(130));
    for (final l in ['ar', 'fr']) {
      final missing = keys.where((k) => !RegExp('^\\s*"$k"\\s*:', multiLine: true).hasMatch(arb[l]!)).toList();
      expect(missing, isEmpty, reason: l);
    }
  });
}
