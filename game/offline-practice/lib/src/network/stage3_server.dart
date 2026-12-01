import 'dart:typed_data';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'local_match/match_clock.dart';
import 'local_match/match_room.dart';
import 'stage3/room_v2.dart';
import 'stage3/pose_authority.dart';

/// Loopback diagnostic transport; no authentication, TLS, persistence or deployment.
class Stage3Server {
  Stage3Server(this.asset, {this.localMatch = false}) {
    if (sha256.convert(asset).toString() != stage3AssetHash) {
      throw ArgumentError('Stage 3 asset hash mismatch');
    }
    room = _newRoom();
  }
  final bool localMatch;
  String? roomCode;
  LocalMatchRoom? get match => localMatch ? room as LocalMatchRoom : null;
  Stage3Room _newRoom() => localMatch
      ? LocalMatchRoom(
          _token(),
          asset,
          MatchClock(() => clock.elapsedMicroseconds),
        )
      : Stage3Room(_token(), asset);
  final Uint8List asset;
  final _random = Random.secure();
  final clock = Stopwatch()..start();
  late Stage3Room room;
  final sockets = <int, WebSocket>{};
  final counts = <int, int>{};
  final _sentTick = <int, int>{}, _displayedBirth = <int, int>{};
  HttpServer? _http;
  String? _loggedPhase;
  Timer? _timer, _limiter;
  bool closed = false;
  int previousTimerUs = 0, maxTimerGapUs = 0;
  String _token() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  Uri get uri => Uri.parse(
    'ws://127.0.0.1:${_http!.port}${localMatch ? '/match/local' : '/room/stage3'}',
  );

