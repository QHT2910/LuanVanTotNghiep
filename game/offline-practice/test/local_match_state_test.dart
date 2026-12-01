import 'package:flutter_test/flutter_test.dart';
import 'package:offline_practice/src/network/local_match/match_state.dart';

Map<String, Object?> state(
  String phase, [
  Map<String, Object?> overrides = const {},
]) => {
  'type': 'local_match_state',
  'epoch': 'e',
  'code': '123456',
  'blocks': 0,
  'phase': phase,
  'ready': [phase != 'lobby', phase != 'lobby'],
  'remainingMs': phase == 'lobby'
      ? 180000
      : phase == 'running'
      ? 1000
      : 0,
  'startedUs': phase == 'lobby' ? null : 1000,
  'deadlineUs': phase == 'lobby' ? null : 180001000,
  'finishedUs': phase == 'finished' ? 180001000 : null,
  'winner': null,
  'reason': phase == 'finished' ? 'deadline' : null,
  'finalScores': phase == 'finished' ? [0, 0] : null,
  ...overrides,
};

void main() {
  test('malformed HUD updates are rejected before applying state', () {
    final stream = MatchStateStream('e')..accept(state('lobby'));
    final malformed = [
      state('running', {
        'ready': [true, 'true'],
      }),
      state('running', {'blocks': -1}),
      state('running', {'deadlineUs': 180000000}),
      state('running', {'epoch': 'other'}),
      state('running', {'unknown': true}),
    ];
    for (final packet in malformed) {
      expect(() => stream.accept(packet), throwsFormatException);
    }
    final valid = stream.accept(state('running'));
    expect(valid['phase'], 'running');
    expect(() => (valid['ready'] as List)[0] = false, throwsUnsupportedError);
  });

  test('valid deadline result is immutable across subsequent packets', () {
    final stream = MatchStateStream('e')
      ..accept(state('running'))
      ..accept(state('finished'));
    expect(() => stream.accept(state('running')), throwsFormatException);
    expect(
      () => stream.accept(
        state('finished', {
          'finalScores': [1, 1],
        }),
      ),
      throwsFormatException,
    );
    expect(stream.accept(state('finished'))['finalScores'], [0, 0]);
  });
}
