// Notification settings: "Pack Access Ended" and "Access Level Ended" are no
// longer offered; every other setting row still renders and still saves.
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jma3a/core/l10n/generated/app_localizations.dart';
import 'package:jma3a/core/theme/app_theme.dart';
import 'package:jma3a/features/notifications/data/notification_repository.dart';
import 'package:jma3a/features/notifications/presentation/notification_provider.dart';
import 'package:jma3a/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:provider/provider.dart';

class _FakeRepo implements NotificationRepository {
  final saved = <(NotificationType, bool, bool)>[];

  @override
  Future<void> updatePreference({
    required String userId,
    required NotificationType type,
    required bool inApp,
    required bool push,
  }) async => saved.add((type, inApp, push));

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _Provider extends NotificationProvider {
  _Provider(NotificationRepository repo)
    : super(
        notificationRepository: repo,
        showLocalNotification: ({required title, required body, data}) async {},
      );

  @override
  void onUserLoggedIn(String userId) {}
}

void main() {
  setUpAll(() => dotenv.testLoad(fileInput: ''));

  Future<_FakeRepo> pump(WidgetTester tester, {Locale locale = const Locale('en')}) async {
    tester.view.physicalSize = const Size(1080, 12000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo();
    final provider = _Provider(repo)..onAuthChanged('u');
    await tester.pumpWidget(
      ChangeNotifierProvider<NotificationProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const NotificationPreferencesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('"Pack Access Ended" and "Access Level Ended" are not shown', (tester) async {
    await pump(tester);
    expect(find.text('Pack Access Ended'), findsNothing);
    expect(find.text('Access Level Ended'), findsNothing);
  });

  testWidgets('other settings still display', (tester) async {
    await pump(tester);
    for (final label in ['Friend Request', 'New Pack Added', 'Access Level Granted', 'Room Invite']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('removed in every supported language', (tester) async {
    for (final code in ['ar', 'fr']) {
      await pump(tester, locale: Locale(code));
      final l10n = lookupAppLocalizations(Locale(code));
      expect(find.text(l10n.notifTypePackExpired), findsNothing, reason: code);
      expect(find.text(l10n.notifTypeSubscriptionExpired), findsNothing, reason: code);
      expect(find.text(l10n.notifTypeFriendRequest), findsOneWidget, reason: code);
    }
  });

  testWidgets('a remaining toggle still saves', (tester) async {
    final repo = await pump(tester);
    final row = find.ancestor(of: find.text('Friend Request'), matching: find.byType(Row)).first;
    final switches = find.descendant(of: row, matching: find.byType(Switch));
    await tester.tap(switches.last); // push toggle
    await tester.pumpAndSettle();
    expect(repo.saved.single, (NotificationType.friendRequest, true, false));
  });

  test('the hidden set is exactly the documented one', () {
    expect(hiddenPreferenceTypes, {
      NotificationType.walletCredit,
      NotificationType.walletDebit,
      NotificationType.subscriptionExpiring2d,
      NotificationType.subscriptionExpiring1d,
      NotificationType.packSale,
      NotificationType.achievement,
      NotificationType.packExpired,
      NotificationType.subscriptionExpired,
    });
  });
}
