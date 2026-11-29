const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { spawn, execFileSync } = require('node:child_process');
const { setTimeout: delay } = require('node:timers/promises');

const [adb, serial, work, shotX, shotY] = process.argv.slice(2);
if (!adb || !serial || !work || !shotX || !shotY) {
  throw new Error('Usage: node tool/stage3_runtime.cjs <adb.exe> <serial> <preserve-dir> [shot-x shot-y]');
}
const app = 'com.example.offline_practice';
const evidence = path.resolve('../evidence-network-stage3-step2');
const baseline = path.resolve(work, 'installed-resume.apk');
const active = path.resolve('build/app/outputs/flutter-apk/app-debug.apk');
const diagnostic = path.resolve(work, 'scene-resume.apk');
const expected = '7da23a38b33567f74c0196eb9fc008a61ce58fbbc560d1567e6782cfc54af53b';
const children = [];
const digest = (file) => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
const log = (name) => path.join(evidence, `resume-${name}`);
const device = (...args) => execFileSync(adb, ['-s', serial, ...args], { timeout: 45000, windowsHide: true });
const stop = () => device('shell', 'am', 'force-stop', app);
function start(executable, args, name, env = process.env) {
  const out = fs.openSync(log(`${name}.txt`), 'w');
  const err = fs.openSync(log(`${name}-stderr.txt`), 'w');
  try {
    const child = spawn(executable, args, { stdio: ['ignore', out, err], windowsHide: true, env });
    children.push(child);
    console.log(`${name} PID ${child.pid}`);
    return child;
  } finally {
    fs.closeSync(out);
    fs.closeSync(err);
  }
}
async function until(description, check, timeout = 20000) {
  const end = Date.now() + timeout;
  while (Date.now() < end) {
    const data = check();
    if (data) return data;
    await delay(100);
  }
  throw new Error(`Timeout: ${description}`);
}
const read = (file) => fs.readFileSync(file, 'utf8');
function scene(pid) {
  const raw = device('logcat', '-d', '--pid', pid, '-v', 'brief', '-s', 'flutter:I').toString('utf8');
  const lines = raw.split(/\r?\n/).filter((line) => line.includes('stage3_scene '));
  fs.writeFileSync(log('scene.jsonl'), lines.map((line) => line.split('stage3_scene ')[1]).join('\n') + '\n');
  return lines.map((line) => JSON.parse(line.split('stage3_scene ')[1]));
}
async function main() {
  if (digest(baseline) !== expected) throw new Error('Baseline hash mismatch');
  fs.copyFileSync(active, diagnostic);
  console.log('Diagnostic APK SHA256', digest(diagnostic));
  if (digest(diagnostic) === expected) throw new Error('Diagnostic build missing');
  let installAttempted = false;
  try {
    const server = start(path.resolve(work, 'server.exe'), [], 'server');
    await until('server listening', () => read(log('server.txt')).includes('stage3 server'));
    const smoke = start(path.resolve(work, 'smoke.exe'), [], 'native', {
      ...process.env, STAGE3_SMOKE_RAW: log('native-raw.json'),
    });
    const nativeCode = await until('native smoke exit', () => smoke.exitCode === null ? null : [smoke.exitCode]);
    if (nativeCode[0] !== 0) throw new Error('Native smoke failed');
    await until('native room cleanup', () => read(log('server.txt')).includes('room_teardown'));
    installAttempted = true;
    console.log(device('install', '-r', diagnostic).toString().trim());
    stop();
    console.log(device('shell', 'am', 'start', '-W', '-n', `${app}/.MainActivity`).toString().trim());
    const appPid = device('shell', 'pidof', app).toString().trim();
    if (!/^\d+$/.test(appPid)) throw new Error('Expected a single Scene app PID');
    console.log('Scene app PID', appPid);
    const current = () => scene(appPid);
    await until('Scene static resources and slot 0', () => {
      const events = current();
      return events.some((e) => e.event === 'static_ready') && events.some((e) => e.slot === 0);
    }, 45000);
    const peer = start(path.resolve(work, 'peer.exe'), ['--jump-proof'], 'peer');
    await until('peer slot 1', () => read(log('peer.txt')).includes('"slot":1'));
    await delay(400);
    fs.writeFileSync(log('scene-initial.png'), device('exec-out', 'screencap', '-p'));
    const epoch = current().find((e) => e.slot === 0).epoch;
    await until('turn returns to Scene', () => read(log('server.txt')).includes(
      `"event":"turn","epoch":"${epoch}","owner":0`));
    device('shell', 'input', 'tap', shotX, shotY);
    await until('quick release displayed on Scene', () => current().some((e) => e.birthId === 3 && e.event === 'scene_applied'));
    await delay(30000);
    const events = current();
    fs.writeFileSync(log('scene.jsonl'), events.map(JSON.stringify).join('\n') + '\n');
    if (events.some((e) => e.event === 'protocol_error' || (e.event === 'status' && e.status !== 'connected'))) {
      throw new Error('Scene disconnected or reported a protocol error');
    }
    if (peer.exitCode !== null || server.exitCode !== null) throw new Error('Native process exited early');
    fs.writeFileSync(log('scene-final.png'), device('exec-out', 'screencap', '-p'));
  } finally {
    for (const child of children.reverse()) {
      if (child.exitCode === null) child.kill();
    }
    if (installAttempted) {
      stop();
      console.log('Restore:', device('install', '-r', baseline).toString().trim());
      const remote = device('shell', 'pm', 'path', app).toString().trim().replace(/^package:/, '');
      const restored = path.resolve(work, 'installed-resume-restored.apk');
      device('pull', remote, restored);
      console.log('Restored installed SHA256', digest(restored));
      if (digest(restored) !== expected) throw new Error('Installed restore hash mismatch');
    }
  }
}
main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
