const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync, spawn } = require('node:child_process');
const { once } = require('node:events');
const { setTimeout: delay } = require('node:timers/promises');

const [adb, a, b, apk, serverExe, out, scenario] = process.argv.slice(2);
assert(adb && a && b && a !== b && apk && serverExe && out);
assert(scenario === undefined || ['target', 'deadline', 'block', 'hub-deadline', 'hub-target'].includes(scenario));
const hub = scenario?.startsWith('hub-') ?? false;
const port = scenario ? 'tcp:8093' : 'tcp:8092';
const root = path.resolve(__dirname, '..');
const app = 'com.example.offline_practice';
const devices = [a, b].map((serial, slot) => ({ serial, slot, installed: false }));
const file = (name) => path.join(out, name);
const digest = (name) => crypto.createHash('sha256').update(fs.readFileSync(name)).digest('hex');
const run = (d, ...args) => execFileSync(adb, ['-s', d.serial, ...args],
  { timeout: 45000, windowsHide: true, maxBuffer: 16 * 1024 * 1024 });
const remote = (d) => {
  const listed = run(d, 'shell', 'pm', 'list', 'packages', app).toString().trim().split(/\r?\n/);
  if (!listed.includes(`package:${app}`)) return undefined;
  const paths = run(d, 'shell', 'pm', 'path', app).toString().trim().split(/\r?\n/).filter(Boolean);
  assert(paths.length === 1 && paths[0].startsWith('package:'));
  return paths[0]?.slice(8);
};
const stop = (d) => run(d, 'shell', 'am', 'force-stop', app);
const screenshot = (d, phase) => fs.writeFileSync(file(`scene-${d.slot}-${phase}.png`),
  run(d, 'exec-out', 'screencap', '-p'));
const events = (d) => {
  const marker = 'stage3_scene ';
  const args = ['logcat', '-d', '--pid', d.pid, '-v', 'brief', '-s', 'flutter:I'];
  let raw;
  try {
    raw = run(d, ...args);
  } catch (error) {
    if (!String(error.stderr).match(/cannot connect to daemon|device offline|ADB Server/)) throw error;
    raw = run(d, ...args);
  }
  const lines = raw
    .toString('utf8').split(/\r?\n/).filter((line) => line.includes(marker))
    .map((line) => line.slice(line.indexOf(marker) + marker.length));
  fs.writeFileSync(file(`scene-${d.slot}.jsonl`), lines.join('\n') + '\n');
  return lines.map(JSON.parse);
};

let server;
async function until(label, predicate, ms = 45000) {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    assert(!server || server.exitCode === null, 'Server exited');
    if (predicate()) return;
    await delay(1000);
  }
  throw new Error(`Timeout: ${label}`);
}

