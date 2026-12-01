// Profile packs are limited to packs the CURRENT VIEWER can use — free, or
// held under an active entitlement of the viewer — on every profile: the
// viewer's own, another user's, and Jma3a Official. The profile owner's
// purchases, ownership or creator status never grant visibility.
//
// Two layers apply the same rule (PackProvider.isOwned semantics):
//   * server side: PackRepository.getPublicPacksByCreator /
//     getMostPlayedPacksForUser add `.or(_usablePacksFilter(viewerIds))` to
//     the PostgREST query (viewer ids = the signed-in viewer's active
//     pack_purchases), so inaccessible rows are not returned;
//   * client side: PackProvider.visibleToViewer, used by profile_screen.dart
//     and user_profile_screen.dart for lists AND the pack-count stat.
import 'package:flutter_test/flutter_test.dart';
import 'package:jma3a/core/services/pack_sync_service.dart';
import 'package:jma3a/features/packs/data/pack_repository.dart';
import 'package:jma3a/features/packs/presentation/pack_provider.dart';
import 'package:mocktail/mocktail.dart';

class _MockPackSyncService extends Mock implements PackSyncService {}

class _UnimplementedPackRepository implements PackRepository {
  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

PackEntity _pack(String id, {int priceMru = 0, String creatorId = 'creator'}) =>
    PackEntity(
      id: id,
      creatorId: creatorId,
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

PackProvider _viewerWith(List<PackEntity> activeEntitlements) =>
    PackProvider(
      packRepository: _UnimplementedPackRepository(),
      packSyncService: _MockPackSyncService(),
    )..seedPurchasedPacksForTest(activeEntitlements);

void main() {
  final free = _pack('free');
  final paidOwnedByViewer = _pack('paid-viewer', priceMru: 500);
  final paidNotOwned = _pack('paid-other', priceMru: 500);

  group('viewer access decides visibility', () {
    test('free pack is visible to any viewer', () {
      expect(_viewerWith([]).visibleToViewer([free]), [free]);
    });

    test('paid pack the viewer is entitled to is visible', () {
      expect(
        _viewerWith([paidOwnedByViewer]).visibleToViewer([paidOwnedByViewer]),
        [paidOwnedByViewer],
      );
    });

    test('paid pack without viewer entitlement is not visible (no locked/preview entry)', () {
      final visible = _viewerWith([]).visibleToViewer([free, paidNotOwned]);
      expect(visible, [free]);
      expect(visible.any((p) => p.id == paidNotOwned.id), isFalse);
    });

    test("another user's profile: the OWNER's entitlement does not grant the viewer", () {
      // The profile owner bought / created paidNotOwned; only the viewer's
      // own entitlements are an input — the owner's are not consulted.
      final ownerCreated = _pack('owner-paid', priceMru: 300, creatorId: 'profile-owner');
      expect(_viewerWith([paidOwnedByViewer]).visibleToViewer([ownerCreated, free]), [free]);
    });

    test("viewer's OWN profile: creator status alone does not grant visibility", () {
      final myPaidCreation = _pack('my-paid', priceMru: 300, creatorId: 'viewer');
      expect(_viewerWith([]).visibleToViewer([myPaidCreation, free]), [free]);
      expect(
        _viewerWith([myPaidCreation]).visibleToViewer([myPaidCreation]),
        [myPaidCreation],
      );
    });

    test('Jma3a Official profile follows exactly the same rule', () {
      final officialFree = _pack('official-free', creatorId: 'jma3a-official');
      final officialPaid = _pack('official-paid', priceMru: 200, creatorId: 'jma3a-official');
      expect(_viewerWith([]).visibleToViewer([officialFree, officialPaid]), [officialFree]);
      expect(
        _viewerWith([officialPaid]).visibleToViewer([officialFree, officialPaid]),
        [officialFree, officialPaid],
      );
    });

    test('expired / revoked access: absent from active entitlements, so hidden', () {
      // getMyPurchasedPacks (and the repository's _viewerActivePackIds) only
      // return status = completed AND not expired; an expired or revoked
      // grant therefore never reaches the entitlement list.
      expect(_viewerWith([]).visibleToViewer([paidOwnedByViewer]), isEmpty);
    });
  });

  group('counts and empty states follow the filtered list', () {
    test('pack count equals the visible packs, so hidden packs leave no trace', () {
      final viewer = _viewerWith([paidOwnedByViewer]);
      final listed = [free, paidOwnedByViewer, paidNotOwned, _pack('paid-x', priceMru: 1)];
      expect(viewer.visibleToViewer(listed).length, 2);
    });

    test('only inaccessible packs → empty list (empty state shown, no section)', () {
      expect(_viewerWith([]).visibleToViewer([paidNotOwned]), isEmpty);
    });
  });

  group('no visibility leak between viewers', () {
    test('switching viewer recomputes visibility from the new viewer only', () {
      final provider = _viewerWith([paidOwnedByViewer]);
      expect(provider.visibleToViewer([paidOwnedByViewer]), [paidOwnedByViewer]);
      provider.seedPurchasedPacksForTest([]); // next viewer has no entitlements
      expect(provider.visibleToViewer([paidOwnedByViewer]), isEmpty);
    });
  });

  group('server-side query filter (same rule as browse/search)', () {
    test('viewer without entitlements: only free packs are requested', () {
      expect(PackRepository.usablePacksFilterForTest(const []), 'price_mru.eq.0');
    });

    test("viewer with entitlements: free OR the viewer's own pack ids", () {
      expect(
        PackRepository.usablePacksFilterForTest(const ['a', 'b']),
        'price_mru.eq.0,id.in.(a,b)',
      );
    });
  });
}
