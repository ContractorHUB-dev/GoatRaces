// Checks the reader against codes from CoreImage: clean grids, damaged grids, and made-up photographs.
const fs = require('fs'), vm = require('vm');
vm.runInThisContext(fs.readFileSync(process.argv[2], 'utf8') + '\nglobalThis.GoatQR = GoatQR;');
const codes = fs.readFileSync(process.argv[3], 'utf8').trim().split('\n').map(JSON.parse);
let seed = 12345;
function rnd() { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; }
let failures = 0;
function check(what, ok) { if (!ok) { failures++; console.log('FAIL', what); } }

// 1. Clean grids (CoreImage leaves one light module all round).
for (const c of codes) {
  const n = c.size - 2, get = (x, y) => c.rows[y + 1][x + 1] === '1';
  check('grid ' + c.level + ' ' + c.text, GoatQR.decodeMatrix(get, n) === c.text);
}
// 2. Damaged grids: a few wrong modules must be mended, a wrecked one must not read as something else.
let mended = 0, tried = 0, lies = 0;
for (const c of codes) {
  const n = c.size - 2;
  for (let round = 0; round < 30; round++) {
    const flips = new Set();
    const many = round < 20 ? 1 + Math.floor(rnd() * 3) : 60 + Math.floor(rnd() * 60);
    while (flips.size < many) { flips.add(Math.floor(rnd() * n) + ',' + Math.floor(rnd() * n)); }
    const get = (x, y) => (c.rows[y + 1][x + 1] === '1') !== flips.has(x + ',' + y);
    const text = GoatQR.decodeMatrix(get, n);
    if (round < 20) { tried++; if (text === c.text) { mended++; } else if (text !== null) { lies++; } }
    else if (text !== null && text !== c.text) { lies++; }
  }
}
console.log('damaged grids mended:', mended, 'of', tried, '| wrong readings:', lies);
check('wrong readings', lies === 0);

