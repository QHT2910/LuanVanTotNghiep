import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_practice/src/network/local_match/match_clock.dart';
import 'package:offline_practice/src/network/local_match/match_room.dart';

void main() {
  final asset = File('assets/human-ual-standard/HumanBasketballLayered.glb')
      .readAsBytesSync();
  var now = 0;
  late LocalMatchRoom room;
  late List<int> sequence;

  setUp(() {
    now = 0;
    sequence = [0, 0];
    room = LocalMatchRoom('room', asset, MatchClock(() => now));
    room.join(0, 'a');
    room.join(1, 'b');
  });

  String send(int slot, String op, [Map<String, Object?> extra = const {}]) =>
      room.input(slot, {
        'v': 2,
        'epoch': 'room',
        'session': slot == 0 ? 'a' : 'b',
        'seq': ++sequence[slot],
        'seen': room.tick,
        'op': op,
        ...extra,
      });

  void start() {
    expect(send(0, 'ready', {'value': true}), 'accepted');
    expect(send(1, 'ready', {'value': true}), 'accepted');
  }

  void step([int ticks = 1]) {
    for (var i = 0; i < ticks; i++) {
      now += 16667;
      room.advance(1 / 60);
    }
  }

  test('deadline freezes a live shot and rejects later gameplay', () {
    expect(send(0, 'charge'), 'policy_rejected');
    start();
    expect(send(0, 'charge'), 'accepted');
    now = room.clock.deadlineUs! - 1;
    expect(send(0, 'release'), 'accepted');
    expect(room.takeBirths(), hasLength(1));
    final before = room.frame();
    now++;
    step(120);
    expect(room.clock.snapshot(now)['reason'], 'deadline');
    expect(room.frame()['ball'], before['ball']);
    expect(room.tick, 0);
    for (final op in ['charge', 'release', 'jump', 'dash', 'block']) {
      expect(send(0, op), 'policy_rejected');
    }
    expect(send(1, 'move', {'x': 1, 'z': 0}), 'policy_rejected');
    expect(room.takeBirths(), isEmpty);
    expect(room.scores, [0, 0]);
  });

  test('four real three-point crossings finish the match at 12', () {
    start();
    for (var shot = 0; shot < 4; shot++) {
      expect(room.owner, 0);
      expect(send(0, 'charge'), 'accepted');
      step(43);
      expect(send(0, 'release'), 'accepted');
      step(240);
      if (shot == 3) break;
      expect(room.owner, 1);
      expect(send(1, 'charge'), 'accepted');
      expect(send(1, 'release'), 'accepted');
      step(240);
    }
    expect(room.scores, [12, 0]);
    final result = room.clock.snapshot(now);
    expect(result['reason'], 'target');
    expect(result['winner'], 0);
    expect(send(0, 'dash'), 'policy_rejected');
    step(10);
    expect(room.clock.snapshot(now), result);
  });

  test('defender blocks a reachable airborne ball once', () {
    start();
    for (var i = 0; i < 8; i++) {
      expect(send(1, 'move', {'x': -1, 'z': 0}), 'accepted');
      step(6);
    }
    expect(send(1, 'move', {'x': 0, 'z': 0}), 'accepted');
    expect(send(0, 'charge'), 'accepted');
    step(26);
    expect(send(0, 'jump'), 'accepted');
    step(12);
    expect(send(1, 'jump'), 'accepted');
    step();
    expect(send(0, 'release'), 'accepted');
    expect(send(1, 'block'), 'accepted');
    expect(send(1, 'block'), 'policy_rejected');
    expect(room.blockCount, 1);
    step(90);
    expect(room.scores, [0, 0]);
    expect(room.owner, 1);
  });
}
