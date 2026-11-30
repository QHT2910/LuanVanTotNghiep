const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const [dir, reason] = process.argv.slice(2);
assert(dir && ['target', 'deadline', 'block'].includes(reason));

const read = name => fs.readFileSync(path.join(dir, name), 'utf8');
const rows = name => read(name).split(/\r?\n/)
  .filter(line => line.startsWith('{')).map(line => JSON.parse(line));
const server = rows('server.txt');
const logs = [rows('scene-0.jsonl'), rows('scene-1.jsonl')];
const receipt = JSON.parse(read('receipt.json'));
assert(receipt.devices.every(d => d.diagnosticHash === receipt.apkHash &&
  d.displayRestored && d.reverseRemoved));
assert.equal(receipt.cleanup.filter(d => d.restored).length, 2);

function save(summary) {
  fs.writeFileSync(path.join(dir, 'summary.json'), JSON.stringify(summary, null, 2) + '\n');
  console.log(JSON.stringify(summary));
}

if (reason === 'block') {
  const accepted = server.filter(e => e.event === 'input' && e.op === 'block' &&
    e.result === 'accepted');
  assert.equal(accepted.length, 1);
  const { epoch, tick, slot } = accepted[0];
  const birth = server.find(e => e.event === 'birth' && e.shotKey.startsWith(epoch + ':'));
  assert(birth && birth.poseTick < tick && birth.owner === 1 - slot);
  for (const [i, log] of logs.entries()) {
    assert(!log.some(e => e.event === 'protocol_error' || e.event === 'prepare_error'));
    assert(log.some(e => e.event === 'match_state' && e.epoch === epoch &&
      e.slot === i && e.blocks === 1));
    assert(log.some(e => e.event === 'scene_applied' && e.epoch === epoch &&
      e.tick >= tick && e.scores.every(s => s === 0)));
  }
  save({ epoch, reason, birthTick: birth.poseTick, blockTick: tick,
    blocker: slot, apkSha256: receipt.apkHash });
  process.exit(0);
}

const finishes = server.filter(e => e.event === 'match_phase' && e.phase === 'finished');
assert.equal(finishes.length, 1);
const finish = finishes[0];
const { epoch, finalScores, startedUs, deadlineUs, finishedUs } = finish;
assert.equal(finish.reason, reason);
assert.equal(deadlineUs - startedUs, 180000000);
if (reason === 'deadline') {
  assert.equal(finishedUs, deadlineUs);
  assert.equal(finish.remainingMs, 0);
} else {
  assert(finishedUs < deadlineUs);
  assert(Math.max(...finalScores) >= 11);
}
const winner = finalScores[0] === finalScores[1] ? null :
  (finalScores[0] > finalScores[1] ? 0 : 1);
assert.equal(finish.winner, winner);
const scopedServer = server.filter(e => e.epoch === epoch);
assert.equal(scopedServer.filter(e => e.event === 'match_phase' && e.phase === 'running').length, 1);
const scenes = logs.map(log => log.filter(e => e.event === 'scene_applied' && e.epoch === epoch));
const key = frame => `${frame.tick}:${frame.revision}`;
const index = new Map(scenes[1].map(frame => [key(frame), frame]));
const paired = scenes[0].filter(frame => index.has(key(frame)));
assert(paired.length > 0);
for (const frame of paired) {
  const peer = index.get(key(frame));
  assert.deepEqual(frame.actualBall, peer.actualBall);
  assert.deepEqual(frame.scores, peer.scores);
}
const effectIds = scenes.map(scene => scene.flatMap(frame => frame.effectIds));
assert.deepEqual(effectIds[0], effectIds[1]);
assert.equal(new Set(effectIds[0]).size, effectIds[0].length);
const maxHandError = Math.max(...scenes.flat().map(frame => frame.handErrorMetres));
assert(Number.isFinite(maxHandError) && maxHandError <= 1e-4);
if (reason === 'target') {
  for (const op of ['move', 'dash', 'jump', 'release']) {
    assert(scopedServer.some(e => e.event === 'input' && e.op === op && e.result === 'accepted'));
  }
  assert(effectIds[0].length > 0);
}
for (const slot of [0, 1]) {
  const given = logs[slot];
  assert(!given.some(e => e.event === 'prepare_error' || e.event === 'protocol_error'));
  assert(given.some(e => e.event === 'match_state' && e.epoch === epoch &&
    e.slot === slot && e.phase === 'running' && e.ready.every(Boolean)));
  const result = given.find(e => e.event === 'match_state' &&
    e.epoch === epoch && e.slot === slot && e.phase === 'finished');
  assert(result);
  for (const prop of ['reason', 'winner', 'finalScores', 'startedUs', 'finishedUs', 'remainingMs']) {
    assert.deepEqual(result[prop], finish[prop]);
  }
  assert(given.some(e => e.event === 'scene_applied' && e.epoch === epoch &&
    e.scores[0] === finalScores[0] && e.scores[1] === finalScores[1]));
  assert(scopedServer.some(e => e.event === 'input' && e.tick === finish.tick &&
    e.slot === slot && e.op === 'jump' && e.result === 'policy_rejected'));
}
const summary = {
  epoch, reason, finalScores, winner, durationUs: finishedUs - startedUs,
  paired: paired.length, effectIds: effectIds[0], maxHandError,
  finishTick: finish.tick, blocks: logs[0].find(e => e.phase === 'finished').blocks,
  apkSha256: receipt.apkHash,
};
save(summary);
