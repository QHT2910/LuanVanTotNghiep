import 'package:flutter_test/flutter_test.dart';
import 'package:offline_practice/src/network/local_match/match_clock.dart';

void main() {
  test('crossing at the exact deadline cannot record a score', () {
    var now = 0;
    final clock = MatchClock(() => now);
    clock.setReady(0, true, twoPresent: true);
    clock.setReady(1, true, twoPresent: true);
    now = clock.deadlineUs! - 1;
    final admitted = clock.sample();
    expect(clock.allowsPlay(admitted, [9, 3]), isTrue);
    expect(clock.recordScoreBeforeDeadline(), isTrue);
    now++;
    expect(clock.recordScoreBeforeDeadline(), isFalse);
    clock.afterStep(admitted, [9, 3]);
    expect(clock.allowsPlay(clock.sample(), [9, 3]), isFalse);
    expect(clock.snapshot(now)['reason'], 'deadline');
    expect(clock.snapshot(now)['finalScores'], [9, 3]);
  });
  test('two ready players start one 180 second deadline', () {
    var now = 1000;
    final clock = MatchClock(() => now);
    clock.setReady(0, true, twoPresent: true);
    expect(clock.phase, MatchPhase.lobby);
    clock.setReady(1, true, twoPresent: true);
    expect(clock.deadlineUs, 180001000);
    expect(clock.setReady(0, false, twoPresent: true), isFalse);
    now = clock.deadlineUs! - 1;
    expect(clock.allowsPlay(clock.sample(), [3, 3]), isTrue);
    expect(clock.snapshot(now)['remainingMs'], 1);
    now++;
    expect(clock.allowsPlay(clock.sample(), [3, 3]), isFalse);
    expect(clock.snapshot(now)['reason'], 'deadline');
    expect(clock.snapshot(now)['winner'], isNull);
    expect(clock.snapshot(now)['remainingMs'], 0);
  });

  test('a target crossing closes once and preserves time and scores', () {
    var now = 0;
    final clock = MatchClock(() => now);
    clock.setReady(0, true, twoPresent: true);
    clock.setReady(1, true, twoPresent: true);
    now = 1000000;
    final admitted = clock.sample();
    expect(clock.allowsPlay(admitted, [9, 2]), isTrue);
    final scores = [12, 2];
    clock.afterStep(admitted, scores);
    scores[1] = 12;
    now = 180000000;
    clock.disconnect(0, scores);
    final state = clock.snapshot(clock.sample());
    expect(state['reason'], 'target');
    expect(state['winner'], 0);
    expect(state['finalScores'], [12, 2]);
    expect(state['remainingMs'], 179000);
  });

  test('lobby departure clears readiness and in-game departure forfeits', () {
    final clock = MatchClock(() => 1000);
    clock.setReady(0, true, twoPresent: false);
    clock.disconnect(1, [0, 0]);
    clock.setReady(1, true, twoPresent: true);
    expect(clock.phase, MatchPhase.lobby);
    clock.setReady(0, true, twoPresent: true);
    clock.disconnect(0, [3, 0]);
    expect(clock.snapshot(clock.sample())['winner'], 1);
    expect(clock.snapshot(clock.sample())['reason'], 'disconnect');
  });
}