async function main() {
  fs.mkdirSync(out, { recursive: false });
  const receipt = { apkHash: digest(apk), devices, cleanup: [] };
  try {
    for (const d of devices) {
      assert.equal(run(d, 'shell', 'getprop', 'sys.boot_completed').toString().trim(), '1');
      assert(!run(d, 'reverse', '--list').toString().includes(port));
      const installed = remote(d);
      d.sdk = run(d, 'shell', 'getprop', 'ro.build.version.sdk').toString().trim();
      d.abi = run(d, 'shell', 'getprop', 'ro.product.cpu.abi').toString().trim();
      const size = run(d, 'shell', 'wm', 'size').toString();
      d.baselineSize = size.match(/Override size: (\d+x\d+)/)?.[1] || 'reset';
      if (installed) {
        d.baseline = path.join(path.dirname(out), `baseline-${d.serial}.apk`);
        run(d, 'pull', installed, d.baseline);
        d.baselineHash = digest(d.baseline);
      }
    }
    const stdout = fs.openSync(file('server.txt'), 'w');
    const stderr = fs.openSync(file('server-stderr.txt'), 'w');
    try {
      server = spawn(serverExe, [], { cwd: root, stdio: ['ignore', stdout, stderr], windowsHide: true });
    } finally { fs.closeSync(stdout); fs.closeSync(stderr); }
    await new Promise((resolve, reject) => {
      server.once('spawn', resolve);
      server.once('error', reject);
    });
    receipt.serverPid = server.pid;
    await until('server listening', () => fs.readFileSync(file('server.txt'), 'utf8')
      .includes(scenario ? 'local match server' : 'stage3 server'));
    for (const d of devices) {
      run(d, 'shell', 'wm', 'size', '540x1212');
      d.displayChanged = true;
      run(d, 'reverse', port, port);
      d.reverse = true;
      d.installed = true;
      run(d, 'install', '-r', apk);
      const pull = path.join(path.dirname(out), `diagnostic-${d.serial}.apk`);
      run(d, 'pull', remote(d), pull);
      d.diagnosticHash = digest(pull);
      assert.equal(d.diagnosticHash, receipt.apkHash);
      stop(d);
      run(d, 'shell', 'run-as', app, 'rm', '-f', 'stage3-start');
    }
    for (const d of devices) {
      run(d, 'shell', 'wm', 'dismiss-keyguard');
      run(d, 'shell', 'am', 'start', '-W', '-n', `${app}/.MainActivity`);
      d.pid = run(d, 'shell', 'pidof', app).toString().trim();
      assert(/^\d+$/.test(d.pid));
      if (hub) continue;
      await until(`Scene warmed on ${d.serial}`, () => {
        const entries = events(d);
        assert(!entries.some((e) => e.event === 'prepare_error' || e.event === 'protocol_error'));
        return entries.some((e) => e.event === 'static_ready') &&
          entries.some((e) => e.event === 'two_scene_warm');
      }, 90000);
    }
    if (hub) {
      const driveHub = require('./hub_ui_inputs.cjs');
      await driveHub({ devices, run, events, until, screenshot, out, scenario: scenario.slice(4) });
      return;
    }
    let code = 'create';
    for (const d of devices) {
      if (scenario) {
        run(d, 'shell', `run-as ${app} sh -c 'printf %s ${scenario}:${code} > stage3-start'`);
      } else {
        run(d, 'shell', 'run-as', app, 'touch', 'stage3-start');
      }
      await until(`slot ${d.slot}`, () => events(d)
        .some((e) => e.event === 'received' && e.slot === d.slot), 10000);
      if (scenario && d.slot === 0) {
        code = events(d).find((e) => e.event === 'match_state')?.code;
        assert(typeof code === 'string' && /^\d{6}$/.test(code));
      }
    }
    if (scenario === 'block') {
      await until('both Scenes received an authoritative Block', () =>
        devices.map(events).every(entries => entries.some(e =>
          e.event === 'match_state' && e.blocks === 1)));
      for (const d of devices) screenshot(d, 'block');
      return;
    }
    if (scenario) {
      await until('both Scenes have a final result', () => devices.map(events).every((entries) => {
        assert(!entries.some((e) => e.event === 'protocol_error' || e.event === 'prepare_error'));
        assert(!entries.some(e => e.event === 'status' && e.status !== 'connected'),
          'A Scene disconnected before the required result');
        assert(!entries.some(e => e.event === 'match_state' &&
          e.phase === 'finished' && e.reason !== scenario),
        'Match finished by a different rule');
        return entries.some((e) => e.event === 'match_state' &&
          e.phase === 'finished' && e.reason === scenario);
      }), 225000);
      await delay(1000);
      for (const d of devices) screenshot(d, 'final');
      return;
    }
    await until('both Scenes apply three births, early flight and 3:2', () => devices.map(events).every((entries) => {
      assert(!entries.some((e) => e.event === 'protocol_error' || e.event === 'prepare_error' ||
        (e.event === 'status' && e.status !== 'connected')));
      const applied = entries.filter((e) => e.event === 'scene_applied');
      const lastBirth = applied.find((e) => e.birthId === 3 && e.scores.join(',') === '3,2');
      return lastBirth && applied.at(-1).tick >= lastBirth.tick + 24;
    }));
    for (const d of devices) screenshot(d, 'final');
    receipt.disconnect = { serial: a, method: 'force-stop' };
    stop(devices[0]);
    await until('other Scene disconnected', () => events(devices[1])
      .some((e) => e.event === 'status' && e.status === 'disconnected'), 10000);
    screenshot(devices[1], 'disconnected');
  } finally {
    const failures = [];
    for (const d of devices) {
      if (d.pid && !receipt.disconnect) {
        try { events(d); } catch (error) { console.error(error.message); }
      }
      if (d.displayChanged) {
        try {
          stop(d);
          run(d, 'shell', 'wm', 'size', d.baselineSize);
          const size = run(d, 'shell', 'wm', 'size').toString();
          assert.equal(size.match(/Override size: (\d+x\d+)/)?.[1] || 'reset', d.baselineSize);
          d.displayRestored = true;
        } catch (error) { failures.push(error.message); }
      }
      if (d.reverse) {
        try {
          run(d, 'reverse', '--remove', port);
          assert(!run(d, 'reverse', '--list').toString().includes(port));
          d.reverseRemoved = true;
        }
        catch (error) { failures.push(error.message); }
      }
      if (!d.installed) continue;
      try {
        stop(d);
        if (remote(d)) run(d, 'shell', 'run-as', app, 'rm', '-f', 'stage3-start');
        if (d.baseline) {
          run(d, 'install', '-r', d.baseline);
          const restored = path.join(path.dirname(out), `restored-${d.serial}.apk`);
          run(d, 'pull', remote(d), restored);
          d.restoredHash = digest(restored);
          assert.equal(d.restoredHash, d.baselineHash);
        } else if (remote(d)) {
          run(d, 'uninstall', app);
          assert.equal(remote(d), undefined);
        }
        receipt.cleanup.push({ serial: d.serial, restored: true });
      } catch (error) {
        failures.push(error.message);
        receipt.cleanup.push({ serial: d.serial, restored: false, error: error.message });
      }
    }
    if (server?.pid && server.exitCode === null && server.signalCode === null) {
      const exit = once(server, 'exit');
      server.kill();
      if (!await Promise.race([exit.then(() => true), delay(5000, false)])) failures.push('Server did not exit');
    }
    fs.writeFileSync(file('receipt.json'), JSON.stringify(receipt, null, 2) + '\n');
    if (failures.length) throw new Error(failures.join('\n'));
  }
}
main().catch((error) => { console.error(error); process.exitCode = 1; });
