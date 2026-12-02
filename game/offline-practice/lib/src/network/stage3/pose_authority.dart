import 'dart:math' as math;
import 'dart:typed_data';

import '../../../diagnostics/hand_cpu.dart';
import '../../presentation/actor_motion.dart';
import '../../presentation/shot_pose_clock.dart';
import '../../simulation/practice.dart';

const stage3AssetHash =
    '87d9b9a6d5a3e2bd89621972c38196aadb52638b91bff21eda685f5e488741ba';
Object? immutableJson(Object? value) {
  if (value is Map<String, Object?>)
    return Map<String, Object?>.unmodifiable(
      value.map((k, v) => MapEntry(k, immutableJson(v))),
    );
  if (value is List)
    return List<Object?>.unmodifiable(value.map(immutableJson));
  return value;
}

Map<String, Object?> sealed(Map<String, Object?> value) =>
    immutableJson(value) as Map<String, Object?>;
List<double> xyz(V3 p) => [p.x, p.y, p.z];

/// One mutable sampler per server actor. current is a committed sample, never a getter that advances time.
class PoseAuthority {
  PoseAuthority(Uint8List asset, {this.smoothBody = false})
    : cpu = HandCpu(asset);
  final bool smoothBody;
  final HandCpu cpu;
  final action = ShotPoseClock();
  int generation = 0, chargeSeq = 0;
  int? preparedGeneration;
  String selected = 'Idle_Loop';
  ActorPose? previous;
  double time = 0, landLeft = 0;
  double _dribbleCycle = 0, _dribbleGain = 0;
  bool wasGrounded = true;
  Map<String, Object?>? _current;
  final _durations = <String, double>{};
  Map<String, Object?> get current =>
      _current ?? (throw StateError('No authoritative pose'));
  double duration(String name) => _durations.putIfAbsent(name, () {
    final a = cpu.animations['Body_$name']!;
    return (a['samplers'] as List<dynamic>)
        .map((dynamic s) => cpu.access(s['input'] as int).last)
        .reduce(math.max);
  });

  void charge(int seq) {
    generation++;
    chargeSeq = seq;
    action.charge();
    cpu.frozen = null;
  }

  void cancel() => action.cancel();
  void release(Practice g) {
    if (preparedGeneration == generation) {
      action.release();
    } else {
      cpu.frozen = cpu.submitted!.map((t) => t.copy()).toList();
      cpu.frozenGround = g.grounded;
      action.cancel();
    }
  }

  void advance(
    Practice g, {
    required int tick,
    required double dt,
    required double dx,
    required double dz,
    bool reset = false,
    bool carry = false,
    bool dribble = false,
  }) {
    final pose = actorPose(
      accepted: dt,
      dx: dx,
      dz: dz,
      grounded: g.grounded,
      ready: true,
      reset: reset,
    );
    action.advance(dt);
    String? override;
    double overrideTime = 0;
    if (!g.grounded) {
      landLeft = 0;
      final j = jumpPose(
        velocity: g.jumpVelocity,
        speed: g.config.jumpSpeed,
        gravity: g.config.gravity,
        startDuration: duration('Jump_Start'),
        loopDuration: duration('Jump_Loop'),
      );
      override = j.name;
      overrideTime = j.time;
    } else {
      if (!wasGrounded) landLeft = .18;
      if (landLeft > 0) {
        override = 'Jump_Land';
        overrideTime = (1 - landLeft / .18) * duration('Jump_Land');
        landLeft = math.max(0, landLeft - dt);
      }
    }
    wasGrounded = g.grounded;
    if (reset) {
      action.cancel();
      landLeft = 0;
      wasGrounded = true;
      override = 'Idle_Loop';
      overrideTime = 0;
      cpu.submitted = null;
      cpu.from.clear();
      cpu.mode = null;
      cpu.frozen = null;
      cpu.age = .12;
    }
    final next =
        override ?? (pose == ActorPose.jog ? 'Jog_Fwd_Loop' : 'Idle_Loop');
    if (next != selected || (!smoothBody && pose != previous)) time = 0;
    selected = next;
    time = pose == ActorPose.held
        ? 0
        : actorClipTime(time, dt, duration(selected));
    if (override != null) time = overrideTime;
    final holding =
        g.phase == PracticePhase.ready || g.phase == PracticePhase.charging;
    final carrying = carry && holding && !action.active;
    final movingWithBall =
        dribble && carrying && g.grounded && pose == ActorPose.jog;
    if (!dribble || !carry || !holding || reset) {
      _dribbleCycle = _dribbleGain = 0;
    } else if (movingWithBall || _dribbleGain > 0) {
      _dribbleCycle = (_dribbleCycle + dt / .52) % 1;
      _dribbleGain = (_dribbleGain + (movingWithBall ? dt : -dt) / .10).clamp(
        0.0,
        1.0,
      );
    }
    final push = math.sin(math.pi * _dribbleCycle);
    final input = <String, dynamic>{
      'tick': tick,
      'base': selected,
      'baseTime': time,
      'shooting': action.active,
      'carrying': carrying,
      'smoothBody': smoothBody,
      'dribblePush': push * push * _dribbleGain,
      'generation': generation,
      'shotTime': action.active ? action.sample(g.charge) : 0.0,
      'accepted': dt,
      'grounded': g.grounded,
      'ready': false,
      'reset': reset,
      'feet': xyz(g.player),
      'yaw': math.atan2(g.facing.x, g.facing.z) + math.pi,
    };
    final local = cpu.step(input), hand = cpu.world(local, input);
    preparedGeneration = action.charging && cpu.alpha > 0 && cpu.frozen == null
        ? generation
        : null;
    _current = sealed({
      'schema': 1,
      'assetHash': stage3AssetHash,
      'tick': tick,
      'simTime': g.simulatedTime,
      'generation': generation,
      'preparedGeneration': preparedGeneration,
      'feet': xyz(g.player),
      'yaw': input['yaw'],
      'body': selected,
      'bodyTime': time,
      'arm': action.active || carrying ? shot : selected,
      'armTime': input['shotTime'],
      'alpha': cpu.alpha,
      'frozen': cpu.frozen != null,
      'local': [for (final t in local) t.json()],
      'hand': hand.storage.toList(),
    });
    if (holding) {
      final dribbling = _dribbleGain > 0;
      final phase = ((_dribbleCycle - .12) / .76).clamp(0.0, 1.0);
      final bounce = ((_dribbleCycle - .5).abs() <= dt / .52 / 2)
          ? 0.0
          : (2 * phase - 1).abs();
      final drop = (1 - bounce * (2 - bounce)) * _dribbleGain;
      final y = math.max(
        g.config.ballRadius,
        hand.y - math.max(0, hand.y - g.config.ballRadius) * drop,
      );
      if (!g.acceptHeldWorld(V3(hand.x, y, hand.z), dribbling: dribbling))
        throw StateError('Authoritative hand invalid');
    }
    previous = pose;
  }

  V3 get hand {
    final a = current['hand'] as List<Object?>;
    return V3(a[0] as double, a[1] as double, a[2] as double);
  }
}
