import 'match_clock.dart';

/// Validates one room's authoritative HUD stream before publishing any state.
class MatchStateStream {
  MatchStateStream(this.epoch);

  final String epoch;
  Map<String, Object?>? _last;

  Map<String, Object?> accept(Map<String, Object?> packet) {
    const keys = {
      'type',
      'epoch',
      'code',
      'blocks',
      'phase',
      'ready',
      'remainingMs',
      'startedUs',
      'deadlineUs',
      'finishedUs',
      'winner',
      'reason',
      'finalScores',
    };
    final code = packet['code'], phase = packet['phase'];
    final ready = packet['ready'], blocks = packet['blocks'];
    final remaining = packet['remainingMs'], started = packet['startedUs'];
    final deadline = packet['deadlineUs'], finished = packet['finishedUs'];
    final score = packet['finalScores'], reason = packet['reason'];
    final winner = packet['winner'];
    if (packet.length != keys.length ||
        !packet.keys.every(keys.contains) ||
        packet['type'] != 'local_match_state' ||
        packet['epoch'] != epoch ||
        code is! String ||
        !RegExp(r'^\d{6}$').hasMatch(code) ||
        !{'lobby', 'running', 'finished'}.contains(phase) ||
        ready is! List ||
        ready.length != 2 ||
        ready.any((v) => v is! bool) ||
        blocks is! int ||
        blocks < 0 ||
        remaining is! int ||
        remaining < 0 ||
        remaining > 180000) {
      throw const FormatException('match state schema');
    }
    if (phase == 'lobby') {
      if (blocks != 0 ||
          remaining != 180000 ||
          started != null ||
          deadline != null) {
        throw const FormatException('match lobby state');
      }
    } else if (!ready.every((v) => v == true) ||
        started is! int ||
        started < 0 ||
        deadline != started + MatchClock.durationUs) {
      throw const FormatException('match clock or readiness');
    }
    if (phase == 'finished') {
      if (score is! List ||
          score.length != 2 ||
          score.any((v) => v is! int || v < 0) ||
          finished is! int ||
          finished < (started as int) ||
          finished > (deadline as int) ||
          winner != null && (winner is! int || winner < 0 || winner > 1) ||
          remaining != (deadline - finished + 999) ~/ 1000) {
        throw const FormatException('match result');
      }
      final expectedWinner = score[0] == score[1]
          ? null
          : (score[0] as int) > (score[1] as int)
          ? 0
          : 1;
      final reachedTarget = score.any(
        (v) => (v as int) >= MatchClock.targetScore,
      );
      final validReason = switch (reason) {
        'deadline' =>
          finished == deadline && !reachedTarget && winner == expectedWinner,
        'target' =>
          finished < deadline &&
              reachedTarget &&
              winner == expectedWinner &&
              winner != null,
        'disconnect' => finished < deadline && !reachedTarget && winner != null,
        _ => false,
      };
      if (!validReason) throw const FormatException('match end reason');
    } else if (finished != null ||
        reason != null ||
        winner != null ||
        score != null) {
      throw const FormatException('premature match result');
    }
    final last = _last;
    if (last != null &&
        (code != last['code'] ||
            remaining > (last['remainingMs'] as int) ||
            blocks < (last['blocks'] as int) ||
            last['phase'] != 'lobby' &&
                (phase == 'lobby' ||
                    started != last['startedUs'] ||
                    deadline != last['deadlineUs']) ||
            last['phase'] == 'finished' &&
                (phase != 'finished' ||
                    finished != last['finishedUs'] ||
                    winner != last['winner'] ||
                    reason != last['reason'] ||
                    blocks != last['blocks'] ||
                    !_sameScores(score, last['finalScores'])))) {
      throw const FormatException('match state regression');
    }
    final next = Map<String, Object?>.unmodifiable({
      ...packet,
      'ready': List<bool>.unmodifiable(ready.cast<bool>()),
      if (score is List)
        'finalScores': List<int>.unmodifiable(score.cast<int>()),
    });
    return _last = next;
  }

  bool _sameScores(Object? a, Object? b) =>
      a is List && b is List && a[0] == b[0] && a[1] == b[1];
}