  Future<void> start({int port = 0}) async {
    if (_http != null || closed) throw StateError('Already started/closed');
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final now = clock.elapsedMicroseconds;
      final gap = now - previousTimerUs;
      previousTimerUs = now;
      if (gap > maxTimerGapUs) maxTimerGapUs = gap;
      final playing = match?.poll() ?? room.ready;
      if (room.ready) {
        final owner = room.owner;
        for (var i = 0; i < 3; i++) {
          room.advance(1 / 60);
        }
        if (room.owner != owner) {
          stdout.writeln(
            jsonEncode({
              'event': 'turn',
              'epoch': room.epoch,
              'owner': room.owner,
              'tick': room.tick,
            }),
          );
        }
        if (playing &&
            sockets.keys.any((k) => room.tick - room.peers[k]!.seen > 120)) {
          _teardown('seen lag >120 ticks');
          return;
        }
      }
      for (final e in List.of(sockets.entries)) {
        final peer = room.peers[e.key]!;
        // Keep one replaceable snapshot in flight. Births bypass ordinary
        // snapshots and must be displayed before more ordinary frames follow.
        if (room.ready) {
          if (peer.seen < (_sentTick[e.key] ?? 0) ||
              _displayedBirth[e.key] != room.birthId)
            continue;
        } else if (now ~/ 250000 == (now - gap) ~/ 250000) {
          continue;
        }
        try {
          _sendMatchState(e.value);
          e.value.add(
            jsonEncode({
              'v': 2,
              'type': 'snapshot',
              'epoch': room.epoch,
              'recipientSession': room.peers[e.key]!.session,
              'ack': room.peers[e.key]!.ack,
              'result': room.peers[e.key]!.result,
              'frame': room.frame(),
              'birth': null,
            }),
          );
          _sentTick[e.key] = room.tick;
        } catch (_) {
          _teardown();
          return;
        }
      }
    });
    _limiter = Timer.periodic(
      const Duration(seconds: 1),
      (_) => counts.clear(),
    );
    unawaited(_serve());
  }

  Future<void> _serve() async {
    await for (final req in _http!) {
      if (closed) {
        await req.response.close();
        continue;
      }
      if (req.uri.path != uri.path ||
          !WebSocketTransformer.isUpgradeRequest(req)) {
        req.response.statusCode = 400;
        await req.response.close();
        continue;
      }
      if (sockets.length >= 2) {
        req.response.statusCode = 409;
        await req.response.close();
        continue;
      }
      if (localMatch) {
        final create = req.uri.queryParameters['create'] == '1';
        final code = req.uri.queryParameters['code'];
        if (create ? roomCode != null : roomCode == null || roomCode != code) {
          req.response.statusCode = create ? 409 : 404;
          await req.response.close();
          continue;
        }
        if (match!.clock.phase != MatchPhase.lobby) {
          req.response.statusCode = 409;
          await req.response.close();
          continue;
        }
      }
      WebSocket s;
      try {
        s = await WebSocketTransformer.upgrade(req);
      } catch (_) {
        continue;
      }
      if (closed) {
        await s.close();
        continue;
      }
      final slot = sockets.containsKey(0) ? 1 : 0;
      if (localMatch) {
        roomCode ??= _random.nextInt(1000000).toString().padLeft(6, '0');
      }
      final session = _token(), epoch = room.epoch;
      sockets[slot] = s;
      room.join(slot, session);
      _displayedBirth[slot] = room.birthId;
      s.pingInterval = const Duration(seconds: 5);
      s.add(
        jsonEncode({
          'v': 2,
          'poseSchema': 1,
          'assetHash': stage3AssetHash,
          'type': 'welcome',
          'slot': slot,
          'epoch': epoch,
          'session': session,
        }),
      );
      for (final e in sockets.entries) {
        _sendMatchState(e.value);
        e.value.add(
          jsonEncode({
            'v': 2,
            'type': 'snapshot',
            'epoch': room.epoch,
            'recipientSession': room.peers[e.key]!.session,
            'ack': room.peers[e.key]!.ack,
            'result': room.peers[e.key]!.result,
            'frame': room.frame(),
            'birth': null,
          }),
        );
      }
      s.listen(
        (dynamic raw) {
          if (room.epoch != epoch || sockets[slot] != s) return;
          counts[slot] = (counts[slot] ?? 0) + 1;
          if (counts[slot]! > 100 ||
              raw is! String ||
              utf8.encode(raw).length > 4096) {
            _teardown(
              counts[slot]! > 100 ? 'input rate limit' : 'invalid input size',
            );
            return;
          }
          try {
            final request = jsonDecode(raw) as Map<String, dynamic>;
            final displayed = request.remove('displayedBirth');
            if (displayed is! int ||
                displayed < 0 ||
                displayed > room.birthId) {
              _teardown('invalid birth acknowledgement');
              return;
            }
            final result = room.input(slot, request);
            if (result == 'invalid' || result == 'gap') {
              _teardown(result);
              return;
            }
            if (result != 'duplicate' && displayed > _displayedBirth[slot]!) {
              _displayedBirth[slot] = displayed;
            }
            if (request['op'] != 'keep') {
              stdout.writeln(
                jsonEncode({
                  'event': 'input',
                  'epoch': room.epoch,
                  'tick': room.tick,
                  'slot': slot,
                  'seq': request['seq'],
                  'op': request['op'],
                  'result': result,
                }),
              );
            }
            for (final birth in room.takeBirths()) {
              final b = Map<String, Object?>.from(birth)..remove('frame');
              stdout.writeln(jsonEncode({'event': 'birth', ...b}));
              for (final e in sockets.entries) {
                if (room.birthId - _displayedBirth[e.key]! > 8) {
                  _teardown('birth display backlog');
                  return;
                }
                e.value.add(
                  jsonEncode({
                    'v': 2,
                    'type': 'release_birth',
                    'epoch': room.epoch,
                    'recipientSession': room.peers[e.key]!.session,
                    'ack': room.peers[e.key]!.ack,
                    'result': room.peers[e.key]!.result,
                    'frame': birth['frame'],
                    'birth': b,
                  }),
                );
              }
            }
          } catch (_) {
            _teardown();
          }
        },
        onError: (Object _) {
          if (room.epoch == epoch) _leaveSocket(slot, s);
        },
        onDone: () {
          if (room.epoch == epoch) _leaveSocket(slot, s);
        },
      );
    }
  }

  void _sendMatchState(WebSocket socket) {
    final m = match;
    if (m == null) return;
    final state = m.clock.snapshot(m.clock.sample());
    final phase = state['phase'] as String;
    if (_loggedPhase != phase) {
      _loggedPhase = phase;
      stdout.writeln(
        jsonEncode({
          'event': 'match_phase',
          'epoch': m.epoch,
          'tick': m.tick,
          ...state,
        }),
      );
    }
    socket.add(
      jsonEncode({
        'type': 'local_match_state',
        'epoch': room.epoch,
        'code': roomCode,
        'blocks': m.blockCount,
        ...state,
      }),
    );
  }

  void _leaveSocket(int slot, WebSocket socket) {
    if (sockets[slot] != socket) return;
    final m = match;
    if (m == null) {
      _teardown();
      return;
    }
    m.leave(slot);
    sockets.remove(slot);
    counts.remove(slot);
    _sentTick.remove(slot);
    _displayedBirth.remove(slot);
    if (sockets.isEmpty) {
      _teardown();
    } else {
      _sendMatchState(sockets.values.single);
    }
  }

  void _teardown([String reason = 'socket ended']) {
    stdout.writeln(
      jsonEncode({
        'event': 'room_teardown',
        'epoch': room.epoch,
        'reason': reason,
        'tick': room.tick,
        'seen': [for (final p in room.peers.values) p.seen],
      }),
    );
    final old = List<WebSocket>.of(sockets.values);
    sockets.clear();
    counts.clear();
    _sentTick.clear();
    _displayedBirth.clear();
    room.close();
    roomCode = null;
    _loggedPhase = null;
    room = _newRoom();
    for (final s in old) {
      unawaited(s.close(1001, 'room ended'));
    }
  }

  Future<void> close() async {
    if (closed) return;
    closed = true;
    _timer?.cancel();
    _limiter?.cancel();
    _teardown();
    room.close();
    await _http?.close(force: true);
  }
}
