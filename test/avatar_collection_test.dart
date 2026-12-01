// Jma3a avatar collection: 40 men + 40 women bundled SVG portraits, stored
// in profiles.avatar_config as {"preset": "<id>"} and rendered through the
// existing avatar surfaces (UserAvatar, ReactionDisplay, share card).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jma3a/Sticker.dart';
import 'package:jma3a/core/l10n/generated/app_localizations.dart';
import 'package:jma3a/core/providers/auth_provider.dart';
import 'package:jma3a/core/storage/secure_storage_service.dart';
import 'package:jma3a/core/theme/app_theme.dart';
import 'package:jma3a/features/auth/data/auth_repository.dart';
import 'package:jma3a/features/auth/domain/entities/user_entity.dart';
import 'package:jma3a/features/avatar/data/avatar_collection.dart';
import 'package:jma3a/features/avatar/presentation/avatar_collection_screen.dart';
import 'package:jma3a/features/avatar/presentation/avatar_creator_screen.dart';
import 'package:jma3a/features/avatar/presentation/collection_avatar_image.dart';
import 'package:jma3a/shared/widgets/cards/user_avatar.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockSecureStorageService extends Mock implements SecureStorageService {}

const _premiumUser = UserEntity(
  id: 'u1',
  email: 'u1@example.com',
  username: 'u1',
  displayName: 'U One',
  age: 25,
  gender: 'female',
  hasPassword: true,
  isPremium: true,
);

Future<AuthProvider> _auth(UserEntity user) async {
  final repo = _MockAuthRepository();
  when(() => repo.authStateStream).thenAnswer((_) => const Stream.empty());
  when(() => repo.restoreSession()).thenAnswer(
    (_) async => (
      Session(
        accessToken: 'a',
        tokenType: 'bearer',
        refreshToken: 'r',
        user: User(
          id: user.id,
          appMetadata: const {},
          userMetadata: const {},
          aud: 'authenticated',
          createdAt: DateTime(2026).toIso8601String(),
        ),
      ),
      user,
    ),
  );
  final auth = AuthProvider(authRepository: repo, secureStorage: _MockSecureStorageService());
  await auth.initialize();
  return auth;
}

Widget _app(Widget child, {AuthProvider? auth, Locale locale = const Locale('en')}) {
  final app = MaterialApp(
    theme: AppTheme.light(),
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );
  return auth == null ? app : ChangeNotifierProvider<AuthProvider>.value(value: auth, child: app);
}

