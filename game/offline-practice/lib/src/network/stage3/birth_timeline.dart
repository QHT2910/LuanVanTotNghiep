import '../network_snapshot.dart';
import 'pose_authority.dart';

Map<String, Object?> object(Object? x) {
  if (x is! Map<String, Object?>) throw const FormatException('object');
  return x;
}

void exact(Map<String, Object?> m, Set<String> keys) {
  if (m.length != keys.length || m.keys.any((k) => !keys.contains(k)))
    throw const FormatException('keys');
}

int integer(Object? n) {
  if (n is! int || n < 0 || n > 2147483647)
    throw const FormatException('integer');
  return n;
}

double number(Object? n) {
  if (n is! num || !n.isFinite || n.abs() > 1e6)
    throw const FormatException('finite');
  return n.toDouble();
}

List<Object?> array(Object? x, int size) {
  if (x is! List<Object?> || x.length != size)
    throw const FormatException('array');
  return x;
}

void vector(Object? x, int size) {
  for (final n in array(x, size)) {
    number(n);
  }
}

class ConfirmedFrame {
  ConfirmedFrame(this.data, this.core, this.tick, this.revision, this.cursor);
  final Map<String, Object?> data;
  final NetworkSnapshot core;
  final int tick, revision, cursor;
  bool after(ConfirmedFrame other) =>
      tick > other.tick || (tick == other.tick && revision > other.revision);
}

ConfirmedFrame decodeFrame(
  Object? raw, {
  required String epoch,
  required String session,
  required int ack,
  required String result,
  required int sentSeq,
}) {
  final m = object(raw);
  const extras = {
    'revision',
    'birthCursor',
    'poseSchema',
    'assetHash',
    'poses',
  };
  exact(m, {
    'v',
    'type',
    'epoch',
    'tick',
    'ready',
    'owner',
    'ball',
    'phase',
    'shotKey',
    'players',
    'scores',
    'eventId',
    'scoreEvents',
    ...extras,
  });
  if (m['v'] != 2 ||
      m['epoch'] != epoch ||
      m['poseSchema'] != 1 ||
      m['assetHash'] != stage3AssetHash)
    throw const FormatException('pose context');
  final projection = Map<String, Object?>.from(m)
    ..removeWhere((k, v) => extras.contains(k));
  projection.addAll({
    'v': 1,
    'recipientSession': session,
    'ack': ack,
    'result': result,
    'serverMonoUs': 0,
    'maxTimerGapUs': 0,
  });
  final core = decodeSnapshot(
        projection,
        epoch: epoch,
        session: session,
        sentSeq: sentSeq,
      ),
      tick = integer(m['tick']),
      rev = integer(m['revision']),
      cursor = integer(m['birthCursor']);
  for (final rawPose in array(m['poses'], 2)) {
    final p = object(rawPose);
    exact(p, {
      'schema',
      'assetHash',
      'tick',
      'simTime',
      'generation',
      'preparedGeneration',
      'feet',
      'yaw',
      'body',
      'bodyTime',
      'arm',
      'armTime',
      'alpha',
      'frozen',
      'local',
      'hand',
    });
    if (p['schema'] != 1 ||
        p['assetHash'] != stage3AssetHash ||
        p['tick'] != tick ||
        p['frozen'] is! bool)
      throw const FormatException('pose schema');
    integer(p['generation']);
    if (p['preparedGeneration'] != null) integer(p['preparedGeneration']);
    for (final k in ['simTime', 'yaw', 'bodyTime', 'armTime']) {
      number(p[k]);
    }
    final alpha = number(p['alpha']);
    if (alpha < 0 || alpha > 1) throw const FormatException('alpha');
    const body = {
      'Idle_Loop',
      'Jog_Fwd_Loop',
      'Jump_Start',
      'Jump_Loop',
      'Jump_Land',
    };
    if (!body.contains(p['body']) ||
        !{...body, 'Authored_Basketball_v1'}.contains(p['arm']))
      throw const FormatException('clip');
    vector(p['feet'], 3);
    vector(p['hand'], 3);
    for (final rawTrs in array(p['local'], 67)) {
      final trs = array(rawTrs, 3);
      vector(trs[0], 3);
      vector(trs[1], 4);
      vector(trs[2], 3);
      final q = array(trs[1], 4).map(number).toList(),
          len = q.fold<double>(0, (s, n) => s + n * n);
      if ((len - 1).abs() > .001 || array(trs[2], 3).any((s) => number(s) <= 0))
        throw const FormatException('TRS');
    }
  }
  return ConfirmedFrame(sealed(m), core, tick, rev, cursor);
}

