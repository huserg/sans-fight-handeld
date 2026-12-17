// Injected before the C2 runtime: deterministic 60 fps clock, manual frame stepping, sound log.
(() => {
  let now = 1000;
  const rafQ = [];
  let rafId = 1;
  performance.now = () => now;
  const D = Date.now.bind(Date), base = D();
  Date.now = () => base + now;
  window.requestAnimationFrame = window.webkitRequestAnimationFrame = (cb) => { rafQ.push([rafId, cb]); return rafId++; };
  window.cancelAnimationFrame = (id) => { const i = rafQ.findIndex(e => e[0] === id); if (i >= 0) rafQ.splice(i, 1); };
  const realSetTimeout = window.setTimeout;
  // Shared MINSTD generator: products stay below 2^53 so JS and Lua agree bit for bit.
  let seed = 12345;
  // Only the random() expression (the VM's RND) reads the shared stream: other callers
  // (choose() in the screen shake) have no counterpart in the port.
  let other = 777;
  window.__rndLog = [];
  Math.random = () => {
    const caller = (new Error().stack.split('\n')[2] || '').trim();
    if (!/\bp\.random\b/.test(caller)) { other = (other * 48271) % 2147483647; return other / 2147483647; }
    seed = (seed * 48271) % 2147483647;
    window.__rndLog.push([window.__tick, caller.slice(0, 60), seed / 2147483647]);
    return seed / 2147483647;
  };
  window.__reseed = () => { seed = 12345; window.__rndCalls = 0; };
  window.__sounds = [];
  window.__tick = 0;
  window.__step = () => {
    now += 1000 / 60;
    window.__tick++;
    const q = rafQ.splice(0);
    for (const [, cb] of q) cb(now);
  };
  // Sound log: map decoded buffers to their URL, then log each start.
  const bufUrl = new WeakMap();
  const pendingUrl = new WeakMap();
  const oOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (m, u) { this.__url = u; return oOpen.apply(this, arguments); };
  const AC = window.AudioContext || window.webkitAudioContext;
  if (AC) {
    const oDecode = AC.prototype.decodeAudioData;
    AC.prototype.decodeAudioData = function (data, ok, err) {
      const url = pendingUrl.get(data);
      const wrap = (b) => { bufUrl.set(b, url); ok && ok(b); return b; };
      const r = oDecode.call(this, data, wrap, err);
      if (r && r.then) return r.then(b => { bufUrl.set(b, url); return b; });
      return r;
    };
    const oStart = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function () {
      window.__sounds.push([window.__tick, String(bufUrl.get(this.buffer) || '?').replace(/^.*\//, ''), !!this.loop]);
      return oStart.apply(this, arguments);
    };
  }
  const respDesc = Object.getOwnPropertyDescriptor(XMLHttpRequest.prototype, 'response');
  Object.defineProperty(XMLHttpRequest.prototype, 'response', { get() { const r = respDesc.get.call(this); if (r instanceof ArrayBuffer) pendingUrl.set(r, this.__url); return r; } });
  const oPlay = HTMLMediaElement.prototype.play;
  HTMLMediaElement.prototype.play = function () {
    window.__sounds.push([window.__tick, String(this.currentSrc || this.src).replace(/^.*\//, ''), !!this.loop]);
    try { return oPlay.apply(this, arguments); } catch (e) { return Promise.resolve(); }
  };
})();
