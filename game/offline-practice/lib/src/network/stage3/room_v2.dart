import 'dart:typed_data';

import '../stage1_room.dart';
import '../../simulation/practice.dart';
import 'pose_authority.dart';

/// v2 receive-tick authority; alternating-owner diagnostic remains separate from final 1v1 rules.
class Stage3Room extends Stage1Room {
  Stage3Room(
    super.epoch,
    Uint8List asset, {
    super.canRecordScore,
    super.resetToSpawn,
    this.carryPose = false,
    this.dribble = false,
  }) : poses = [
         PoseAuthority(asset, smoothBody: carryPose),
         PoseAuthority(asset, smoothBody: carryPose),
       ] {
    for (var i = 0; i < 2; i++) {
      poses[i].advance(games[i], tick: 0, dt: 0, dx: 0, dz: 0, reset: true);
    }
  }
  final List<PoseAuthority> poses;
  final bool carryPose;
  final bool dribble;
  final List<Map<String, Object?>> _births = [];
  int revision = 0, birthId = 0;
  List<Map<String, Object?>> takeBirths() {
    final b = List.of(_births);
    _births.clear();
    return b;
  }

  @override
  String input(int slot, Object? raw) {
    if (raw is! Map) return 'invalid';
    if (raw['v'] != 2) return 'invalid';
    // Stage1 validates exact envelope/sequence/session first. Consume as keep to avoid its canonical release.
    final request = Map<Object?, Object?>.from(raw)..['v'] = 1;
    final op = request['op'];
    if (op == 'release') request['op'] = 'keep';
    final result = super.input(slot, request);
    if (result != 'accepted') return result;
    final g = games[slot], a = poses[slot];
    var applied = true;
    if (op == 'charge') a.charge(raw['seq'] as int);
    if (op == 'cancel' || op == 'dash') a.cancel();
    if (op == 'release') {
      applied = slot == owner && g.phase == PracticePhase.charging;
      if (applied) {
        // No resampling here: both hand and feet refer to the already committed state at receive tick T.
        final feet = a.current['feet'] as List<Object?>;
        if (feet[0] != g.player.x ||
            feet[1] != g.player.y ||
            feet[2] != g.player.z)
          throw StateError('Pose/feet tick mismatch');
        applied = g.release(displayedOrigin: a.hand);
        if (applied) {
          a.release(g);
          birthId++;
          revision++;
          final s = g.shot!;
          _births.add(
            sealed({
              'birthId': birthId,
              'inputSeq': raw['seq'],
              'poseTick': tick,
              'revision': revision,
              'owner': owner,
              'generation': a.generation,
              'chargeSeq': a.chargeSeq,
              'shotKey': '$epoch:$owner:${s.id}',
              'origin': xyz(s.origin),
              'velocity': xyz(s.velocity),
              'gravity': g.config.gravity,
              'feet': xyz(s.releaseFeet),
              'releasePlayerY': s.releasePlayerY,
              'points': s.pointValue,
              'frame': frame(),
            }),
          );
        }
      }
    }
    return peers[slot]!.result = applied ? 'accepted' : 'policy_rejected';
  }

  @override
  void advance(double dt) {
    final before = [for (final g in games) g.player],
        rounds = [for (final g in games) g.round];
    final previousTick = tick;
    super.advance(dt);
    if (tick == previousTick) return;
    revision = 0;
    for (var i = 0; i < 2; i++) {
      final g = games[i], a = poses[i];
      if (g.phase != PracticePhase.charging && a.action.charging) a.cancel();
      a.advance(
        g,
        tick: tick,
        dt: dt,
        dx: g.player.x - before[i].x,
        dz: g.player.z - before[i].z,
        reset: g.round != rounds[i],
        carry: carryPose && i == owner,
        dribble: dribble,
      );
    }
  }

  Map<String, Object?> frame() => sealed({
    ...super.snapshot(),
    'v': 2,
    'revision': revision,
    'birthCursor': birthId,
    'poseSchema': 1,
    'assetHash': stage3AssetHash,
    'poses': [for (final p in poses) p.current],
  });
  @override
  Map<String, Object?> snapshot() => frame();
}
