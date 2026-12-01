const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const directory = process.argv[2];
const mode = process.argv[3];
assert(directory && ['target', 'deadline'].includes(mode),
  'Usage: node tool/hub_match_evidence.cjs <run directory> <target|deadline>');

const read = name => fs.readFileSync(path.join(directory, name), 'utf8');
const events = name => read(name).split(/\r?\n/).filter(line => line.startsWith('{')).map(JSON.parse);
const server = events('server.txt');
const phases = server.filter(event => event.event === 'match_phase');
assert.deepEqual(phases.map(event => event.phase), ['lobby', 'running', 'finished']);
const [, start, end] = phases;
const {epoch} = end;
assert(phases.every(event => event.epoch === epoch));
assert.equal(end.reason, mode);
assert.equal(end.deadlineUs - end.startedUs, 180_000_000);
assert.equal(start.startedUs, end.startedUs);
assert.deepEqual(server.filter(event => event.epoch === epoch && event.event === 'input' &&
  event.op === 'ready' && event.result === 'accepted').map(event => event.slot).sort(), [0, 1]);
if (mode === 'deadline') {
  assert.equal(end.finishedUs, end.deadlineUs);
  assert.equal(end.remainingMs, 0);
  assert.equal(end.winner, null);
  assert.deepEqual(end.finalScores, [0, 0]);
} else {
  assert(end.finishedUs < end.deadlineUs);
  assert([0, 1].includes(end.winner));
  assert(end.finalScores[end.winner] >= 11);
  assert(end.finalScores[end.winner] > end.finalScores[1 - end.winner]);
}

const ui = events('ui-inputs.jsonl');
for (const [slot, hubLabel, formLabel] of [[0, 'Tạo phòng', 'TẠO PHÒNG'], [1, 'Vào phòng', 'VÀO PHÒNG']]) {
  const labels = ui.filter(event => event.slot === slot).map(event => event.label);
  const route = [hubLabel, formLabel, 'SẴN SÀNG', 'VỀ MENU'];
  let last = -1;
  for (const label of route) {
    const next = labels.indexOf(label, last + 1);
    assert(next > last, `Missing ${label} for slot ${slot}`);
    last = next;
  }
  for (const screen of ['lobby', 'playing', 'final', 'returned']) {
    assert(fs.statSync(path.join(directory, `scene-${slot}-${screen}.png`)).size > 0);
  }
}

const shots = server.filter(event => event.event === 'birth' && event.shotKey.startsWith(epoch + ':'));
const expectedBirths = shots.map(event => event.birthId);
assert(mode === 'target' ? shots.length > 0 : shots.length === 0);
const key = event => `${event.tick}:${event.revision}`;
const scenes = [0, 1].map(slot => {
  const log = events(`scene-${slot}.jsonl`);
  assert(!log.some(event => ['protocol_error', 'prepare_error'].includes(event.event)));
  assert(log.some(event => event.event === 'static_ready'));
  const terminal = log.filter(event => event.epoch === epoch && event.event === 'match_state' &&
    event.phase === 'finished');
  assert(terminal.length > 0);
  for (const state of terminal) {
    assert.equal(state.slot, slot);
    for (const field of ['reason', 'winner', 'finalScores', 'finishedUs', 'remainingMs']) {
      assert.deepEqual(state[field], end[field]);
    }
  }
  const frames = log.filter(event => event.epoch === epoch && event.event === 'scene_applied');
  const byKey = new Map(frames.map(event => [key(event), event]));
  assert.equal(byKey.size, frames.length);
  assert(frames.length > 0);
  assert.deepEqual(frames.at(-1).scores, end.finalScores);
  assert.deepEqual(frames.filter(event => event.birthId != null).map(event => event.birthId), expectedBirths);
  for (const shot of shots) {
    const frame = frames.find(event => event.birthId === shot.birthId);
    assert.equal(frame.tick, shot.poseTick);
    assert.equal(frame.revision, shot.revision);
    assert.equal(frame.shotKey, shot.shotKey);
    assert.deepEqual(frame.ball, shot.origin);
    assert.deepEqual(frame.actualBall, shot.origin);
  }
  for (const event of frames) {
    assert(Number.isFinite(event.handErrorMetres) && event.handErrorMetres <= 1e-4);
  }
  const effects = frames.flatMap(event => event.effectIds);
  assert.deepEqual(effects, Array.from({length: effects.length}, (_, i) => i + 1));
  assert(mode === 'target' ? effects.length > 0 : effects.length === 0);
  return {byKey, effects, maxHandMetres: Math.max(...frames.map(event => event.handErrorMetres))};
});

let pairs = 0;
for (const [frameKey, a] of scenes[0].byKey) {
  const b = scenes[1].byKey.get(frameKey);
  if (!b || a.tick === 0) continue;
  for (const field of ['ball', 'actualBall', 'scores']) assert.deepEqual(a[field], b[field]);
  pairs++;
}
assert(pairs >= 30);
assert.deepEqual(scenes[0].effects, scenes[1].effects);

const receipt = JSON.parse(read('receipt.json'));
assert.equal(receipt.devices.length, 2);
assert.equal(new Set(receipt.devices.map(device => device.serial)).size, 2);
assert(receipt.devices.every(device => device.diagnosticHash === receipt.apkHash &&
  device.displayRestored && device.reverseRemoved));
assert.equal(receipt.cleanup.length, 2);
assert(receipt.cleanup.every(device => device.restored));
const inputCounts = {};
for (const {event, epoch: eventEpoch, op, result} of server) {
  if (event !== 'input' || eventEpoch !== epoch) continue;
  inputCounts[op] ??= {};
  inputCounts[op][result] = (inputCounts[op][result] ?? 0) + 1;
}
if (mode === 'target') {
  for (const op of ['move', 'jump', 'dash', 'charge', 'release']) {
    assert(inputCounts[op]?.accepted > 0, `No accepted ${op}`);
  }
  assert(inputCounts.block, 'No Block input reached the server');
}
console.log(JSON.stringify({
  epoch, apkHash: receipt.apkHash, mode, finishTick: end.tick,
  elapsedUs: end.finishedUs - end.startedUs, finalScores: end.finalScores, winner: end.winner,
  sharedFrames: pairs, maxHandMetres: Math.max(...scenes.map(scene => scene.maxHandMetres)),
  effectsPerScene: scenes[0].effects, births: shots.length, inputCounts,
}, null, 2));
