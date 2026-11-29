const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const dir = process.argv[2] || '../evidence-network-stage3-step2';
function read(name) {
  return fs.readFileSync(path.join(dir, `resume-${name}`), 'utf8')
    .split(/\r?\n/).filter((line) => line.startsWith('{')).map(JSON.parse);
}
const scene = read('scene.jsonl');
const peer = read('peer.txt');
const server = read('server.txt');
const displayed = scene.filter((e) => e.event === 'scene_applied');
const epoch = displayed.at(-1).epoch;
const key = (e) => [e.epoch, e.tick, e.revision].join(':');
const peerFrames = new Map(peer.filter((e) => e.event === 'received').map((e) => [key(e), e]));
const room = server.slice(server.findIndex((e) => e.event === 'room_teardown') + 1);
const births = server.filter((e) => e.event === 'birth' && e.shotKey.startsWith(epoch));
const checks = [];
function check(name, fn) {
  try { fn(); checks.push({ name, pass: true }); }
  catch (error) { checks.push({ name, pass: false, error: error.message }); }
}
const paired = displayed.filter((e) => peerFrames.has(key(e)));
const maxHandErrorMetres = Math.max(...displayed.map((e) => e.handErrorMetres));
check('same confirmed epoch/tick/revision, ball and absolute scores', () => {
  assert(paired.length >= 30);
  for (const e of paired) {
    const p = peerFrames.get(key(e));
    assert.deepEqual(e.ball, p.ball);
    assert.deepEqual(e.scores, p.scores);
  }
  assert(maxHandErrorMetres <= 1e-4);
});

const metadata = births.map(({ event, ...b }) => {
  const d = displayed.find((e) => e.birthId === b.birthId);
  const t = b.poseTick;
  const flight = displayed.filter((e) => e.tick > t && e.tick <= t + 24);
  const expected = (tick) => {
    const time = (tick - t) / 60;
    return b.origin.map((origin, axis) => origin + b.velocity[axis] * time -
      (axis === 1 ? b.gravity * time * time / 2 : 0));
  };
  const distance = (a, z) => Math.hypot(...a.map((n, i) => n - z[i]));
  const trajectoryErrors = flight.map((e) => distance(e.ball, expected(e.tick)));
  const originError = d ? distance(d.sceneHands[b.owner], b.origin) : null;
  const feetError = d ? distance(d.sceneFeet[b.owner], [b.feet[0], b.releasePlayerY, b.feet[2]]) : null;
  const maxTrajectoryErrorMetres = Math.max(...trajectoryErrors);
  check(`birth ${b.birthId} receive tick, metadata, Scene hand/feet and trajectory`, () => {
    const release = room.find((e) => e.event === 'input' && e.op === 'release' &&
      e.slot === b.owner && e.seq === b.inputSeq && e.result === 'accepted');
    assert.equal(release?.tick, t);
    assert.equal(d?.tick, t);
    assert.equal(d.revision, b.revision);
    assert.deepEqual(d.ball, b.origin);
    assert.deepEqual(peerFrames.get(key(d))?.birth, b);
    assert.deepEqual(scene.find((e) => e.event === 'received' && key(e) === key(d))?.birth, b);
    assert(originError <= 1e-4 && feetError <= 1e-4);
    assert(flight.length > 0 && maxTrajectoryErrorMetres <= 1e-4);
  });
  const charge = room.find((e) => e.event === 'input' && e.op === 'charge' &&
    e.slot === b.owner && e.seq === b.chargeSeq);
  return { ...b, chargeTicks: charge ? t - charge.tick : null,
    originError, feetError, flightSamples: flight.length, maxTrajectoryErrorMetres };
});
check('two airborne scores and quick release', () => {
  assert.deepEqual(births.map((b) => b.birthId), [1, 2, 3]);
  assert.deepEqual(births.slice(0, 2).map((b) => b.points), [3, 2]);
  assert(births.slice(0, 2).every((b) => b.releasePlayerY > 0));
  assert(metadata[2].chargeTicks !== null && metadata[2].chargeTicks <= 3);
  assert.deepEqual(displayed.at(-1).scores, [3, 2]);
});
check('cancel and duplicate/burst yield no extra birth', () => {
  const jump = births[1];
  const inputs = room.filter((e) => e.event === 'input' && e.slot === 1);
  const cancel = inputs.find((e) => e.op === 'cancel' && e.result === 'accepted');
  assert(inputs.some((e) => e.seq === cancel.seq + 1 && e.op === 'release' && e.result === 'policy_rejected'));
  assert(inputs.some((e) => e.seq === jump.inputSeq && e.result === 'duplicate'));
  assert.equal(inputs.filter((e) => e.seq > jump.inputSeq && e.seq <= jump.inputSeq + 5 &&
    e.op === 'release' && e.result === 'policy_rejected').length, 5);
});
const peerApplied = peer.filter((e) => e.event === 'peer_applied');
const effects = [displayed.flatMap((e) => e.effectIds), peerApplied.flatMap((e) => e.effects)];
check('birth appears once and before later ticks, score FX exactly once on both', () => {
  for (const events of [displayed, peerApplied]) {
    assert.deepEqual(events.filter((e) => e.birthId != null).map((e) => e.birthId), [1, 2, 3]);
    for (const b of births) {
      const index = events.findIndex((e) => e.birthId === b.birthId);
      assert(!events.slice(0, index).some((e) => e.tick > b.poseTick));
    }
  }
  assert.deepEqual(effects, [[1, 2], [1, 2]]);
});
check('no watchdog teardown or client error during runtime', () => {
  const teardowns = server.filter((e) => e.event === 'room_teardown');
  assert(teardowns.length >= 1 && teardowns.length <= 2);
  assert(teardowns.every((e) => e.reason === 'socket ended'));
  if (teardowns.length === 2) assert(teardowns[1].tick >= displayed.at(-1).tick);
  for (const events of [scene, peer]) {
    assert(!events.some((e) => e.event === 'protocol_error' ||
      (e.event === 'status' && e.status !== 'connected')));
  }
});
const result = { pass: checks.every((c) => c.pass), epoch, pairedFrames: paired.length,
  lastTick: displayed.at(-1).tick, maxHandErrorMetres, metadata, effects, checks };
fs.writeFileSync(path.join(dir, 'resume-summary.json'), JSON.stringify(result, null, 2) + '\n');
console.log(JSON.stringify(result, null, 2));
if (!result.pass) process.exitCode = 1;
