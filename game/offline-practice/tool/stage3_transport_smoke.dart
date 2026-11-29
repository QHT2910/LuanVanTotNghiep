import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../lib/src/network/stage3/client_v2.dart';

Future<void> main() async {
  final logs = <Map<String, Object?>>[], clients = <Stage3Client>[];
  bool held = false;
  void log(Map<String, Object?> e) {
    logs.add(e);
  }

  for (var i = 0; i < 2; i++) {
    final id = i;
    final c = Stage3Client(
      (s) => log({'client': id, 'event': 'status', 'status': s}),
      (e) => log({'client': id, ...e}),
    );
    clients.add(c);
    await c.connect('ws://127.0.0.1:8092/room/stage3');
  }
  final renderer = Timer.periodic(const Duration(milliseconds: 20), (_) {
    if (held) return;
    for (var i = 0; i < 2; i++) {
      final d = clients[i].timeline?.next();
      if (d != null)
        log({
          'client': i,
          'event': 'display',
          'tick': d.frame.tick,
          'revision': d.frame.revision,
          'birthId': d.birthId,
          'scores': d.frame.core.scores,
          'ball': d.frame.data['ball'],
          'effects': [for (final e in d.effects) e.id],
        });
    }
  });
  Future<void> until(bool Function() predicate) async {
    final clock = Stopwatch()..start();
    while (!predicate()) {
      if (clock.elapsedMilliseconds > 12000) throw StateError('timeout');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  try {
    await until(
      () => clients.every((c) => c.timeline?.received?.core.ready == true),
    );
    final a = clients.singleWhere((c) => c.slot == 0),
        b = clients.singleWhere((c) => c.slot == 1);
    a.send('charge');
    await until(() => a.timeline!.received!.core.players[0].charge >= .53);
    held = true;
    a.send('release');
    await until(() => a.timeline!.queuedBirths == 1);
    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (a.timeline!.received!.revision != 1 ||
        a.timeline!.displayed!.cursor != 0) {
      throw StateError('Ordinary snapshots passed the unacknowledged birth');
    }
    held = false;
    await until(() => a.timeline!.received!.core.owner == 1);
    final moveTick = b.timeline!.received!.tick;
    b.x = 0;
    b.z = -1;
    b.send('move');
    await until(() => b.timeline!.received!.tick - moveTick >= 54);
    b.z = 0;
    b.send('move');
    b.send('charge');
    b.send('cancel');
    b.send('release');
    b.send('charge');
    await until(() => b.timeline!.received!.core.players[1].charge >= .30);
    b.send('jump');
    await until(() => b.timeline!.received!.core.players[1].charge >= .53);
    b.send('release');
    // Repeat the already processed sequence without advancing it.
    b.socket!.add(
      jsonEncode({
        'v': 2,
        'epoch': b.epoch,
        'session': b.session,
        'seq': b.seq,
        'seen': b.timeline!.received!.tick,
        'displayedBirth': b.timeline!.displayed?.cursor ?? 0,
        'op': 'release',
      }),
    );
    await until(
      () => a.timeline!.received!.core.scores.reduce((x, y) => x + y) >= 5,
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final scores = a.timeline!.received!.core.scores;
    if (scores[0] != 3 || scores[1] != 2) throw StateError('scores $scores');
    for (var i = 0; i < 2; i++) {
      final events = logs
          .where((e) => e['client'] == i && e['event'] == 'display')
          .toList();
      final births = events
          .where((e) => e['birthId'] != null)
          .map((e) => e['birthId'])
          .toList();
      final fx = events.expand((e) => (e['effects'] as List<Object?>)).toList();
      if (births.join(',') != '1,2' || fx.join(',') != '1,2')
        throw StateError('dedupe $i births=$births fx=$fx');
    }
    File(
      Platform.environment['STAGE3_SMOKE_RAW'] ??
          '../evidence-network-stage3-step2/transport-raw.json',
    ).writeAsStringSync(jsonEncode(logs));
    stdout.writeln(
      'PASS native transport scores3:2 births1,2 effects1,2 both clients; real delayed display240ms',
    );
  } finally {
    renderer.cancel();
    for (final c in clients) {
      c.close('smoke complete');
    }
  }
}
