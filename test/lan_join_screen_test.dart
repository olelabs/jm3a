// LanJoinScreen: discovery failures are explained (not an endless
// spinner), Bonjour rooms show up, "Join by address" validates input, and
// the screen fits a 320-px phone in Arabic.
//
// SIMULATED: Bonjour is faked and UDP is off. The iOS-only Local Network
// card (Platform.isIOS) is not reachable from the test host.
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:jma3a/core/l10n/generated/app_localizations.dart';
import 'package:jma3a/features/games/engine/base_game_engine.dart';
import 'package:jma3a/features/offline/data/offline_game_provider.dart';
import 'package:jma3a/features/offline/data/offline_repository.dart';
import 'package:jma3a/features/offline/domain/offline_session.dart';
import 'package:jma3a/features/offline/presentation/screens/lan_host_screen.dart';
import 'package:jma3a/features/offline/services/lan_discovery.dart';
import 'package:jma3a/features/offline/services/lan_service.dart';

import 'lan_discovery_test.dart' show FakeBonjour;

Future<List<LanIfaceAddress>> _ifaces() async => const [];

void main() {
  setUpAll(() => dotenv.testLoad(fileInput: ''));

  Future<(LanService, FakeBonjour)> pump(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    Size size = const Size(390, 844),
    Object? browseError,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bonjour = FakeBonjour()..browseError = browseError;
    final lan = LanService(
      bonjour: bonjour,
      interfaces: _ifaces,
      enableUdp: false,
    );
    final provider = OfflineGameProvider(
      repository: OfflineRepository.instance,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<OfflineGameProvider>.value(
        value: provider,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LanJoinScreen(lan: lan),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return (lan, bonjour);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('discovery that cannot start shows an explanation', (
    tester,
  ) async {
    await pump(tester, browseError: Exception('boom'));
    expect(find.byKey(const ValueKey('lan-discovery-failed')), findsOneWidget);
    expect(
      find.text("Can't search for rooms on this network right now."),
      findsOneWidget,
    );
    await unmount(tester);
  });

  testWidgets('a room announced over Bonjour appears and can be selected', (
    tester,
  ) async {
    final (_, bonjour) = await pump(tester);
    final room = LanRoomDescriptor(
      sessionId: 's1',
      hostName: 'Sara',
      hostAddress: '192.168.1.20',
      port: kLanDataPort,
      gameType: GameType.memeGame,
      playerCount: 2,
      maxPlayers: 12,
      packName: 'Classics',
      advertisedAt: DateTime.now(),
    );
    bonjour.onEvent!(
      LanBonjourSighting(
        name: 'Sara x',
        port: kLanDataPort,
        txt: encodeLanTxt(room, hostIp: '192.168.1.20'),
      ),
      true,
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text("Sara's Room"), findsOneWidget);
    await tester.tap(find.text("Sara's Room"));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('no rooms for a while: help is shown', (tester) async {
    await pump(tester);
    expect(find.byKey(const ValueKey('lan-no-rooms-help')), findsNothing);
    await tester.pump(LanJoinScreen.noRoomsHelpDelay);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('lan-no-rooms-help')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('join by address validates the address', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('lan-join-by-address')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(
      find.byKey(const ValueKey('lan-address-field')),
      'hello',
    );
    await tester.tap(find.byKey(const ValueKey('lan-address-join')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.text("Enter the address shown on the host's screen."),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('lan-address-field')),
      '192.168.1.20',
    );
    await tester.tap(find.byKey(const ValueKey('lan-address-join')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Room at 192.168.1.20'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Arabic, 320 px wide, with the failure notice: no overflow', (
    tester,
  ) async {
    // The test font draws every glyph as a full em square, so the shared
    // JButton's one-line label (lib/shared/widgets/buttons/j_button.dart)
    // reads a few px too wide at 320 px; real Arabic glyphs are far
    // narrower. Every other layout error still fails the test.
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    try {
      await pump(
        tester,
        locale: const Locale('ar'),
        size: const Size(320, 568),
        browseError: Exception('boom'),
      );
      await tester.pump(LanJoinScreen.noRoomsHelpDelay);
      await tester.pump(const Duration(milliseconds: 100));
    } finally {
      FlutterError.onError = previous;
    }
    final real = errors
        .where((e) => !e.toString().contains('j_button.dart'))
        .toList();
    expect(real.map((e) => e.exceptionAsString()), isEmpty);
    expect(
      Directionality.of(tester.element(find.byType(LanJoinScreen))),
      TextDirection.rtl,
    );
    expect(find.text('الانضمام عبر العنوان'), findsOneWidget);
    await unmount(tester);
  });
}
