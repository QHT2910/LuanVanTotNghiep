enum MatchPhase { lobby, running, finished }

enum MatchEnd { target, deadline, disconnect }

/// The server samples time once for each synchronous input or simulation step.
class MatchClock {
  MatchClock(this._readMicroseconds);

  static const durationUs = 180000000;
  static const targetScore = 11;

  final int Function() _readMicroseconds;
  final _ready = [false, false];
  MatchPhase _phase = MatchPhase.lobby;
  MatchEnd? _reason;
  int? _startedUs, _finishedUs, _winner;
  int _lastSample = -1;
  int? _scoreSample;
  List<int>? _finalScores;

  MatchPhase get phase => _phase;

  int sample() {
    final now = _readMicroseconds();
    if (now < 0 || now < _lastSample) {
      throw StateError('Match clock must be monotonic');
    }
    return _lastSample = now;
  }

  int? get deadlineUs => _startedUs == null ? null : _startedUs! + durationUs;

  bool setReady(int slot, bool value, {required bool twoPresent}) {
    RangeError.checkValidIndex(slot, _ready);
    if (_phase != MatchPhase.lobby) return false;
    _ready[slot] = value;
    if (twoPresent && _ready.every((ready) => ready)) {
      _startedUs = sample();
      _phase = MatchPhase.running;
    }
    return true;
  }

  /// Call before performing any gameplay mutation at [now].
  bool allowsPlay(int now, List<int> scores) {
    if (_phase != MatchPhase.running) return false;
    if (now < deadlineUs!) return true;
    _finish(MatchEnd.deadline, scores, deadlineUs!);
    return false;
  }

  /// Record the server clock at the scoring event itself, before mutation.
  bool recordScoreBeforeDeadline() {
    if (_phase != MatchPhase.running) return false;
    final now = sample();
    if (now >= deadlineUs!) return false;
    _scoreSample = now;
    return true;
  }

  void afterStep(int admittedAt, List<int> scores) {
    if (_phase != MatchPhase.running) return;
    if (admittedAt >= deadlineUs!) {
      throw StateError('An expired simulation step was not admitted');
    }
    if (scores.any((score) => score >= targetScore)) {
      _finish(MatchEnd.target, scores, _scoreSample ?? admittedAt);
    }
  }

  void disconnect(int slot, List<int> scores) {
    RangeError.checkValidIndex(slot, _ready);
    if (_phase == MatchPhase.lobby) {
      _ready.fillRange(0, _ready.length, false);
      return;
    }
    final now = sample();
    if (allowsPlay(now, scores)) {
      _finish(MatchEnd.disconnect, scores, now, forcedWinner: 1 - slot);
    }
  }

  void _finish(
    MatchEnd reason,
    List<int> scores,
    int now, {
    int? forcedWinner,
  }) {
    if (scores.length != 2 || scores.any((score) => score < 0)) {
      throw ArgumentError.value(scores, 'scores', 'Expected two scores');
    }
    _phase = MatchPhase.finished;
    _reason = reason;
    _finishedUs = now;
    _finalScores = List.unmodifiable(scores);
    _winner = forcedWinner;
    if (_winner == null && scores[0] != scores[1]) {
      _winner = scores[0] > scores[1] ? 0 : 1;
    }
  }

  Map<String, Object?> snapshot(int now) {
    final deadline = deadlineUs;
    final remainingUs = deadline == null
        ? durationUs
        : (deadline - (_finishedUs ?? now)).clamp(0, durationUs);
    return {
      'phase': _phase.name,
      'ready': List<bool>.unmodifiable(_ready),
      'remainingMs': (remainingUs + 999) ~/ 1000,
      'startedUs': _startedUs,
      'deadlineUs': deadline,
      'finishedUs': _finishedUs,
      'winner': _winner,
      'reason': _reason?.name,
      'finalScores': _finalScores,
    };
  }
}
