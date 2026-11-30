const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const dir = process.argv[2];
const read = (name) => fs.readFileSync(path.join(dir, name), 'utf8');
const rows = (name) => read(name).split(/\r?\n/).filter((line) => line.startsWith('{')).map(JSON.parse);
const receipt = JSON.parse(read('receipt.json'));
const logs = [rows('scene-0.jsonl'), rows('scene-1.jsonl')];
const server = rows('server.txt');
const key = (e) => `${e.epoch}:${e.tick}:${e.revision}`;
function distance(a, b) {
  assert(a?.length === 3 && b?.length === 3 && [...a, ...b].every(Number.isFinite));
  return Math.hypot(...a.map((n, i) => n - b[i]));
}
const result = { pass: false };
try {
  const displayed = logs.map((log) => log.filter((e) => e.event === 'scene_applied'));
  const epochs = new Set(displayed.flat().map((e) => e.epoch));
  assert.equal(epochs.size, 1);
  const epoch = result.epoch = [...epochs][0];
  assert(epoch);
  const room = server.filter((e) => e.epoch === epoch || e.shotKey?.startsWith(epoch + ':'));
  assert.equal(receipt.devices.length, 2);
  assert(receipt.devices.every((d) => d.diagnosticHash === receipt.apkHash));
  assert(receipt.devices.every((d) => d.displayRestored && d.reverseRemoved));
  assert.equal(receipt.cleanup.filter((e) => e.restored).length, 2);
  const births = room.filter((e) => e.event === 'birth');
  assert.deepEqual(births.map((b) => b.birthId), [1, 2, 3]);
  assert.deepEqual(births.map((b) => b.owner), [0, 1, 0]);
  assert.deepEqual(births.slice(0, 2).map((b) => b.points), [3, 2]);
  assert(births.slice(0, 2).every((b) => b.releasePlayerY > 0));
  const byKey = new Map(displayed[1].map((e) => [key(e), e]));
  const paired = displayed[0].filter((e) => byKey.has(key(e)));
  result.paired = paired.length;
  result.earlyFlightPairs = births.map((b) => ({
    birthId: b.birthId,
    ticks: paired.filter((e) => e.shotKey === b.shotKey &&
      e.tick > b.poseTick && e.tick <= b.poseTick + 24).map((e) => e.tick),
  }));
  assert(paired.length >= 30);
  assert(paired.some((e) => e.scores.join(',') === '3,2'));
  for (const a of paired) {
    const b = byKey.get(key(a));
    assert.deepEqual(a.ball, b.ball);
    assert.deepEqual(a.actualBall, b.actualBall);
    assert(distance(a.ball, a.actualBall) <= 1e-4);
    assert.deepEqual(a.scores, b.scores);
  }
  for (const [slot, log] of logs.entries()) {
    assert(log.some((e) => e.event === 'static_ready'));
    assert(log.some((e) => e.event === 'received' && e.epoch === epoch && e.slot === slot));
    assert(!log.some((e) => ['protocol_error', 'prepare_error'].includes(e.event)));
    assert.deepEqual(log.filter((e) => e.event === 'status').map((e) => e.status),
      slot === 0 ? ['connected'] : ['connected', 'disconnected']);
    assert(displayed[slot].some((e) => e.ready === true));
    assert.equal(new Set(displayed[slot].map(key)).size, displayed[slot].length);
    assert.deepEqual(displayed[slot].filter((e) => e.birthId != null).map((e) => e.birthId), [1, 2, 3]);
    assert.deepEqual(displayed[slot].flatMap((e) => e.effectIds), [1, 2]);
    assert.deepEqual(displayed[slot].at(-1).scores, [3, 2]);
    assert(displayed[slot].every((e) => Number.isFinite(e.handErrorMetres) && e.handErrorMetres <= 1e-4));
  }
  result.births = births.map(({ event, ...b }) => {
    const input = room.find((e) => e.event === 'input' && e.op === 'release' &&
      e.slot === b.owner && e.seq === b.inputSeq && e.result === 'accepted');
    assert.equal(input?.tick, b.poseTick);
    const charge = room.find((e) => e.event === 'input' && e.op === 'charge' &&
      e.slot === b.owner && e.seq === b.chargeSeq && e.result === 'accepted');
    assert(charge);
    const chargeTicks = b.poseTick - charge.tick;
    if (b.birthId === 3) assert(chargeTicks >= 0 && chargeTicks <= 3);
    const earlyPairs = result.earlyFlightPairs.find((entry) => entry.birthId === b.birthId);
    assert(earlyPairs.ticks.length > 0, `Birth ${b.birthId} has no paired Scene frame in its first 24 flight ticks`);
    const scene = displayed.map((entries, slot) => {
      const index = entries.findIndex((e) => e.birthId === b.birthId);
      assert(index >= 0);
      const e = entries[index];
      assert.equal(e.tick, b.poseTick);
      assert.equal(e.revision, b.revision);
      assert(!entries.slice(0, index).some((x) => x.tick > b.poseTick));
      assert.deepEqual(e.ball, b.origin);
      assert.deepEqual(logs[slot].find((x) => x.event === 'received' && key(x) === key(e))?.birth, b);
      const handError = distance(e.sceneHands[b.owner], b.origin);
      const ballError = distance(e.actualBall, b.origin);
      const feetError = distance(e.sceneFeet[b.owner], [b.feet[0], b.releasePlayerY, b.feet[2]]);
      assert(Math.max(handError, ballError, feetError) <= 1e-4);
      const flight = entries.filter((x) => x.shotKey === b.shotKey && x.tick > b.poseTick && x.tick <= b.poseTick + 24);
      assert(flight.length > 0);
      const flightError = Math.max(...flight.map((x) => {
        const t = (x.tick - b.poseTick) / 60;
        return distance(x.actualBall, b.origin.map((origin, i) =>
          origin + b.velocity[i] * t - (i === 1 ? b.gravity * t * t / 2 : 0)));
      }));
      assert(flightError <= 1e-4);
      return { slot, handError, feetError, ballError, flightSamples: flight.length, flightError };
    });
    return { ...b, chargeTicks, scene };
  });
  const cancel = room.find((e) => e.event === 'input' && e.slot === 1 && e.op === 'cancel' && e.result === 'accepted');
  assert(cancel && room.some((e) => e.event === 'input' && e.slot === 1 &&
    e.op === 'release' && e.seq === cancel.seq + 1 && e.result === 'policy_rejected'));
  assert(room.some((e) => e.event === 'input' && e.slot === 1 && e.op === 'move' && e.result === 'accepted'));
  assert(Math.hypot(births[1].feet[0] - 1, births[1].feet[2] - 3) > 1);
  const teardown = room.filter((e) => e.event === 'room_teardown');
  assert.equal(teardown.length, 1);
  assert.equal(teardown[0].reason, 'socket ended');
  assert(teardown[0].tick >= Math.max(...displayed.map((d) => d.at(-1).tick)));
  assert.equal(logs[1].filter((e) => e.event === 'status').at(-1)?.status, 'disconnected');
  result.pass = true;
} catch (error) {
  result.error = error.message;
}
fs.writeFileSync(path.join(dir, 'summary.json'), JSON.stringify(result, null, 2) + '\n');
console.log(JSON.stringify({ pass: result.pass, paired: result.paired, error: result.error }));
if (!result.pass) process.exitCode = 1;
