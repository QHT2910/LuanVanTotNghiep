import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../lib/src/network/stage3/client_v2.dart';

/// Local test opponent. Takes the second slot and never touches Android input.
Future<void> main(List<String> args) async {
  if (args.length != 1 || !RegExp(r'^\d{6}$').hasMatch(args.single)) {
    stderr.writeln(
      'Usage: dart run tool/hub_single_window_opponent.dart <room-code>',
    );
    exitCode = 64;
    return;
  }

  late final Stage3Client client;
  Map<String, Object?>? match;
  var readySent = false;
  var chargeSent = false;
  var releaseSent = false;
  client = Stage3Client(
    (status) => stdout.writeln(jsonEncode({'status': status})),
    (_) {},
    onMatchState: (state) {
      match = state;
      if (!readySent && state['phase'] == 'lobby' && client.slot >= 0) {
        readySent = client.send('ready', ready: true);
      }
    },
  );
  await client.connect('ws://127.0.0.1:8093/match/local?code=${args.single}');
  final clock = Stopwatch()..start();
  try {
    while (!client.closed && clock.elapsed < const Duration(minutes: 10)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final commit = client.timeline?.next();
      if (commit == null) continue;
      final frame = commit.frame, state = frame.core;
      stdout.writeln(
        jsonEncode({
          'event': 'peer_applied',
          'slot': client.slot,
          'epoch': state.epoch,
          'tick': frame.tick,
          'revision': frame.revision,
          'scores': state.scores,
          'ball': frame.data['ball'],
          'birthId': commit.birthId,
          'effectIds': [for (final effect in commit.effects) effect.id],
        }),
      );
      if (match?['phase'] == 'finished') {
        stdout.writeln(jsonEncode({'event': 'peer_result', ...match!}));
        break;
      }
      if (match?['phase'] != 'running' || state.owner != client.slot) {
        chargeSent = false;
        releaseSent = false;
        continue;
      }
      if (state.phase == 'ready' && !chargeSent) {
        chargeSent = client.send('charge');
      } else if (state.phase == 'charging' &&
          !releaseSent &&
          state.players[client.slot].charge >= .6) {
        releaseSent = client.send('release');
      }
    }
  } finally {
    client.close('peer done');
  }
}