// 3. Photographs: the code on a white card, somewhere in a cluttered frame, at an angle, blurred, unevenly lit.
function solve(from, to) {
  const rows = [];
  for (let i = 0; i < 4; i++) { const [u, v] = from[i], [x, y] = to[i]; rows.push([u, v, 1, 0, 0, 0, -u * x, -v * x, x]); rows.push([0, 0, 0, u, v, 1, -u * y, -v * y, y]); }
  for (let i = 0; i < 8; i++) {
    let p = i; for (let j = i + 1; j < 8; j++) if (Math.abs(rows[j][i]) > Math.abs(rows[p][i])) p = j;
    [rows[i], rows[p]] = [rows[p], rows[i]];
    for (let j = 0; j < 8; j++) { if (j === i) continue; const f = rows[j][i] / rows[i][i]; for (let k = i; k < 9; k++) rows[j][k] -= f * rows[i][k]; }
  }
  return rows.map((r, i) => r[8] / r[i]);
}
function photo(c, o) {
  const w = o.w, h = o.h, n = c.size, card = n + 2 * o.margin;   // modules across the white card
  const cx = w * o.cx, cy = h * o.cy, half = o.scale * Math.min(w, h) / 2, a = o.angle;
  const corners = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([sx, sy], i) => {
    const k = 1 + o.skew[i];
    const x = sx * half * k, y = sy * half * k;
    return [cx + x * Math.cos(a) - y * Math.sin(a), cy + x * Math.sin(a) + y * Math.cos(a)];
  });
  // picture -> card coordinates
  const p = solve(corners, [[0, 0], [card, 0], [card, card], [0, card]]);
  const img = new Float64Array(w * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    let value = 0;
    const sub = o.sub;
    for (let sy = 0; sy < sub; sy++) for (let sx = 0; sx < sub; sx++) {
      const px = x + (sx + 0.5) / sub - 0.5, py = y + (sy + 0.5) / sub - 0.5;
      const s = p[6] * px + p[7] * py + 1, u = (p[0] * px + p[1] * py + p[2]) / s, v = (p[3] * px + p[4] * py + p[5]) / s;
      let g;
      if (u < 0 || v < 0 || u >= card || v >= card) {
        // clutter: stripes and blocks behind the phone
        g = o.clutter ? (((Math.floor(px / 23) + Math.floor(py / 31)) % 3 === 0) ? 60 : ((Math.floor((px + py) / 9) % 5 === 0) ? 200 : 120)) : 90;
      } else {
        const mx = Math.floor(u - o.margin), my = Math.floor(v - o.margin);
        g = (mx >= 0 && my >= 0 && mx < n && my < n && c.rows[my][mx] === '1') ? o.black : o.white;
      }
      value += g;
    }
    img[y * w + x] = value / (sub * sub);
  }
  // blur
  let cur = img;
  for (let pass = 0; pass < o.blur; pass++) {
    const next = new Float64Array(w * h);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      let s = 0, k = 0;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) { const xx = x + dx, yy = y + dy; if (xx >= 0 && yy >= 0 && xx < w && yy < h) { s += cur[yy * w + xx]; k++; } }
      next[y * w + x] = s / k;
    }
    cur = next;
  }
  const out = new Uint8ClampedArray(w * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const light = 1 - o.shade * (x / w) - o.shade * 0.5 * (y / h);
    out[y * w + x] = cur[y * w + x] * light + (rnd() - 0.5) * 2 * o.noise;
  }
  return out;
}
const mine = codes.filter(c => c.text.startsWith('HTTP://') && c.level === 'M');
const sets = [
  ['square on, sharp', { scale: [0.45, 0.9], angle: 0.05, skew: 0, blur: [0, 1], noise: 4, shade: 0.1 }],
  ['turned any way', { scale: [0.4, 0.8], angle: Math.PI, skew: 0.03, blur: [0, 2], noise: 8, shade: 0.2 }],
  ['at an angle', { scale: [0.4, 0.8], angle: 0.5, skew: 0.12, blur: [1, 2], noise: 8, shade: 0.3 }],
  ['steep angle', { scale: [0.45, 0.8], angle: 0.5, skew: 0.22, blur: [1, 2], noise: 8, shade: 0.3 }],
  ['small and soft', { scale: [0.2, 0.35], angle: 0.4, skew: 0.06, blur: [1, 3], noise: 10, shade: 0.3 }],
  ['dim and noisy', { scale: [0.4, 0.8], angle: 0.4, skew: 0.08, blur: [2, 4], noise: 18, shade: 0.5, black: 70, white: 190 }],
];
const per = Number(process.argv[4] || 30);
for (const [name, s] of sets) {
  let ok = 0, wrong = 0, ms = 0;
  for (let i = 0; i < per; i++) {
    const c = i % 4 === 3 ? codes[Math.floor(rnd() * codes.length)] : mine[i % mine.length];
    const o = {
      w: 640 + Math.floor(rnd() * 3) * 120, h: 640 + Math.floor(rnd() * 3) * 160, cx: 0.42 + rnd() * 0.16, cy: 0.42 + rnd() * 0.16,
      scale: s.scale[0] + rnd() * (s.scale[1] - s.scale[0]), angle: (rnd() - 0.5) * 2 * s.angle, skew: [0, 0, 0, 0].map(() => (rnd() - 0.5) * 2 * s.skew),
      blur: s.blur[0] + Math.floor(rnd() * (s.blur[1] - s.blur[0] + 1)), noise: s.noise, shade: rnd() * s.shade, margin: 2 + Math.floor(rnd() * 3),
      black: s.black || 25, white: s.white || 235, clutter: rnd() < 0.7, sub: 2,
    };
    const gray = photo(c, o), t0 = Date.now(), text = GoatQR.read(gray, o.w, o.h);
    ms += Date.now() - t0;
    if (text === c.text) ok++; else if (text !== null) { wrong++; console.log('  WRONG', JSON.stringify(text), 'for', c.text); }
  }
  console.log(name.padEnd(18), ok + '/' + per, 'read', wrong ? wrong + ' wrong' : '', '| ' + Math.round(ms / per) + ' ms each');
  check('wrong readings in ' + name, wrong === 0);
}
console.log(failures ? failures + ' FAILURES' : 'no failures');