void main() {
  setUpAll(() => dotenv.testLoad(fileInput: ''));

  group('collection contents and assets', () {
    test('40 men and 40 women with predictable, unique ids', () {
      expect(AvatarCollection.men, hasLength(40));
      expect(AvatarCollection.women, hasLength(40));
      expect(AvatarCollection.men.first.id, 'male_001');
      expect(AvatarCollection.men.last.id, 'male_040');
      expect(AvatarCollection.women.first.id, 'female_001');
      expect(AvatarCollection.women.last.id, 'female_040');
      final ids = AvatarCollection.all.map((p) => p.id).toList();
      expect(ids.toSet(), hasLength(80));
      expect(AvatarCollection.men.every((p) => p.gender == AvatarCollectionGender.men), isTrue);
      expect(AvatarCollection.women.every((p) => p.gender == AvatarCollectionGender.women), isTrue);
    });

    test('every avatar has exactly one bundled SVG, and the folder is registered', () {
      final files = Directory('assets/avatars')
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .toSet();
      expect(files, AvatarCollection.all.map((p) => '${p.id}.svg').toSet());
      expect(File('pubspec.yaml').readAsStringSync(), contains('    - assets/avatars/'));
    });

    test('every SVG is a clean 512x512 portrait the app renderer supports', () {
      for (final p in AvatarCollection.all) {
        final svg = File(p.assetPath).readAsStringSync();
        expect(svg, startsWith('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512"'), reason: p.id);
        // transparent: no full-canvas background shape
        expect(svg.contains('width="512" height="512" fill'), isFalse, reason: p.id);
        // no text, logos, embedded images or remote references
        for (final banned in ['<text', '<image', 'xlink:href', 'href="http', 'url(http']) {
          expect(svg.contains(banned), isFalse, reason: '${p.id}: $banned');
        }
        // vector_graphics_compiler ignores patternTransform
        expect(svg.contains('patternTransform'), isFalse, reason: p.id);
        expect(svg.length, lessThan(16 * 1024), reason: p.id);
      }
    });

    test('catalogue describes every avatar with the requested fields', () {
      final cat = (jsonDecode(File('tool/avatars/catalog.json').readAsStringSync()) as List)
          .cast<Map<String, dynamic>>();
      expect(cat.map((e) => e['id']).toList(), AvatarCollection.all.map((p) => p.id).toList());
      for (final e in cat) {
        for (final k in ['id', 'gender', 'name', 'clothing', 'skin_tone', 'hair_or_hijab', 'facial_features', 'file_svg', 'file_png']) {
          expect((e[k] as String).trim(), isNotEmpty, reason: '${e['id']}.$k');
        }
        expect(e['file_svg'], '${e['id']}.svg');
        expect(e['file_png'], '${e['id']}.png');
        expect(e['gender'], (e['id'] as String).startsWith('female_') ? 'women' : 'men');
      }
      final traditionalMen = cat.where((e) => e['gender'] == 'men' && e['style'] == 'traditional').length;
      final traditionalWomen = cat.where((e) => e['gender'] == 'women' && e['style'] == 'traditional').length;
      expect(traditionalMen, greaterThanOrEqualTo(15));
      expect(traditionalWomen, greaterThanOrEqualTo(15));
    });
  });

  group('stored format', () {
    test('a preset round-trips through avatar_config', () {
      final cfg = AvatarCollection.configFor('female_012');
      expect(cfg, {'preset': 'female_012'});
      expect(AvatarCollection.presetIdFrom(cfg), 'female_012');
      expect(AvatarCollection.genderOf('female_012'), AvatarCollectionGender.women);
      expect(AvatarCollection.genderOf('male_040'), AvatarCollectionGender.men);
    });

    test('builder configs, unknown ids and junk are not presets', () {
      expect(AvatarCollection.presetIdFrom(null), isNull);
      expect(AvatarCollection.isPresetConfig(const AvatarConfig().toMap()), isFalse);
      expect(AvatarCollection.isPresetConfig(const {'preset': 'male_999'}), isTrue);
      expect(AvatarCollection.presetIdFrom(const {}), isNull);
      expect(AvatarCollection.presetIdFrom(const AvatarConfig().toMap()), isNull);
      for (final bad in ['male_000', 'male_041', 'female_999', 'male_1', 'robot', '../x', 42]) {
        expect(AvatarCollection.presetIdFrom({'preset': bad}), isNull, reason: '$bad');
      }
    });
  });

  group('display', () {
    testWidgets('UserAvatar draws a premium user\'s collection avatar', (tester) async {
      await tester.pumpWidget(_app(const UserAvatar(
        size: 48,
        displayName: 'Zed',
        isPremium: true,
        avatarConfig: {'preset': 'male_007'},
      )));
      final img = tester.widget<CollectionAvatarImage>(find.byType(CollectionAvatarImage));
      expect(img.presetId, 'male_007');
      expect(find.byType(SvgPicture), findsOneWidget);
    });

    testWidgets('same premium gate as builder avatars: non-premium falls back', (tester) async {
      await tester.pumpWidget(_app(const UserAvatar(
        size: 48,
        displayName: 'Zed',
        avatarConfig: {'preset': 'male_007'},
      )));
      expect(find.byType(CollectionAvatarImage), findsNothing);
      expect(find.text('Z'), findsOneWidget);
    });

    testWidgets('an unknown preset id falls back instead of a broken image', (tester) async {
      await tester.pumpWidget(_app(const UserAvatar(
        size: 48,
        displayName: 'Zed',
        isPremium: true,
        avatarConfig: {'preset': 'male_999'},
        avatarUrl: null,
      )));
      expect(find.byType(CollectionAvatarImage), findsNothing);
      // never re-read as builder traits (that would fetch a default avataaars face)
      expect(find.byType(SvgPicture), findsNothing);
      expect(find.text('Z'), findsOneWidget);
    });

    testWidgets('an unknown preset reaction falls back to the emoji', (tester) async {
      await tester.pumpWidget(_app(const ReactionDisplay(
        value: '${AvatarConfig.reactionPrefix}laugh',
        avatarConfig: {'preset': 'male_999'},
      )));
      expect(find.byType(SvgPicture), findsNothing);
      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('avatar reactions show the collection portrait', (tester) async {
      await tester.pumpWidget(_app(const ReactionDisplay(
        value: '${AvatarConfig.reactionPrefix}laugh',
        avatarConfig: {'preset': 'female_003'},
      )));
      expect(tester.widget<CollectionAvatarImage>(find.byType(CollectionAvatarImage)).presetId, 'female_003');
    });
  });

  group('saving', () {
    late List<Map<String, dynamic>> writes;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      writes = [];
      AvatarService.instance.debugReset();
      AvatarService.debugProfileWriter = (cfg) async => writes.add(cfg);
    });
    tearDown(() => AvatarService.debugProfileWriter = null);

    test('writes {"preset": id} to the profile and remembers it', () async {
      expect(await AvatarService.instance.savePreset('female_021'), isTrue);
      expect(writes, [
        {'preset': 'female_021'},
      ]);
      expect(AvatarService.instance.presetId, 'female_021');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('avatar_collection_preset_v1'), 'female_021');
    });

    test('shares the builder\'s 24h cooldown', () async {
      expect(await AvatarService.instance.savePreset('male_002'), isTrue);
      expect(AvatarService.instance.canSave, isFalse);
      expect(await AvatarService.instance.savePreset('male_003'), isFalse);
      expect(writes, hasLength(1));
      expect(AvatarService.instance.presetId, 'male_002');
    });

    test('a failed profile write changes nothing locally', () async {
      AvatarService.debugProfileWriter = (_) async => throw Exception('offline');
      expect(await AvatarService.instance.savePreset('male_002'), isFalse);
      expect(AvatarService.instance.presetId, isNull);
      expect(AvatarService.instance.canSave, isTrue);
    });

    test('unknown ids are rejected before any write', () async {
      expect(await AvatarService.instance.savePreset('male_041'), isFalse);
      expect(writes, isEmpty);
    });
  });

  group('picker screen', () {
    late List<Map<String, dynamic>> writes;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      writes = [];
      AvatarService.instance.debugReset();
      AvatarService.debugProfileWriter = (cfg) async => writes.add(cfg);
    });
    tearDown(() => AvatarService.debugProfileWriter = null);

    for (final code in ['en', 'ar', 'fr']) {
      testWidgets('tabs, grid and button are translated ($code)', (tester) async {
        final auth = await _auth(_premiumUser);
        await tester.pumpWidget(_app(const AvatarCollectionScreen(), auth: auth, locale: Locale(code)));
        await tester.pump();
        final l10n = lookupAppLocalizations(Locale(code));
        expect(find.text(l10n.avatarCollectionTitle), findsOneWidget);
        expect(find.text(l10n.avatarCollectionMen), findsOneWidget);
        expect(find.text(l10n.avatarCollectionWomen), findsOneWidget);
        expect(find.text(l10n.avatarCollectionConfirm), findsOneWidget);
        if (code == 'ar') {
          expect(Directionality.of(tester.element(find.byType(AvatarCollectionScreen))), TextDirection.rtl);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('pick → confirm saves, updates the signed-in profile and closes', (tester) async {
      final auth = await _auth(_premiumUser);
      await tester.pumpWidget(_app(const AvatarCollectionScreen(), auth: auth));
      await tester.pump();

      FilledButton confirm() => tester.widget<FilledButton>(find.byKey(const Key('avatar-collection-confirm')));
      expect(confirm().onPressed, isNull, reason: 'nothing picked yet');
      expect(find.byKey(const Key('avatar-tile-male_001')), findsOneWidget);
      expect(find.byKey(const Key('avatar-tile-female_001')), findsNothing);

      await tester.tap(find.text('Women'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('avatar-tile-female_002')));
      await tester.pump();
      expect(confirm().onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('avatar-collection-confirm')));
      await tester.pump();
      await tester.pump();
      expect(writes, [
        {'preset': 'female_002'},
      ]);
      expect(auth.currentUser!.avatarConfig, {'preset': 'female_002'});
      expect(find.text('Avatar saved! ✦'), findsOneWidget);
    });

    testWidgets('opens on the saved avatar\'s tab with it marked', (tester) async {
      final auth = await _auth(_premiumUser.copyWith(avatarConfig: const {'preset': 'female_005'}));
      await tester.pumpWidget(_app(const AvatarCollectionScreen(), auth: auth));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('avatar-tile-female_005')), findsOneWidget);
      expect(find.byKey(const Key('avatar-tile-male_001')), findsNothing);
      final confirm = tester.widget<FilledButton>(find.byKey(const Key('avatar-collection-confirm')));
      expect(confirm.onPressed, isNull, reason: 'already the current avatar');
    });

    testWidgets('cooldown blocks the save with the existing notice', (tester) async {
      final auth = await _auth(_premiumUser);
      expect(await AvatarService.instance.savePreset('male_005'), isTrue);
      writes.clear();
      await tester.pumpWidget(_app(const AvatarCollectionScreen(), auth: auth));
      await tester.pump();
      await tester.tap(find.byKey(const Key('avatar-tile-male_001')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('avatar-collection-confirm')));
      await tester.pump();
      expect(writes, isEmpty);
      expect(find.textContaining('You can update your avatar again in'), findsOneWidget);
    });

    testWidgets('a failed save keeps the screen open and says so', (tester) async {
      AvatarService.debugProfileWriter = (_) async => throw Exception('offline');
      final auth = await _auth(_premiumUser);
      await tester.pumpWidget(_app(const AvatarCollectionScreen(), auth: auth));
      await tester.pump();
      await tester.tap(find.byKey(const Key('avatar-tile-male_010')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('avatar-collection-confirm')));
      await tester.pump();
      await tester.pump();
      expect(find.text('Could not save right now.'), findsOneWidget);
      expect(auth.currentUser!.avatarConfig, isNull);
      expect(find.byType(AvatarCollectionScreen), findsOneWidget);
    });
  });

  test('every language has the collection strings', () {
    for (final code in ['en', 'ar', 'fr']) {
      final arb = jsonDecode(File('lib/core/l10n/app_$code.arb').readAsStringSync()) as Map<String, dynamic>;
      for (final k in [
        'avatarCollectionTitle',
        'avatarCollectionHint',
        'avatarCollectionMen',
        'avatarCollectionWomen',
        'avatarCollectionConfirm',
        'avatarCollectionCurrent',
        'avatarCollectionItemLabel',
      ]) {
        expect((arb[k] as String?)?.trim(), isNotEmpty, reason: '$code.$k');
      }
    }
  });
}
