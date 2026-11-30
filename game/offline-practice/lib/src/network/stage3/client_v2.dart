import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'birth_timeline.dart';
import 'pose_authority.dart';

class Stage3Client {
  Stage3Client(this.onStatus, this.onPacket, {this.onMatchState});
  final void Function(String) onStatus;
  final void Function(Map<String, Object?>) onPacket;
  final void Function(Map<String, Object?>)? onMatchState;
  WebSocket? socket;
  StreamSubscription<dynamic>? sub;
  Timer? heartbeat;
  BirthTimeline? timeline;
  String? epoch, session;
  int slot = -1, seq = 0;
  bool closed = false;
  double x = 0, z = 0;
  final clock = Stopwatch()..start();
  int connectedAt = 0, lastSnapshot = 0;
  Future<void> connect(String url) async {
    final pending = WebSocket.connect(url);
    unawaited(
      pending.then<void>((s) {
        if (closed) unawaited(s.close());
      }, onError: (Object _, StackTrace __) {}),
    );
    try {
      final s = await pending.timeout(const Duration(seconds: 5));
      if (closed) {
        await s.close();
        return;
      }
      socket = s;
      connectedAt = clock.elapsedMilliseconds;
      sub = s.listen(
        message,
        onDone: () => close('disconnected'),
        onError: (Object _) => close('connection error'),
      );
      heartbeat = Timer.periodic(const Duration(milliseconds: 50), (_) {
        final now = clock.elapsedMilliseconds;
        if (session == null && now - connectedAt > 2000) {
          close('welcome timeout');
          return;
        }
        if (session != null && lastSnapshot == 0 && now - connectedAt > 4000) {
          close('first snapshot timeout');
          return;
        }
        if (lastSnapshot > 0 && now - lastSnapshot > 3000) {
          close('stale snapshot');
          return;
        }
        if (onMatchState == null &&
            timeline?.received?.core.ready == false &&
            now - connectedAt > 30000) {
          close('waiting peer timeout');
          return;
        }
        send(x == 0 && z == 0 ? 'keep' : 'move');
      });
    } catch (_) {
      close('connection error');
    }
  }

  void message(dynamic raw) {
    if (closed) return;
    try {
      if (raw is! String || utf8.encode(raw).length > 131072)
        throw const FormatException('packet size');
      final p = object(jsonDecode(raw));
      if (p['type'] == 'welcome') {
        exact(p, {
          'v',
          'type',
          'poseSchema',
          'assetHash',
          'epoch',
          'session',
          'slot',
        });
        if (session != null ||
            p['v'] != 2 ||
            p['poseSchema'] != 1 ||
            p['assetHash'] != stage3AssetHash)
          throw const FormatException('welcome');
        final e = p['epoch'], s = p['session'], id = integer(p['slot']);
        final token = RegExp(r'^[0-9a-f]{32}$');
        if (e is! String ||
            s is! String ||
            !token.hasMatch(e) ||
            !token.hasMatch(s) ||
            id > 1)
          throw const FormatException('context');
        epoch = e;
        session = s;
        slot = id;
        timeline = BirthTimeline(e, s);
        onStatus('connected');
        return;
      }
      final t = timeline;
      if (t == null) throw const FormatException('snapshot before welcome');
      if (p['type'] == 'local_match_state' && onMatchState != null) {
        if (p['epoch'] != epoch ||
            p['code'] is! String ||
            !RegExp(r'^\d{6}$').hasMatch(p['code'] as String) ||
            !{'lobby', 'running', 'finished'}.contains(p['phase']) ||
            p['remainingMs'] is! int ||
            (p['remainingMs'] as int) < 0 ||
            (p['remainingMs'] as int) > 180000 ||
            (p['winner'] != null && p['winner'] != 0 && p['winner'] != 1)) {
          throw const FormatException('match state');
        }
        final scores = p['finalScores'];
        if (p['phase'] == 'finished' &&
            (scores is! List ||
                scores.length != 2 ||
                scores.any((s) => s is! int || s < 0))) {
          throw const FormatException('match scores');
        }
        lastSnapshot = clock.elapsedMilliseconds;
        onMatchState!(Map.unmodifiable(p));
        return;
      }
      final accepted = t.accept(p, sentSeq: seq);
      if (p['epoch'] == epoch && p['recipientSession'] == session)
        lastSnapshot = clock.elapsedMilliseconds;
      if (accepted) {
        lastSnapshot = clock.elapsedMilliseconds;
        final f = t.received!;
        onPacket({
          'event': 'received',
          'tick': f.tick,
          'revision': f.revision,
          'birthCursor': f.cursor,
          'slot': slot,
          'epoch': epoch,
          'ball': f.data['ball'],
          'scores': f.data['scores'],
          'birth': p['birth'],
        });
      }
    } catch (e) {
      onPacket({
        'event': 'protocol_error',
        'kind': e is FormatException ? e.message : e.runtimeType.toString(),
      });
      close('invalid stage3 packet');
    }
  }

  bool send(String op, {bool? ready}) {
    final s = socket, e = epoch, token = session;
    if (closed || s == null || e == null || token == null) return false;
    if (lastSnapshot > 0 &&
        clock.elapsedMilliseconds - lastSnapshot > 1000 &&
        op != 'keep')
      return false;
    try {
      s.add(
        jsonEncode({
          'v': 2,
          'epoch': e,
          'session': token,
          'seq': ++seq,
          'seen': timeline?.received?.tick ?? 0,
          'displayedBirth': timeline?.displayed?.cursor ?? 0,
          'op': op,
          if (op == 'ready' && ready != null) 'value': ready,
          if (op == 'move') 'x': x,
          if (op == 'move') 'z': z,
        }),
      );
      return true;
    } catch (_) {
      close('send error');
      return false;
    }
  }

  void close(String reason) {
    if (closed) return;
    closed = true;
    heartbeat?.cancel();
    final s = socket;
    socket = null;
    if (s != null) unawaited(s.close());
    final subscription = sub;
    sub = null;
    if (subscription != null) unawaited(subscription.cancel());
    session = null;
    epoch = null;
    onStatus(reason);
  }
}
