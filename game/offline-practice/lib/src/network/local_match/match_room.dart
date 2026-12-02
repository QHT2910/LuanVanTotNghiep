import 'dart:typed_data';

import '../stage3/room_v2.dart';
import 'match_clock.dart';

class LocalMatchRoom extends Stage3Room {
  LocalMatchRoom(String epoch, Uint8List asset, this.clock)
    : super(
        epoch,
        asset,
        canRecordScore: clock.recordScoreBeforeDeadline,
        carryPose: true,
        resetToSpawn: true,
        dribble: true,
      );

  final MatchClock clock;
  final _blockReadyAt = [0.0, 0.0];
  bool _frozen = false;

  List<int> get scores => [for (final game in games) game.score];
  int blockCount = 0;

  @override
  String input(int slot, Object? raw) {
    if (raw is! Map || raw['v'] != 2) return 'invalid';
    final op = raw['op'];
    final play = poll();
    if (op != 'ready' && op != 'block' && play) {
      return super.input(slot, raw);
    }

    final request = Map<Object?, Object?>.from(raw)..['v'] = 1;
    final value = request.remove('value');
    if (op == 'ready') {
      if (value is! bool) return 'invalid';
      request['op'] = 'keep';
    } else {
      if (raw.containsKey('value')) return 'invalid';
      if (op == 'block') request['op'] = 'keep';
    }
    final result = acceptInput(slot, request);
    if (result != 'accepted') return result;

    final accepted = switch (op) {
      'ready' => clock.setReady(slot, value as bool, twoPresent: ready),
      'block' => play && _block(slot),
      'keep' => true,
      _ => false,
    };
    return peers[slot]!.result = accepted ? 'accepted' : 'policy_rejected';
  }

  bool poll() {
    final play = clock.allowsPlay(clock.sample(), scores);
    _freezeIfFinished();
    return play;
  }

  @override
  void advance(double dt) {
    final now = clock.sample();
    if (clock.allowsPlay(now, scores)) {
      super.advance(dt);
      clock.afterStep(now, scores);
      clock.allowsPlay(clock.sample(), scores);
    }
    _freezeIfFinished();
  }

  void leave(int slot) {
    if (!peers.containsKey(slot)) return;
    clock.disconnect(slot, scores);
    peers.remove(slot);
    _freezeIfFinished();
    revision++;
  }

  void _freezeIfFinished() {
    if (_frozen || clock.phase != MatchPhase.finished) return;
    _frozen = true;
    revision++;
    for (final game in games) {
      game.setPaused(true);
    }
  }

  bool _block(int slot) {
    const radius = .85;
    const minHeight = 1.1;
    const maxHeight = 2.4;
    const cooldown = .6;
    final defender = games[slot];
    if (slot == owner ||
        defender.grounded ||
        defender.dashing ||
        defender.simulatedTime < _blockReadyAt[slot]) {
      return false;
    }
    _blockReadyAt[slot] = defender.simulatedTime + cooldown;
    final shooter = games[owner];
    final ball = shooter.ball, player = defender.player;
    final dx = ball.x - player.x,
        dy = ball.y - player.y,
        dz = ball.z - player.z;
    if (dx * dx + dz * dz > radius * radius ||
        dy < minHeight ||
        dy > maxHeight ||
        !shooter.stopFlyingForBlock()) {
      return false;
    }
    blockCount++;
    revision++;
    return true;
  }
}
