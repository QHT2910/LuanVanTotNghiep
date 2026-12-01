const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { setTimeout: delay } = require('node:timers/promises');

const screen = '/data/local/tmp/local-match-ui.xml';
const decode = text => text.replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
  .replaceAll('&amp;', '&').replaceAll('&quot;', '"');

module.exports = async function driveHub({ devices, run, events, until, screenshot, out, scenario }) {
  const actions = [];
  const note = (d, action, data = {}) => {
    actions.push({ serial: d.serial, slot: d.slot, time: Date.now(), action, ...data });
    fs.writeFileSync(path.join(out, 'ui-inputs.jsonl'), actions.map(JSON.stringify).join('\n') + '\n');
  };
  const nodes = d => {
    const reply = run(d, 'shell', 'uiautomator', 'dump', screen).toString();
    if (reply.includes('null root node')) return [];
    const xml = run(d, 'shell', 'cat', screen).toString('utf8');
    fs.writeFileSync(path.join(out, `scene-${d.slot}-last-ui.xml`), xml);
    return [...xml.matchAll(/<node\s+([^>]+)>/g)]
      .map(([, row]) => Object.fromEntries([...row.matchAll(/([\w-]+)="([^"]*)"/g)]
        .map(([, key, val]) => [key, decode(val)])));
  };
  const boundsFor = (tree, label, predicate = () => true) => {
    const all = tree.filter(n => [n.text, n['content-desc']].includes(label) &&
      n.enabled !== 'false' && predicate(n));
    const last = all.at(-1);
    if (!last) return null;
    const coords = last.bounds.match(/\d+/g).map(Number);
    assert.equal(coords.length, 4);
    return [Math.floor((coords[0] + coords[2]) / 2), Math.floor((coords[1] + coords[3]) / 2)];
  };
  const point = (d, label, predicate) => {
    const p = boundsFor(nodes(d), label, predicate);
    assert(p, 'Visible enabled control missing: ' + label);
    return p;
  };
  const tap = (d, label, predicate) => {
    const [x, y] = point(d, label, predicate);
    run(d, 'shell', 'input', 'tap', String(x), String(y));
    note(d, 'tap', { label, x, y });
  };
  const tapMeasured = (d, label, x, y) => {
    screenshot(d, 'before-' + label);
    const capture = fs.readFileSync(path.join(out, `scene-${d.slot}-before-${label}.png`));
    assert.equal(capture.readUInt32BE(16), 1212);
    assert.equal(capture.readUInt32BE(20), 540);
    run(d, 'shell', 'input', 'tap', String(x), String(y));
    note(d, 'tap', { label, x, y, source: 'measured landscape screenshot' });
  };
  async function tapVisible(d, label) {
    let where;
    let scrolled = false;
    await until('visible control ' + label, () => {
      where = boundsFor(nodes(d), label);
      if (!where && !scrolled && ['VỀ MENU', 'SẴN SÀNG'].includes(label)) {
        run(d, 'shell', 'input', 'swipe', '641', '419', '641', '218', '330');
        note(d, 'scroll panel', { label });
        scrolled = true;
      }
      return where != null;
    }, 15000);
    const [x, y] = where;
    run(d, 'shell', 'input', 'tap', String(x), String(y));
    note(d, 'tap', { label, x, y });
  }
  const [a,b] = devices;
  async function waitForHub(d) {
    let dismissed = false;
    await until('Hub controls available', () => {
      const tree = nodes(d);
      if (tree.some(n => n['content-desc'] === 'Tạo phòng')) return true;
      if (tree.some(n => n.package === 'com.android.systemui' && n.text === 'Viewing full screen')) {
        const button = boundsFor(tree, 'Got it', n => n.package === 'com.android.systemui');
        if (button) {
          run(d, 'shell', 'input', 'tap', ...button.map(String));
          note(d, 'dismiss Android immersive-mode notice');
        }
      }
      if (!dismissed && tree.some(n => /^(System UI|Pixel Launcher) isn't responding$/.test(n.text))) {
        // Dedicated test AVD. Clear the OS dialog rather than tapping through it.
        screenshot(d, 'android-anr');
        tap(d, 'Close app');
        dismissed = true;
      }
      return false;
    }, 45000);
  }
  const serverEvents = () => fs.readFileSync(path.join(out, 'server.txt'), 'utf8')
    .split(/\r?\n/).flatMap(line => {
      if (!line.startsWith('{')) return [];
      try { return [JSON.parse(line)]; } catch { return []; }
    });
  const swipe = (d, [x, y], [endX, endY], ms, label) => {
    run(d, 'shell', 'input', 'swipe', String(x), String(y),
      String(endX), String(endY), String(ms));
    note(d, 'swipe', { label, x, y, endX, endY, ms });
  };
  async function playForPoints() {
    const lastTick = () => events(a).filter(e => e.event === 'scene_applied').at(-1)?.tick ?? 0;
    const before = lastTick(), start = Date.now();
    await delay(2500);
    const ticksPerSecond = 1000 * (lastTick() - before) / (Date.now() - start);
    const firstHold = Math.max(750, Math.min(5000, Math.round(43000 / Math.max(8, ticksPerSecond))));
    const hold = [firstHold, firstHold];
    tap(a, 'NHẢY');
    tap(b, 'BLOCK');
    const move = point(b, 'Di chuyển');
    swipe(b, [move[0] + 70, move[1]], [move[0] + 70, move[1]], 450, 'Di chuyển');
    tap(b, 'DASH');
    await delay(800);
    for (let shot = 0; shot < 14; shot++) {
      const lines = serverEvents();
      if (lines.some(e => e.event === 'match_phase' && e.phase === 'finished')) return;
      const owner = lines.filter(e => e.event === 'turn').at(-1)?.owner ?? 0;
      const d = devices[owner];
      const count = lines.filter(e => e.event === 'birth').length;
      let aim;
      await until('Scene applied possession and exposed NÉM', () => {
        aim = boundsFor(nodes(d), 'NÉM');
        return aim != null;
      }, 12000);
      swipe(d, aim, aim, hold[owner], 'NÉM');
      let birth;
      await until('release from UI created a birth', () => {
        birth = serverEvents().filter(e => e.event === 'birth')[count];
        return birth != null;
      }, 8000);
      assert.equal(birth.owner, owner);
      const charge = serverEvents().find(e => e.event === 'input' && e.op === 'charge' &&
        e.slot === owner && e.seq === birth.chargeSeq);
      assert(charge);
      const heldTicks = birth.poseTick - charge.tick;
      hold[owner] = Math.round(Math.max(600, Math.min(5500,
        hold[owner] * (0.35 + 0.65 * 43 / Math.max(heldTicks, 12)))));
      await until('next possession or target result', () => serverEvents().some(e =>
        e.tick > birth.poseTick && (e.event === 'turn' ||
          e.event === 'match_phase' && e.phase === 'finished')), 30000);
    }
  }
  try {
    for (const d of devices) {
      await waitForHub(d);
      screenshot(d, 'hub');
    }
    tap(a, 'Tạo phòng');
    tap(b, 'Vào phòng');
    await until('both rooms initialized', () => devices.map(events).every(x =>
      x.some(e => e.event === 'static_ready')), 90000);
    for (const d of devices) screenshot(d, 'form');
    await tapVisible(a, 'TẠO PHÒNG');
    let code;
    await until('server-assigned room code', () => {
      code = events(a).find(e => e.event === 'match_state' && e.phase === 'lobby')?.code;
      return typeof code === 'string' && /^\d{6}$/.test(code);
    }, 20000);
    const field = nodes(b).find(n => n.class === 'android.widget.EditText');
    if (field) {
      const bounds = field.bounds.match(/\d+/g).map(Number);
      run(b, 'shell', 'input', 'tap', String((bounds[0]+bounds[2])>>1), String((bounds[1]+bounds[3])>>1));
    } else {
      tapMeasured(b, 'room-code', 641, 315);
    }
    run(b, 'shell', 'input', 'text', code);
    note(b, 'type room code', { code });
    await delay(600);
    screenshot(b, 'typed');
    const ime = run(b, 'shell', 'dumpsys', 'input_method').toString();
    if (/isInputViewShown=true|mInputShown=true/.test(ime)) {
      run(b, 'shell', 'input', 'keyevent', '4');
      await delay(800);
    }
    screenshot(b, 'join-ready');
    if (nodes(b).some(n => [n.text, n['content-desc']].includes('VÀO PHÒNG'))) {
      await tapVisible(b, 'VÀO PHÒNG');
    } else {
      tapMeasured(b, 'join', 641, 320);
    }
    await until('same room visible', () => events(b).some(e => e.event === 'match_state' && e.code === code), 20000);
    for (const d of devices) screenshot(d, 'lobby');
    for (const d of devices) await tapVisible(d, 'SẴN SÀNG');
    await until('both match routes running', () => devices.map(events).every(x =>
      x.some(e => e.event === 'match_state' && e.phase === 'running')), 20000);
    await delay(1000);
    for (const d of devices) screenshot(d, 'playing');
    if (scenario === 'target') await playForPoints();
    await until('both match results visible', () => devices.map(events).every(entries => {
      assert(!entries.some(e => e.event === 'protocol_error' || e.event === 'prepare_error'));
      assert(!entries.some(e => e.event === 'status' && e.status !== 'connected'));
      return entries.some(e => e.event === 'match_state' && e.phase === 'finished' && e.reason === scenario);
    }), 225000);
    for (const d of devices) screenshot(d, 'final');
    for (const d of devices) await tapVisible(d, 'VỀ MENU');
    for (const d of devices) {
      await until('returned to Hub', () => nodes(d).some(n => n['content-desc'] === 'Tạo phòng'), 15000);
      screenshot(d, 'returned');
    }
  } finally {
    for (const d of devices) {
      try { run(d, 'shell', 'rm', '-f', screen); } catch {}
    }
  }
};
