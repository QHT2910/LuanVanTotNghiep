import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../lib/src/network/stage3/room_v2.dart';
import '../lib/src/network/stage3/birth_timeline.dart';
import '../lib/src/network/stage3/client_v2.dart';
import '../lib/src/network/stage3_server.dart';
import '../lib/src/simulation/practice.dart';

void main() {
  final bytes = File('assets/human-ual-standard/HumanBasketballLayered.glb')
      .readAsBytesSync();
  Stage3Room room({bool carryPose = false}) {
    final r = Stage3Room('e', bytes, carryPose: carryPose);
    r.join(0, 'a');
    r.join(1, 'b');
    return r;
  }

  Map<String, Object?> input(Stage3Room r, int seq, String op) => {
    'v': 2,
    'epoch': 'e',
    'session': 'a',
    'seq': seq,
    'op': op,
    'seen': r.tick,
  };
  test('carry transitions preserve the last pose and release origin', () {
    final r = room(carryPose: true);
    for (var i = 0; i < 10; i++) {
      r.advance(1 / 60);
    }
    final idle = r.poses[0].current['local'];
    expect(r.input(0, {...input(r, 1, 'move'), 'x': 1, 'z': 0}), 'accepted');
    r.advance(1 / 60);
    expect(r.poses[0].current['body'], 'Jog_Fwd_Loop');
    expect(r.poses[0].current['local'], idle);
    for (var i = 0; i < 7; i++) {
      r.advance(1 / 60);
    }
    final jog = r.poses[0].current['local'];
    expect(jog, isNot(equals(idle)));
    expect(r.input(0, {...input(r, 2, 'move'), 'x': 0, 'z': 0}), 'accepted');
    r.advance(1 / 60);
    expect(r.poses[0].current['body'], 'Idle_Loop');
    expect(r.poses[0].current['local'], jog);
    expect(r.input(0, input(r, 3, 'charge')), 'accepted');
    final hand = r.poses[0].hand;
    expect(r.input(0, input(r, 4, 'release')), 'accepted');
    expect(r.takeBirths().single['origin'], [hand.x, hand.y, hand.z]);
  });
  test('landing blend starts from the pose visible before contact', () {
    final r = room(carryPose: true);
    r.advance(1 / 60);
    expect(r.input(0, input(r, 1, 'jump')), 'accepted');
    Object? airborne;
    for (var i = 0; i < 150; i++) {
      r.advance(1 / 60);
      final current = r.poses[0].current;
      if (current['body'] == 'Jump_Loop') airborne = current['local'];
      if (current['body'] == 'Jump_Land') {
        expect(airborne, isNotNull);
        expect(current['local'], airborne);
        return;
      }
    }
    fail('Landing did not occur');
  });
  Map<String, Object?> packet(Stage3Room r, {Map<String, Object?>? birth}) => {
    'v': 2,
    'type': birth == null ? 'snapshot' : 'release_birth',
    'epoch': 'e',
    'recipientSession': 'a',
    'ack': r.peers[0]!.ack,
    'result': r.peers[0]!.result,
    'frame': birth?['frame'] ?? r.frame(),
    'birth': birth == null
        ? null
        : (Map<String, Object?>.from(birth)..remove('frame')),
  };
  test(
    'receive T quick charge-release once freezes committed origin and feet',
    () {
      final r = room(), before = r.poses[0].hand;
      expect(r.input(0, input(r, 1, 'charge')), 'accepted');
      expect(r.input(0, input(r, 2, 'release')), 'accepted');
      final birth = r.takeBirths().single;
      expect(birth['poseTick'], 0);
      expect(r.tick, 0);
      expect(r.games[0].shot!.origin.y, before.y);
      expect(r.games[0].shot!.releasePlayerY, r.games[0].player.y);
      expect(r.input(0, input(r, 2, 'release')), 'duplicate');
      expect(r.takeBirths(), isEmpty);
      expect(r.poses[0].cpu.frozen, isNotNull);
    },
  );
  test('cancel and rejected release create no birth', () {
    final r = room();
    r.input(0, input(r, 1, 'charge'));
    r.input(0, input(r, 2, 'cancel'));
    expect(r.input(0, input(r, 3, 'release')), 'policy_rejected');
    expect(r.takeBirths(), isEmpty);
  });
  test('air release uses current authoritative hand/feet T', () {
    final r = room();
    r.input(0, input(r, 1, 'charge'));
    r.input(0, input(r, 2, 'jump'));
    for (var i = 0; i < 12; i++) {
      r.advance(1 / 60);
    }
    final hand = r.poses[0].hand, t = r.tick;
    r.input(0, input(r, 3, 'release'));
    final s = r.games[0].shot!;
    expect(r.takeBirths().single['poseTick'], t);
    expect(s.origin.y, hand.y);
    expect(s.releasePlayerY, greaterThan(0));
    expect(s.releaseFeet.y, 0);
  });
  test('burst keeps release boundary before newest ordinary; repeated birth ignored', () {
    final r = room(), c = BirthTimeline('e', 'a');
    c.accept(packet(r), sentSeq: 0);
    c.next();
    r.input(0, input(r, 1, 'charge'));
    r.advance(1 / 60);
    r.input(0, input(r, 2, 'release'));
    final birth = r.takeBirths().single;
    final p = packet(r, birth: birth);
    expect(c.accept(p, sentSeq: 2), true);
    expect(c.accept(p, sentSeq: 2), false);
    for (var i = 0; i < 10; i++) {
      r.advance(1 / 60);
    }
    c.accept(packet(r), sentSeq: 2);
    final newest = r.tick;
    final first = c.next()!;
    expect(first.birthId, 1);
    expect(first.frame.tick, birth['poseTick']);
    expect(c.next()!.frame.tick, newest);
    expect(c.next(), isNull);
  });
  test('first flying snapshot is baseline without historical birth/FX', () {
    final r = room();
    r.input(0, input(r, 1, 'charge'));
    r.advance(1 / 60);
    r.input(0, input(r, 2, 'release'));
    r.takeBirths();
    r.advance(1 / 60);
    final c = BirthTimeline('e', 'a');
    c.accept(packet(r), sentSeq: 2);
    final d = c.next()!;
    expect(d.birthId, isNull);
    expect(d.effects, isEmpty);
    expect(d.frame.core.phase, 'flying');
  });
  test(
    'late malformed joint67 is atomic before receive/display state mutation',
    () {
      final r = room(), c = BirthTimeline('e', 'a');
      c.accept(packet(r), sentSeq: 0);
      final old = c.received;
      r.advance(1 / 60);
      // Deep JSON copy of immutable frame, then poison the last scalar.
      final p = packet(r),
          f = Map<String, Object?>.from(p['frame']! as Map<String, Object?>);
      final poses = List<Object?>.from(f['poses']! as List<Object?>),
          pose = Map<String, Object?>.from(poses[1]! as Map<String, Object?>);
      final local = List<Object?>.from(pose['local']! as List<Object?>),
          trs = List<Object?>.from(local[66]! as List<Object?>);
      trs[0] = [0, 0, double.nan];
      local[66] = trs;
      pose['local'] = local;
      poses[1] = pose;
      f['poses'] = poses;
      p['frame'] = f;
      expect(() => c.accept(p, sentSeq: 0), throwsFormatException);
      expect(identical(c.received, old), true);
      expect(c.queuedBirths, 0);
    },
  );
  test(
    'missing birth cursor rejects new frame instead of silently dropping T',
    () {
      final r = room(), c = BirthTimeline('e', 'a');
      c.accept(packet(r), sentSeq: 0);
      r.input(0, input(r, 1, 'charge'));
      r.input(0, input(r, 2, 'release'));
      r.takeBirths();
      r.advance(1 / 60);
      expect(() => c.accept(packet(r), sentSeq: 2), throwsFormatException);
    },
  );
  test('eight undisplayed births stay in order and ninth fails atomically', () {
    final r = room(), c = BirthTimeline('e', 'a');
    c.accept(packet(r), sentSeq: 0);
    c.next();
    for (var i = 1; i <= 9; i++) {
      r.advance(1 / 60);
      expect(r.input(0, input(r, i * 2 - 1, 'charge')), 'accepted');
      expect(r.input(0, input(r, i * 2, 'release')), 'accepted');
      final p = packet(r, birth: r.takeBirths().single);
      if (i <= 8) {
        expect(c.accept(p, sentSeq: i * 2), true);
      } else {
        expect(() => c.accept(p, sentSeq: i * 2), throwsFormatException);
      }
      r.games[0].newRound('test');
    }
    expect(c.receivedBirth, 8);
    expect(
      [for (var i = 0; i < 8; i++) c.next()?.birthId],
      [1, 2, 3, 4, 5, 6, 7, 8],
    );
    expect(c.next(), isNull);
  });

  test(
    'absolute score, display watermark and room context are independent',
    () {
      final r = room(), c = BirthTimeline('e', 'a');
      Map<String, Object?> scored(int id, int score) {
        r.advance(1 / 60);
        final p = packet(r);
        p['frame'] = {
          ...p['frame']! as Map<String, Object?>,
          'scores': [score, 0],
          'eventId': id,
          'scoreEvents': [
            {
              'eventId': id,
              'slot': 0,
              'shotId': id,
              'points': 2,
              'score': score,
            },
          ],
        };
        return p;
      }

      c.accept(packet(r), sentSeq: 0);
      expect(c.next()?.effects, isEmpty);
      c.accept(scored(1, 2), sentSeq: 0);
      expect(c.next()?.effects.single.id, 1);
      c.accept(scored(1, 2), sentSeq: 0);
      expect(c.next()?.effects, isEmpty);
      c.accept(scored(3, 6), sentSeq: 0);
      final gap = c.next()!;
      expect(gap.frame.core.scores, [6, 0]);
      expect(gap.effects, isEmpty);
      final rollback = scored(3, 4);
      expect(() => c.accept(rollback, sentSeq: 0), throwsFormatException);
      expect(c.accept({...rollback, 'epoch': 'new'}, sentSeq: 0), false);
      expect(c.displayed, same(gap.frame));
      final newEpoch = BirthTimeline('new', 'b');
      expect(newEpoch.displayed, isNull);
      expect(newEpoch.effectWatermark, 0);
    },
  );

  test('jog uses the committed tick and turn reset clears frozen arms', () {
    final r = room();
    expect(r.input(0, {...input(r, 1, 'move'), 'x': 0, 'z': -1}), 'accepted');
    r.advance(1 / 60);
    expect(r.poses[0].current['body'], 'Jog_Fwd_Loop');
    expect(r.poses[0].current['tick'], r.tick);
    r.input(0, {...input(r, 2, 'move'), 'x': 0, 'z': 0});
    r.input(0, input(r, 3, 'charge'));
    r.input(0, input(r, 4, 'release'));
    expect(r.poses[0].cpu.frozen, isNotNull);
    for (var i = 0; i < 360 && r.owner == 0; i++) {
      r.advance(1 / 60);
    }
    expect(r.owner, 1);
    expect(r.poses[0].current['body'], 'Idle_Loop');
    expect(r.poses[0].current['frozen'], false);
    expect(r.poses[0].current['preparedGeneration'], isNull);
  });

  test('authority snapshot is deeply immutable', () {
    final r = room();
    final p = r.poses[0].current;
    expect(() => (p['hand'] as List<Object?>)[0] = 99, throwsUnsupportedError);
    expect(r.games[0].phase, PracticePhase.ready);
  });

  test('server rejects a changed asset before listening', () {
    final changed = Uint8List.fromList(bytes)..[16] ^= 1;
    expect(() => Stage3Server(changed), throwsArgumentError);
  });

  test(
    'same-tick waiting heartbeat refreshes freshness without replay',
    () async {
      final server = Stage3Server(bytes);
      final c = Stage3Client((_) {}, (_) {});
      try {
        await server.start();
        await c.connect(server.uri.toString());
        await Future<void>.delayed(const Duration(milliseconds: 500));
        expect(c.timeline?.next()?.frame.tick, 0);
        final last = c.lastSnapshot;
        expect(last, greaterThan(0));
        await Future<void>.delayed(const Duration(milliseconds: 600));
        expect(c.lastSnapshot, greaterThan(last));
        expect(c.timeline?.received?.core.ready, false);
        expect(c.timeline?.next(), isNull);
        expect(c.closed, false);
      } finally {
        c.close('test complete');
        await server.close();
      }
    },
  );
}
