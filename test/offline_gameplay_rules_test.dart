// Offline game rules added/fixed in the offline audit, run against the real
// (shared) engines:
//
// * NHIE ends cleanly when its deck runs out before the round limit
//   (offlineDeckExhausted) — ToD and Meme already did.
// * A game whose deck has nothing playable for the chosen settings fails
//   up front (offlineHasOpeningCard) instead of opening on an empty card.
// * LAN host: a seated player who dropped out mid-game does not stall the
//   round (settleDisconnectedPlayers).
import 'package:flutter_test/flutter_test.dart';
import 'package:jma3a/features/games/engine/base_game_engine.dart';
import 'package:jma3a/features/games/meme_game/meme_game_engine.dart';
import 'package:jma3a/features/games/never_have_i_ever/never_have_i_ever_engine.dart';
import 'package:jma3a/features/games/truth_or_dare/truth_or_dare_engine.dart';
import 'package:jma3a/features/offline/data/offline_game_provider.dart';

GameConfig cfg({int rounds = 10, bool spicy = false}) => GameConfig(
  maxRounds: rounds,
  turnTimerSeconds: 0,
  allowSkip: true,
  allowSpicy: spicy,
);

List<NhieCard> nhie(int n, {String difficulty = 'mild'}) => [
  for (var i = 0; i < n; i++)
    NhieCard(id: 'n$i', content: 'card $i', difficulty: difficulty),
];

int get ts => DateTime.now().millisecondsSinceEpoch;

void main() {
  group('Never Have I Ever deck exhaustion', () {
    test('3 cards, 10 rounds: the game ends after the third card', () {
      final e = NeverHaveIEverEngine(cfg(), cards: nhie(3))..init(['a', 'b']);
      var rounds = 1;
      while (!offlineDeckExhausted(e.currentState) && !e.isGameOver) {
        e.advanceTurn();
        rounds++;
        if (offlineDeckExhausted(e.currentState)) e.forceEnd();
      }
      expect(e.isGameOver, isTrue);
      expect(rounds, 4, reason: '3 cards played, then the deck was empty');
      expect(e.currentState.history, hasLength(3));
    });

    test('a full deck reaches the round limit normally', () {
      final e = NeverHaveIEverEngine(cfg(rounds: 3), cards: nhie(10))
        ..init(['a', 'b']);
      for (var i = 0; i < 3; i++) {
        expect(offlineDeckExhausted(e.currentState), isFalse);
        e.advanceTurn();
      }
      expect(e.isGameOver, isTrue);
      expect(offlineDeckExhausted(e.currentState), isFalse);
    });
  });

  group('opening card', () {
    test('all-spicy NHIE pack with spicy off has nothing to play', () {
      final e = NeverHaveIEverEngine(
        cfg(),
        cards: nhie(5, difficulty: 'spicy'),
      )..init(['a']);
      expect(offlineHasOpeningCard(e.currentState), isFalse);
      final on = NeverHaveIEverEngine(
        cfg(spicy: true),
        cards: nhie(5, difficulty: 'spicy'),
      )..init(['a']);
      expect(offlineHasOpeningCard(on.currentState), isTrue);
    });

    test('empty Meme deck has nothing to play', () {
      final e = MemeGameEngine(cfg(), prompts: const [])..init(['a', 'b']);
      expect(offlineHasOpeningCard(e.currentState), isFalse);
    });

    test('Truth or Dare draws on choice, so it always opens', () {
      final e = TruthOrDareEngine(cfg(), cards: const [])
        ..init(playerOrder: ['a', 'b']);
      expect(offlineHasOpeningCard(e.currentState), isTrue);
    });
  });

  group('LAN: a player drops out mid-game', () {
    MemeGameEngine meme() => MemeGameEngine(
      cfg(),
      prompts: [for (var i = 0; i < 5; i++) MemePrompt(id: 'p$i', caption: 'c$i')],
    )..init(['host', 'a', 'gone']);

    test('Meme submissions close once every connected player submitted', () {
      final e = meme();
      e.handleEvent(
        MemeSubmitEvent(userId: 'host', ts: ts, caption: '', stickerChoice: 's1'),
      );
      // Still waiting on a connected player: nothing to settle.
      expect(
        settleDisconnectedPlayers(e, gone: {'gone'}, hostId: 'host'),
        isFalse,
      );
      e.handleEvent(
        MemeSubmitEvent(userId: 'a', ts: ts, caption: '', stickerChoice: 's2'),
      );
      expect(
        settleDisconnectedPlayers(e, gone: {'gone'}, hostId: 'host'),
        isTrue,
      );
      final s = e.currentState;
      expect(s.phase, MemePhase.voting);
      expect(s.passes, contains('gone'), reason: 'their vote is a pass');
    });

    test('Meme voting completes without the gone player', () {
      final e = meme();
      for (final id in ['host', 'a', 'gone']) {
        e.handleEvent(
          MemeSubmitEvent(userId: id, ts: ts, caption: '', stickerChoice: id),
        );
      }
      expect(e.currentState.phase, MemePhase.voting);
      e.handleEvent(MemeVoteEvent(userId: 'host', ts: ts, targetUserId: 'a'));
      e.handleEvent(MemeVoteEvent(userId: 'a', ts: ts, targetUserId: 'host'));
      expect(e.currentState.phase, MemePhase.voting);
      settleDisconnectedPlayers(e, gone: {'gone'}, hostId: 'host');
      expect(e.currentState.phase, MemePhase.results);
      expect(e.currentState.scores['host'], 1);
      expect(e.currentState.scores['a'], 1);
    });

    test("Truth or Dare skips the gone player's turn", () {
      final e = TruthOrDareEngine(cfg(), cards: const [])
        ..init(playerOrder: ['host', 'gone', 'b']);
      expect(e.currentState.currentPlayerId, 'host');
      e.advanceTurn(); // gone's turn
      expect(
        settleDisconnectedPlayers(e, gone: {'gone'}, hostId: 'host'),
        isTrue,
      );
      expect(e.currentState.currentPlayerId, 'b');
    });

    test('Truth or Dare with everyone but the host gone does not loop', () {
      final e = TruthOrDareEngine(cfg(rounds: 50), cards: const [])
        ..init(playerOrder: ['host', 'g1', 'g2']);
      e.advanceTurn();
      settleDisconnectedPlayers(e, gone: {'g1', 'g2'}, hostId: 'host');
      expect(e.currentState.currentPlayerId, 'host');
    });

    test('nobody gone: nothing changes', () {
      final e = meme();
      expect(
        settleDisconnectedPlayers(e, gone: const {}, hostId: 'host'),
        isFalse,
      );
    });
  });
}
