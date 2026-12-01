// Entitlement state must belong to the CURRENT viewer only.
//
// Race closed here: user A signs in → A's purchases request is in flight →
// A logs out → B signs in → B's request resolves → A's (slow) request
// resolves LAST. Before the guard in PackProvider._loadPurchased, A's paid
// packs became B's entitlements (isOwned / visibleToViewer → shown on
// profiles, Browse, etc.) for the rest of B's session.
import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jma3a/core/services/pack_sync_service.dart';
import 'package:jma3a/core/storage/local_storage_service.dart';
import 'package:jma3a/features/packs/data/pack_repository.dart';
import 'package:jma3a/features/packs/presentation/pack_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockPackSyncService extends Mock implements PackSyncService {}

PackEntity _pack(String id, {int priceMru = 0}) => PackEntity(
  id: id,
  creatorId: 'creator',
  titleJson: const {'en': 'Pack'},
  status: PackStatus.approved,
  gameType: 'truth_or_dare',
  language: 'en',
  priceMru: priceMru,
  cardCount: 20,
  avgRating: 0,
  totalRatings: 0,
  totalPurchases: 0,
  totalPlays: 0,
);

class _FakeRepo implements PackRepository {
  final purchased = <String, Completer<List<PackEntity>>>{};

  @override
  Future<List<PackEntity>> getMyPurchasedPacks(String userId) =>
      (purchased[userId] ??= Completer()).future;

  @override
  Future<List<PackPurchase>> getMyPurchaseRecords(String userId) async => const [];

  @override
  Future<List<PackEntity>> getMyCreatedPacks(String userId) async => const [];

  @override
  Future<List<PackCategory>> getCategories() async => const [];

  @override
  Future<List<PackEntity>> getFeaturedPacks({List<String> ownedPackIds = const []}) async => const [];

  @override
  Future<List<PackEntity>> getPromotedPacks({List<String> ownedPackIds = const []}) async => const [];

  @override
  Future<List<PackEntity>> browsePacks({
    String? gameType,
    String? categoryId,
    List<String> ownedPackIds = const [],
    String? language,
    String? query,
    String sortBy = 'avg_rating',
    int page = 0,
    int perPage = 20,
  }) async => const [];

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => dotenv.testLoad(fileInput: ''));

  late _FakeRepo repo;
  late PackProvider provider;
  final paidA = _pack('paid-of-A', priceMru: 500);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.instance.initialize();
    final sync = _MockPackSyncService();
    when(() => sync.sync(any())).thenAnswer((_) async {});
    repo = _FakeRepo();
    provider = PackProvider(packRepository: repo, packSyncService: sync);
  });

  test('a previous user\'s late purchases response never becomes the new viewer\'s', () async {
    provider.onAuthChanged('user-A');
    provider.onAuthChanged(null); // logout clears
    provider.onAuthChanged('user-B');

    repo.purchased['user-B']!.complete(const []);
    await pumpEventQueue();
    repo.purchased['user-A']!.complete([paidA]); // A's slow response lands last
    await pumpEventQueue();

    expect(provider.currentUserId, 'user-B');
    expect(provider.hasActivePurchase('paid-of-A'), isFalse);
    expect(provider.isOwned(paidA), isFalse);
    expect(provider.visibleToViewer([paidA, _pack('free')]).map((p) => p.id), ['free']);
  });

  test('logout clears entitlements; the same user\'s own response still applies', () async {
    provider.onAuthChanged('user-A');
    repo.purchased['user-A']!.complete(const []);
    await pumpEventQueue();
    provider.seedPurchasedPacksForTest([paidA]);
    expect(provider.isOwned(paidA), isTrue);

    provider.onAuthChanged(null);
    expect(provider.isOwned(paidA), isFalse, reason: 'cleared on logout');
    expect(provider.visibleToViewer([paidA]), isEmpty);
  });

  test('the signed-in viewer\'s own purchases are applied', () async {
    provider.onAuthChanged('user-B');
    repo.purchased['user-B']!.complete(const []);
    await pumpEventQueue();
    expect(provider.isOwned(paidA), isFalse);
  });
}
