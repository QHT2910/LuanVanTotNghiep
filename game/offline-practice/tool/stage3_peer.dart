import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../lib/src/network/stage3/client_v2.dart';

Future<void> main(List<String> args) async {
  bool fired = false;
  late final Stage3Client client;
  void log(Map<String, Object?> event) => stdout.writeln(jsonEncode(event));
  int? moveTick, chargeTick;
  bool jumped = false;
  void jumpProof(int tick, double charge) {
    final start = moveTick;
    if (start == null) {
      client.z = -1;
      if (client.send('move')) moveTick = tick;
      return;
    }
    final charged = chargeTick;
    if (charged == null) {
      if (tick - start < 51) return;
      client.z = 0;
      client.send('move');
      client.send('charge');
      client.send('cancel');
      client.send('release');
      if (client.send('charge')) chargeTick = tick;
      return;
    }
    if (!jumped) {
      if (charge >= .30) jumped = client.send('jump');
      return;
    }
    if (charge < .51) return;
    fired = true;
    client.send('release');
    client.socket?.add(
      jsonEncode({
        'v': 2,
        'epoch': client.epoch,
        'session': client.session,
        'seq': client.seq,
        'seen': client.timeline!.received!.tick,
        'displayedBirth': client.timeline?.displayed?.cursor ?? 0,
        'op': 'release',
      }),
    );
    for (var i = 0; i < 5; i++) {
      client.send('release');
    }
  }

  client = Stage3Client((s) => log({'event': 'status', 'status': s}), (e) {
    log(e);
    final state = client.timeline?.received?.core;
    if (fired || state?.ready != true || state?.owner != client.slot) return;
    if (args.contains('--quick-proof')) {
      fired = true;
      client.send('charge');
      client.send('release');
    } else if (args.contains('--jump-proof')) {
      jumpProof(
        client.timeline!.received!.tick,
        state!.players[client.slot].charge,
      );
    }
  });
  await client.connect('ws://127.0.0.1:8092/room/stage3');
  final render = Timer.periodic(const Duration(milliseconds: 16), (_) {
    final c = client.timeline?.next();
    if (c != null) {
      log({
        'event': 'peer_applied',
        'epoch': client.epoch,
        'tick': c.frame.tick,
        'revision': c.frame.revision,
        'birthId': c.birthId,
        'scores': c.frame.core.scores,
        'ball': c.frame.data['ball'],
        'effects': [for (final e in c.effects) e.id],
      });
    }
  });
  stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
    if (line == 'quit') {
      client.close('quit');
      render.cancel();
      exit(0);
    } else {
      client.send(line.trim());
    }
  });
}
