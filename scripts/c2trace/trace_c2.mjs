// Trace the original C2 game (c2-export/) tick by tick for diffing with love2d/tools/tracer.lua.
// Setup: `bun add playwright-core@1.49` next to this file, chromium headless_shell 1148 in
// ~/.cache/ms-playwright, and c2-export/ served on :8765 (python3 -m http.server 8765).
// Usage: node trace_c2.mjs <attack> <seconds> <out.json> [inputs-json]   (SHOTS=t1,t2 for PNGs in shots/)
// inputs-json: [[tick, "down"|"up", "ArrowUp"], ...] ticks counted from the heart's first visible tick.
import { chromium } from 'playwright-core';
import fs from 'fs';
const [attack, secs = '20', out = `${attack}.c2.json`, inputsArg = '[]'] = process.argv.slice(2);
const inputs = JSON.parse(inputsArg);
const shots = (process.env.SHOTS || '').split(',').filter(Boolean).map(Number);
const names = JSON.parse(fs.readFileSync(new URL('./typenames.json', import.meta.url)));
const b = await chromium.launch({ executablePath: process.env.HOME + '/.cache/ms-playwright/chromium_headless_shell-1148/chrome-linux/headless_shell', args: ['--autoplay-policy=no-user-gesture-required','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'] });
const p = await b.newPage({ viewport: { width: 640, height: 480 } });
p.on('pageerror', e => console.error('PAGEERR', e.message));
await p.addInitScript({ path: new URL('./init.js', import.meta.url).pathname });
await p.goto(`http://localhost:8765/index.html?mode=single&attack=${attack}`);
await p.waitForFunction(() => { try { return cr_getC2Runtime().p.length > 60; } catch (e) { return false; } });
await p.evaluate((names) => {
  const rt = cr_getC2Runtime();
  window.__names = names;
  let gv = null;
  for (const k in rt) { const v = rt[k]; if (Array.isArray(v) && v.some(o => o && o.name === 'HP')) { gv = v; break; } }
  window.__gv = gv;
  window.__g = (n) => [gv.find(o => o.name === n), 'data'];
  window.__snap = () => {
    const objs = [];
    rt.p.forEach((t, i) => {
      if (i < 7 || !t.d || !names[i] || names[i][0] === '?') return;
      for (const inst of t.d) {
        if (typeof inst.x !== 'number') continue;
        objs.push([names[i], inst.uid, +inst.x.toFixed(2), +inst.y.toFixed(2), +inst.width.toFixed(2), +inst.height.toFixed(2), +(inst.m * 180 / Math.PI).toFixed(1), +inst.opacity.toFixed(3), inst.visible ? 1 : 0, inst.C ?? 0, inst.Nb, inst.Ob]);
      }
    });
    const [hp, hk] = __g('HP'), [kr, kk] = __g('KR');
    return { t: __tick, hp: hp[hk], kr: kr[kk], o: objs };
  };
}, names);
const total = Math.round(parseFloat(secs) * 60);
const frames = [];
// Dismiss the "ready?" gate: hold z until the heart becomes visible.
let start = -1;
let seeded = false;
for (let i = 0; i < 4000 && start < 0; i++) {
  if (!seeded && await p.evaluate(() => __gv.find(o => o.name === 'SimulatorMode').data === 2)) { await p.evaluate(() => __reseed()); await p.evaluate(() => { __rndLog = []; }); seeded = true; }
  if (i % 20 === 0) await p.keyboard.down('z');
  if (i % 20 === 10) await p.keyboard.up('z');
  await p.evaluate(() => __step());
  const vis = await p.evaluate(() => { const h = cr_getC2Runtime().p[54].d[0]; return h && h.visible; });
  if (vis) start = await p.evaluate(() => __tick);
}
await p.keyboard.up('z');
for (let k = 0; k < total; k++) {
  for (const [tk, act, key] of inputs) if (tk === k) await (act === 'down' ? p.keyboard.down(key) : p.keyboard.up(key));
  const f = await p.evaluate(() => { __step(); const [o, k] = __g('HP'); const s = __snap(); if (o[k] < 20) o[k] = 92; return s; });
  f.t -= start;
  frames.push(f);
  if (shots.includes(f.t)) await p.screenshot({ path: `shots/${attack}_c2_${f.t}.png` });
}
const rl = await p.evaluate(() => __rndLog.slice(-400)); fs.writeFileSync(out + '.rnd', JSON.stringify(rl.map(([t, s, u]) => [t - start, s, u])));
const sounds = (await p.evaluate(() => __sounds)).map(([t, n, l]) => [t - start, n, l]);
fs.writeFileSync(out, JSON.stringify({ attack, start, frames, sounds }));
console.log(attack, 'start tick', start, 'frames', frames.length, 'sounds', sounds.length);
await b.close();