class DisplayCommit {
  DisplayCommit(this.frame, this.birthId, this.effects);
  final ConfirmedFrame frame;
  final int? birthId;
  final List<ScoreEffect> effects;
}

class BirthTimeline {
  BirthTimeline(this.epoch, this.session);
  final String epoch, session;
  final _births = <({int id, ConfirmedFrame frame})>[];
  ConfirmedFrame? received, displayed, latest;
  int receivedBirth = 0, effectWatermark = 0;
  bool initialized = false;
  int get queuedBirths => _births.length;
  bool accept(Object? raw, {required int sentSeq}) {
    final p = object(raw);
    exact(p, {
      'v',
      'type',
      'epoch',
      'recipientSession',
      'ack',
      'result',
      'frame',
      'birth',
    });
    if (p['epoch'] != epoch || p['recipientSession'] != session) return false;
    if (p['v'] != 2 || !{'snapshot', 'release_birth'}.contains(p['type']))
      throw const FormatException('packet');
    final ack = integer(p['ack']), result = p['result'];
    if (result is! String) throw const FormatException('result');
    final f = decodeFrame(
      p['frame'],
      epoch: epoch,
      session: session,
      ack: ack,
      result: result,
      sentSeq: sentSeq,
    );
    int? id;
    if (p['type'] == 'release_birth') {
      final b = object(p['birth']);
      exact(b, {
        'birthId',
        'inputSeq',
        'poseTick',
        'revision',
        'owner',
        'generation',
        'chargeSeq',
        'shotKey',
        'origin',
        'velocity',
        'gravity',
        'feet',
        'releasePlayerY',
        'points',
      });
      id = integer(b['birthId']);
      integer(b['inputSeq']);
      integer(b['generation']);
      integer(b['chargeSeq']);
      vector(b['origin'], 3);
      vector(b['velocity'], 3);
      vector(b['feet'], 3);
      number(b['gravity']);
      number(b['releasePlayerY']);
      if (b['poseTick'] != f.tick ||
          b['revision'] != f.revision ||
          b['owner'] != f.core.owner ||
          b['shotKey'] != f.core.shotKey ||
          f.core.phase != 'flying' ||
          f.cursor != id ||
          !{2, 3}.contains(b['points']))
        throw const FormatException('birth context');
      final origin = array(b['origin'], 3), ball = f.core.ball;
      if (number(origin[0]) != ball.x ||
          number(origin[1]) != ball.y ||
          number(origin[2]) != ball.z)
        throw const FormatException('birth origin');
    } else if (p['birth'] != null) {
      throw const FormatException('snapshot birth');
    }
    final old = received;
    if (old != null &&
        (f.core.ack < old.core.ack ||
            f.core.eventId < old.core.eventId ||
            f.core.scores[0] < old.core.scores[0] ||
            f.core.scores[1] < old.core.scores[1]))
      throw const FormatException('regression');
    if (!initialized) {
      if (id != null) throw const FormatException('baseline required');
      // Existing flying state is a baseline, never replay its historical birth/effects.
      received = f;
      latest = f;
      receivedBirth = f.cursor;
      effectWatermark = f.core.eventId;
      initialized = true;
      return true;
    }
    if (id != null) {
      if (id <= receivedBirth) return false;
      if (id != receivedBirth + 1 ||
          _births.length >= 8 ||
          (displayed != null && !f.after(displayed!)))
        throw const FormatException('birth gap/overflow/late');
      if (old != null && !f.after(old))
        throw const FormatException('birth ordering');
      _births.add((id: id, frame: f));
      receivedBirth = id;
    } else {
      if (f.cursor != receivedBirth)
        throw const FormatException('missing boundary');
      if (old != null && !f.after(old)) return false;
      latest = f;
    }
    received = f;
    return true;
  }

  DisplayCommit? next() {
    ConfirmedFrame? f;
    int? id;
    if (_births.isNotEmpty) {
      final b = _births.removeAt(0);
      f = b.frame;
      id = b.id;
    } else {
      f = latest;
      latest = null;
    }
    if (f == null || (displayed != null && !f.after(displayed!))) return null;
    final unseen = f.core.events.where((e) => e.id > effectWatermark).toList();
    final gap =
        f.core.eventId > effectWatermark &&
        (unseen.isEmpty || unseen.first.id != effectWatermark + 1);
    final effects = gap ? <ScoreEffect>[] : unseen;
    effectWatermark = f.core.eventId;
    displayed = f;
    return DisplayCommit(f, id, List.unmodifiable(effects));
  }
}
