/// The QR code reader the staff page uses to scan a winner's coupon: JavaScript, put into the
/// page as it is served (`SettingsWebPage.html`). It is here, and not a browser feature, because
/// the page is served over plain HTTP on the bar's Wi-Fi, where a phone's browser offers neither
/// a live camera nor its own barcode reader. `Tools/qr` has what checks it against made-up photographs.
enum QRReaderScript {
    static let js = #"""
// Reads a QR code out of a photograph: enough of the standard for the codes this app makes
// (versions 1 to 6, any error correction level, numbers, capitals or bytes). The staff page is
// served over plain HTTP on the bar's Wi-Fi, where a browser offers no live camera and no
// built-in barcode reader, so the page takes a photo and reads it here.
var GoatQR = (function () {
  'use strict';

  // MARK: Reed-Solomon over GF(256), as QR codes use it

  var EXP = new Array(512), LOG = new Array(256);
  (function () {
    var x = 1, i;
    for (i = 0; i < 255; i++) { EXP[i] = x; LOG[x] = i; x <<= 1; if (x & 256) { x ^= 0x11D; } }
    for (i = 255; i < 512; i++) { EXP[i] = EXP[i - 255]; }
  })();
  function mul(a, b) { return a && b ? EXP[LOG[a] + LOG[b]] : 0; }
  function div(a, b) { return a ? EXP[(LOG[a] + 255 - LOG[b]) % 255] : 0; }
  function evaluate(poly, x) {   // coefficients from the constant term up
    var y = 0;
    for (var i = poly.length - 1; i >= 0; i--) { y = mul(y, x) ^ poly[i]; }
    return y;
  }

  // Corrects one block in place (data then check bytes). False if it is past mending.
  function correct(block, checks) {
    var n = block.length, syndromes = [], clean = true, i, j;
    for (i = 0; i < checks; i++) {
      var s = 0;
      for (j = 0; j < n; j++) { s = mul(s, EXP[i]) ^ block[j]; }
      syndromes.push(s);
      if (s) { clean = false; }
    }
    if (clean) { return true; }
    // Berlekamp-Massey: the polynomial whose roots say where the errors are.
    var sigma = [1], last = [1], errors = 0, gap = 1, lastDelta = 1;
    for (i = 0; i < checks; i++) {
      var delta = syndromes[i];
      for (j = 1; j <= errors; j++) { delta ^= mul(sigma[j] || 0, syndromes[i - j]); }
      if (!delta) { gap++; continue; }
      var before = sigma.slice(), scale = div(delta, lastDelta);
      while (sigma.length < last.length + gap) { sigma.push(0); }
      for (j = 0; j < last.length; j++) { sigma[j + gap] ^= mul(scale, last[j]); }
      if (2 * errors <= i) { errors = i + 1 - errors; last = before; lastDelta = delta; gap = 1; } else { gap++; }
    }
    if (errors * 2 > checks) { return false; }
    // What each error is worth (Forney), from omega = syndromes x sigma, cut to `checks` terms.
    var omega = [];
    for (i = 0; i < checks; i++) {
      var term = 0;
      for (j = 0; j <= i && j < sigma.length; j++) { term ^= mul(sigma[j], syndromes[i - j]); }
      omega.push(term);
    }
    var slope = [];
    for (i = 1; i < sigma.length; i += 2) { slope[i - 1] = sigma[i]; if (i < sigma.length - 1) { slope[i] = 0; } }
    if (!slope.length) { return false; }
    var found = 0;
    for (var at = 0; at < n; at++) {
      var power = n - 1 - at, inverse = EXP[(255 - power % 255) % 255];
      if (evaluate(sigma, inverse) !== 0) { continue; }
      var below = evaluate(slope, inverse);
      if (!below) { return false; }
      block[at] ^= mul(EXP[power % 255], div(evaluate(omega, inverse), below));
      found++;
    }
    if (found !== errors) { return false; }
    for (i = 0; i < checks; i++) {
      var left = 0;
      for (j = 0; j < n; j++) { left = mul(left, EXP[i]) ^ block[j]; }
      if (left) { return false; }
    }
    return true;
  }

  // MARK: From a grid of modules to text

  // Check bytes per block, then [how many blocks, data bytes in each] once or twice.
  var BLOCKS = {
    1: { L: [7, [1, 19]], M: [10, [1, 16]], Q: [13, [1, 13]], H: [17, [1, 9]] },
    2: { L: [10, [1, 34]], M: [16, [1, 28]], Q: [22, [1, 22]], H: [28, [1, 16]] },
    3: { L: [15, [1, 55]], M: [26, [1, 44]], Q: [18, [2, 17]], H: [22, [2, 13]] },
    4: { L: [20, [1, 80]], M: [18, [2, 32]], Q: [26, [2, 24]], H: [16, [4, 9]] },
    5: { L: [26, [1, 108]], M: [24, [2, 43]], Q: [18, [2, 15], [2, 16]], H: [22, [2, 11], [2, 12]] },
    6: { L: [18, [2, 68]], M: [16, [4, 27]], Q: [24, [4, 19]], H: [28, [4, 15]] }
  };
  var MASKS = [
    function (x, y) { return (x + y) % 2 === 0; },
    function (x, y) { return y % 2 === 0; },
    function (x, y) { return x % 3 === 0; },
    function (x, y) { return (x + y) % 3 === 0; },
    function (x, y) { return (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0; },
    function (x, y) { return x * y % 2 + x * y % 3 === 0; },
    function (x, y) { return (x * y % 2 + x * y % 3) % 2 === 0; },
    function (x, y) { return ((x + y) % 2 + x * y % 3) % 2 === 0; }
  ];
  var ALNUM = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:';

  function formatCode(data) {
    var rem = data;
    for (var i = 0; i < 10; i++) { rem = (rem << 1) ^ ((rem >>> 9) * 0x537); }
    return ((data << 10) | rem) ^ 0x5412;
  }
  function bitsSet(value) { var count = 0; while (value) { count += value & 1; value >>>= 1; } return count; }

  // Which modules hold patterns and format bits, not data.
  function isFixed(x, y, size) {
    if (x === 6 || y === 6) { return true; }
    if ((x <= 8 && y <= 8) || (x >= size - 8 && y <= 8) || (x <= 8 && y >= size - 8)) { return true; }
    return size > 21 && Math.abs(x - (size - 7)) <= 2 && Math.abs(y - (size - 7)) <= 2;
  }

  // What a module must be if it belongs to a finder, a separator, a timing line or the
  // alignment square: 1 dark, 0 light, -1 anything.
  function expected(x, y, size) {
    var corners = [[3, 3], [size - 4, 3], [3, size - 4]];
    for (var i = 0; i < 3; i++) {
      var reach = Math.max(Math.abs(x - corners[i][0]), Math.abs(y - corners[i][1]));
      if (reach <= 4) { return reach === 2 || reach === 4 ? 0 : 1; }
    }
    if (size > 21) {
      var ring = Math.max(Math.abs(x - (size - 7)), Math.abs(y - (size - 7)));
      if (ring <= 2) { return ring === 1 ? 0 : 1; }
    }
    if (x === 6) { return y % 2 === 0 ? 1 : 0; }
    if (y === 6) { return x % 2 === 0 ? 1 : 0; }
    return -1;
  }

  // `get(x, y)` says whether a module is dark. Returns the text, or null.
  function decodeMatrix(get, size) {
    var version = (size - 17) / 4;
    if (!BLOCKS[version]) { return null; }
    var i, x, y, first = 0, second = 0;
    for (i = 0; i <= 5; i++) { if (get(8, i)) { first |= 1 << i; } }
    if (get(8, 7)) { first |= 1 << 6; }
    if (get(8, 8)) { first |= 1 << 7; }
    if (get(7, 8)) { first |= 1 << 8; }
    for (i = 9; i < 15; i++) { if (get(14 - i, 8)) { first |= 1 << i; } }
    for (i = 0; i < 8; i++) { if (get(size - 1 - i, 8)) { second |= 1 << i; } }
    for (i = 8; i < 15; i++) { if (get(8, size - 15 + i)) { second |= 1 << i; } }
    var format = -1, distance = 4;
    for (i = 0; i < 32; i++) {
      var code = formatCode(i), off = Math.min(bitsSet(code ^ first), bitsSet(code ^ second));
      if (off < distance) { distance = off; format = i; }
    }
    if (format < 0) { return null; }
    var level = 'MLHQ'.charAt(format >> 3), mask = MASKS[format & 7];
    var plan = BLOCKS[version][level], checks = plan[0], blocks = [], total = 0;
    for (i = 1; i < plan.length; i++) {
      for (var b = 0; b < plan[i][0]; b++) { blocks.push({ data: plan[i][1], bytes: [] }); total += plan[i][1] + checks; }
    }
    // The bytes, as they zigzag up and down the columns from the bottom right.
    var bytes = [], current = 0, filled = 0;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right === 6) { right = 5; }
      for (var step = 0; step < size; step++) {
        for (var side = 0; side < 2; side++) {
          x = right - side;
          y = ((right + 1) & 2) === 0 ? size - 1 - step : step;
          if (isFixed(x, y, size) || bytes.length >= total) { continue; }
          current = (current << 1) | ((get(x, y) ? 1 : 0) ^ (mask(x, y) ? 1 : 0));
          if (++filled === 8) { bytes.push(current); current = 0; filled = 0; }
        }
      }
    }
    if (bytes.length < total) { return null; }
    // Dealt out to the blocks a byte at a time: data first, then check bytes.
    var at = 0, longest = blocks[blocks.length - 1].data;
    for (i = 0; i < longest; i++) {
      blocks.forEach(function (block) { if (i < block.data) { block.bytes[i] = bytes[at++]; } });
    }
    for (i = 0; i < checks; i++) {
      blocks.forEach(function (block) { block.bytes[block.data + i] = bytes[at++]; });
    }
    var data = [];
    for (i = 0; i < blocks.length; i++) {
      if (!correct(blocks[i].bytes, checks)) { return null; }
      data = data.concat(blocks[i].bytes.slice(0, blocks[i].data));
    }
    return parse(data);
  }

  function parse(data) {
    var position = 0, limit = data.length * 8, text = '';
    function take(count) {
      var value = 0;
      for (var i = 0; i < count; i++) {
        value = (value << 1) | (position < limit ? (data[position >> 3] >> (7 - (position & 7))) & 1 : 0);
        position++;
      }
      return value;
    }
    while (position + 4 <= limit) {
      var mode = take(4), count, i;
      if (mode === 0) { break; }
      if (mode === 1) {
        count = take(10);
        for (; count >= 3; count -= 3) { text += ('00' + take(10)).slice(-3); }
        if (count === 2) { text += ('0' + take(7)).slice(-2); } else if (count === 1) { text += take(4); }
      } else if (mode === 2) {
        count = take(9);
        for (; count >= 2; count -= 2) { var pair = take(11); text += ALNUM.charAt(Math.floor(pair / 45)) + ALNUM.charAt(pair % 45); }
        if (count === 1) { text += ALNUM.charAt(take(6)); }
      } else if (mode === 4) {
        count = take(8);
        var raw = '';
        for (i = 0; i < count; i++) { raw += '%' + ('0' + take(8).toString(16)).slice(-2); }
        try { text += decodeURIComponent(raw); } catch (e) { text += unescape(raw); }
      } else if (mode === 7) {
        var lead = take(8);
        if (lead & 0x80) { take(lead & 0x40 ? 16 : 8); }
      } else { return null; }
      if (position > limit) { return null; }
    }
    return text;
  }

  // MARK: From a photograph to a grid of modules

  // Dark where a pixel is clearly below the average around it. `reach` is half the window.
  function binarize(gray, w, h, reach, percent) {
    var sums = new Float64Array((w + 1) * (h + 1)), x, y;
    for (y = 0; y < h; y++) {
      var row = 0;
      for (x = 0; x < w; x++) {
        row += gray[y * w + x];
        sums[(y + 1) * (w + 1) + x + 1] = sums[y * (w + 1) + x + 1] + row;
      }
    }
    var dark = new Uint8Array(w * h);
    for (y = 0; y < h; y++) {
      var top = Math.max(0, y - reach), bottom = Math.min(h, y + reach + 1);
      for (x = 0; x < w; x++) {
        var left = Math.max(0, x - reach), far = Math.min(w, x + reach + 1);
        var sum = sums[bottom * (w + 1) + far] - sums[top * (w + 1) + far] - sums[bottom * (w + 1) + left] + sums[top * (w + 1) + left];
        if (gray[y * w + x] * (bottom - top) * (far - left) * 100 < sum * (100 - percent)) { dark[y * w + x] = 1; }
      }
    }
    return dark;
  }

  // One threshold for the whole picture: the one that best splits it in two (Otsu).
  function binarizeWhole(gray, w, h) {
    var counts = new Array(256).fill(0), i, all = 0;
    for (i = 0; i < w * h; i++) { counts[gray[i]]++; all += gray[i]; }
    var below = 0, belowSum = 0, best = 0, cut = 127;
    for (i = 0; i < 256; i++) {
      below += counts[i]; belowSum += i * counts[i];
      var above = w * h - below;
      if (!below || !above) { continue; }
      var gap = belowSum / below - (all - belowSum) / above, spread = below * above * gap * gap;
      if (spread > best) { best = spread; cut = i; }
    }
    var dark = new Uint8Array(w * h);
    for (i = 0; i < w * h; i++) { if (gray[i] <= cut) { dark[i] = 1; } }
    return dark;
  }

  function like(counts) {   // dark, light, dark, light, dark in the proportions 1:1:3:1:1
    var total = counts[0] + counts[1] + counts[2] + counts[3] + counts[4];
    if (total < 7) { return false; }
    var unit = total / 7, slack = unit * 0.7;
    return Math.abs(counts[0] - unit) < slack && Math.abs(counts[1] - unit) < slack && Math.abs(counts[2] - 3 * unit) < 3 * slack
      && Math.abs(counts[3] - unit) < slack && Math.abs(counts[4] - unit) < slack;
  }

  // Walks out from a finder's middle along one line and returns where its middle really is
  // on that line, and how long the whole pattern is: null if it is not a finder this way.
  function crossCheck(dark, w, h, cx, cy, dx, dy, most) {
    var counts = [0, 0, 0, 0, 0], x = cx, y = cy;
    function inside() { return x >= 0 && y >= 0 && x < w && y < h; }
    if (!inside() || !dark[y * w + x]) { return null; }
    while (inside() && dark[y * w + x]) { counts[2]++; x -= dx; y -= dy; }
    while (inside() && !dark[y * w + x] && counts[1] <= most) { counts[1]++; x -= dx; y -= dy; }
    while (inside() && dark[y * w + x] && counts[0] <= most) { counts[0]++; x -= dx; y -= dy; }
    if (!counts[1] || !counts[0] || counts[1] > most || counts[0] > most) { return null; }
    x = cx + dx; y = cy + dy;
    while (inside() && dark[y * w + x]) { counts[2]++; x += dx; y += dy; }
    while (inside() && !dark[y * w + x] && counts[3] <= most) { counts[3]++; x += dx; y += dy; }
    while (inside() && dark[y * w + x] && counts[4] <= most) { counts[4]++; x += dx; y += dy; }
    if (!counts[3] || !counts[4] || counts[3] > most || counts[4] > most || !like(counts)) { return null; }
    var end = (dx ? x : y), total = counts[0] + counts[1] + counts[2] + counts[3] + counts[4];
    return { middle: end - counts[4] - counts[3] - counts[2] / 2, total: total };
  }

  function findFinders(dark, w, h) {
    var found = [];
    for (var y = 0; y < h; y++) {
      var runs = [], start = 0, x;
      for (x = 1; x <= w; x++) {
        if (x === w || dark[y * w + x] !== dark[y * w + x - 1]) { runs.push([start, x - start, dark[y * w + start]]); start = x; }
      }
      for (var r = 0; r + 4 < runs.length; r++) {
        if (!runs[r][2]) { continue; }
        var counts = [runs[r][1], runs[r + 1][1], runs[r + 2][1], runs[r + 3][1], runs[r + 4][1]];
        if (!like(counts)) { continue; }
        var across = counts[0] + counts[1] + counts[2] + counts[3] + counts[4];
        var cx = Math.floor(runs[r + 2][0] + counts[2] / 2);
        var down = crossCheck(dark, w, h, cx, y, 0, 1, across);
        if (!down) { continue; }
        var cy = Math.floor(down.middle);
        var level = crossCheck(dark, w, h, cx, cy, 1, 0, across);
        if (!level) { continue; }
        var px = level.middle, py = down.middle, unit = (level.total + down.total) / 14, merged = false;
        for (var f = 0; f < found.length; f++) {
          var known = found[f];
          if (Math.abs(known.x - px) < known.unit * 2 && Math.abs(known.y - py) < known.unit * 2) {
            known.x = (known.x * known.seen + px) / (known.seen + 1);
            known.y = (known.y * known.seen + py) / (known.seen + 1);
            known.unit = (known.unit * known.seen + unit) / (known.seen + 1);
            known.seen++;
            merged = true;
            break;
          }
        }
        if (!merged) { found.push({ x: px, y: py, unit: unit, seen: 1 }); }
      }
    }
    return found.filter(function (finder) { return finder.seen >= 2; });
  }

  function distance(a, b) { return Math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)); }

  // Every three finders that could be the corners of one code, most square first, each as
  // { topLeft, topRight, bottomLeft }.
  function corners(found) {
    found = found.slice().sort(function (a, b) { return b.seen - a.seen; }).slice(0, 12);
    var sets = [];
    for (var i = 0; i < found.length; i++) {
      for (var j = i + 1; j < found.length; j++) {
        for (var k = j + 1; k < found.length; k++) {
          var three = [found[i], found[j], found[k]];
          var units = three.map(function (finder) { return finder.unit; });
          if (Math.max.apply(null, units) > 1.8 * Math.min.apply(null, units)) { continue; }
          // The corner opposite the longest side is the top left.
          var sides = [distance(three[1], three[2]), distance(three[0], three[2]), distance(three[0], three[1])];
          var top = sides.indexOf(Math.max.apply(null, sides));
          var a = three[(top + 1) % 3], b = three[(top + 2) % 3], corner = three[top];
          var one = distance(corner, a), two = distance(corner, b), far = sides[top];
          if (Math.min(one, two) < 9 * units[0]) { continue; }   // closer than a version 1 code's finders
          var score = Math.abs(one - two) / Math.max(one, two) + Math.abs(far - Math.sqrt(one * one + two * two)) / far;
          if (score > 0.6) { continue; }
          var turn = (a.x - corner.x) * (b.y - corner.y) - (a.y - corner.y) * (b.x - corner.x);
          sets.push({ topLeft: corner, topRight: turn > 0 ? a : b, bottomLeft: turn > 0 ? b : a, score: score });
        }
      }
    }
    return sets.sort(function (a, b) { return a.score - b.score; }).slice(0, 6);
  }

  // The eight numbers that carry four points of the code onto four points of the picture.
  function projection(from, to) {
    var rows = [], i, j, k;
    for (i = 0; i < 4; i++) {
      var u = from[i][0], v = from[i][1], x = to[i][0], y = to[i][1];
      rows.push([u, v, 1, 0, 0, 0, -u * x, -v * x, x]);
      rows.push([0, 0, 0, u, v, 1, -u * y, -v * y, y]);
    }
    for (i = 0; i < 8; i++) {
      var pivot = i;
      for (j = i + 1; j < 8; j++) { if (Math.abs(rows[j][i]) > Math.abs(rows[pivot][i])) { pivot = j; } }
      if (Math.abs(rows[pivot][i]) < 1e-9) { return null; }
      var swap = rows[i]; rows[i] = rows[pivot]; rows[pivot] = swap;
      for (j = 0; j < 8; j++) {
        if (j === i) { continue; }
        var factor = rows[j][i] / rows[i][i];
        for (k = i; k < 9; k++) { rows[j][k] -= factor * rows[i][k]; }
      }
    }
    return rows.map(function (row, index) { return row[8] / row[index]; });
  }

  function sampler(dark, w, h, p) {
    return function (u, v) {
      var scale = p[6] * u + p[7] * v + 1;
      var x = Math.round((p[0] * u + p[1] * v + p[2]) / scale), y = Math.round((p[3] * u + p[4] * v + p[5]) / scale);
      return x >= 0 && y >= 0 && x < w && y < h ? dark[y * w + x] : 0;
    };
  }

  // How much of what must be there (finders, timing lines, the alignment square) is there.
  function fit(sample, size, known) {
    var right = 0;
    for (var i = 0; i < known.length; i++) {
      if (sample(known[i][0] + 0.5, known[i][1] + 0.5) === known[i][2]) { right += known[i][3]; }
    }
    return right;
  }

  // Tries to read one code of `size` modules whose finders are at these three places.
  function readAt(dark, w, h, set, size) {
    var known = [], weight = 0, x, y;
    for (y = -1; y <= size; y++) {
      for (x = -1; x <= size; x++) {
        var outside = x < 0 || y < 0 || x >= size || y >= size;
        var want = outside ? ((x <= 7 && y <= 7) || (x >= size - 8 && y <= 7) || (x <= 7 && y >= size - 8) ? 0 : -1) : expected(x, y, size);
        if (want < 0) { continue; }
        // The alignment square says the most about the far corner, which no finder marks.
        var heavy = !outside && size > 21 && Math.abs(x - (size - 7)) <= 2 && Math.abs(y - (size - 7)) <= 2 ? 4 : 1;
        known.push([x, y, want, heavy]);
        weight += heavy;
      }
    }
    var tl = set.topLeft, tr = set.topRight, bl = set.bottomLeft, span = size - 7;
    var ux = (tr.x - tl.x) / span, uy = (tr.y - tl.y) / span, vx = (bl.x - tl.x) / span, vy = (bl.y - tl.y) / span;
    // The fourth point: the middle of the alignment square, or of where a fourth finder would be.
    var fourth = size > 21 ? size - 6.5 : size - 3.5, along = fourth - 3.5;
    var guess = [tl.x + (ux + vx) * along, tl.y + (uy + vy) * along];
    var from = [[3.5, 3.5], [size - 3.5, 3.5], [3.5, size - 3.5], [fourth, fourth]];
    var points = [[tl.x, tl.y], [tr.x, tr.y], [bl.x, bl.y], guess.slice()];
    function score(candidate) {
      var p = projection(from, candidate);
      return p ? fit(sampler(dark, w, h, p), size, known) : -1;
    }
    // Where the far corner really is: a photo taken at an angle pulls it in or pushes it out.
    var best = score(points), bestAt = [0, 0], du, dv;
    for (var ring = 0.5; ring <= 5; ring += 0.5) {
      for (du = -ring; du <= ring; du += 0.5) {
        for (dv = -ring; dv <= ring; dv += 0.5) {
          if (Math.max(Math.abs(du), Math.abs(dv)) !== ring) { continue; }
          var tried = points.slice(0, 3).concat([[guess[0] + du * ux + dv * vx, guess[1] + du * uy + dv * vy]]);
          var got = score(tried);
          if (got > best) { best = got; bestAt = [du, dv]; }
        }
      }
    }
    points[3] = [guess[0] + bestAt[0] * ux + bestAt[1] * vx, guess[1] + bestAt[0] * uy + bestAt[1] * vy];
    // Then nudge all four, a fraction of a module at a time, while that makes it fit better.
    var nudges = [0.5, 0.25];
    for (var n = 0; n < nudges.length; n++) {
      var better = true, rounds = 0;
      while (better && rounds++ < 4) {
        better = false;
        for (var point = 0; point < 4; point++) {
          var moves = [[ux, uy], [-ux, -uy], [vx, vy], [-vx, -vy]];
          for (var m = 0; m < 4; m++) {
            var moved = points.map(function (xy) { return xy.slice(); });
            moved[point][0] += moves[m][0] * nudges[n];
            moved[point][1] += moves[m][1] * nudges[n];
            var now = score(moved);
            if (now > best) { best = now; points = moved; better = true; }
          }
        }
      }
    }
    if (best < weight * 0.82) { return null; }
    var p = projection(from, points);
    if (!p) { return null; }
    var sample = sampler(dark, w, h, p);
    // Each module by a vote of five points inside it.
    var spots = [[0.5, 0.5], [0.3, 0.3], [0.7, 0.3], [0.3, 0.7], [0.7, 0.7]], grid = new Uint8Array(size * size);
    for (y = 0; y < size; y++) {
      for (x = 0; x < size; x++) {
        var votes = 0;
        for (var s = 0; s < 5; s++) { votes += sample(x + spots[s][0], y + spots[s][1]); }
        grid[y * size + x] = votes >= 3 ? 1 : 0;
      }
    }
    return { text: decodeMatrix(function (gx, gy) { return grid[gy * size + gx] === 1; }, size), fit: best / weight };
  }

  function readBinary(dark, w, h) {
    var sets = corners(findFinders(dark, w, h));
    for (var i = 0; i < sets.length; i++) {
      var set = sets[i], unit = (set.topLeft.unit + set.topRight.unit + set.bottomLeft.unit) / 3;
      var across = (distance(set.topLeft, set.topRight) + distance(set.topLeft, set.bottomLeft)) / 2;
      var version = Math.round((across / unit + 7 - 17) / 4);
      // The size it looks like first, then one either side.
      var order = [version, version + 1, version - 1, version + 2, version - 2];
      for (var v = 0; v < order.length; v++) {
        if (!BLOCKS[order[v]]) { continue; }
        var result = readAt(dark, w, h, set, order[v] * 4 + 17);
        if (result && result.text !== null && result.text !== '') { return result.text; }
      }
    }
    return null;
  }

  // The text of the first QR code found in a greyscale picture (one byte a pixel), or null.
  function read(gray, w, h) {
    var reach = Math.max(8, Math.round(Math.max(w, h) / 16));
    var ways = [
      function () { return binarize(gray, w, h, reach, 12); },
      function () { return binarizeWhole(gray, w, h); },
      function () { return binarize(gray, w, h, reach * 2, 8); },
      function () { return binarize(gray, w, h, Math.max(6, Math.round(reach / 2)), 15); }
    ];
    for (var i = 0; i < ways.length; i++) {
      var text = readBinary(ways[i](), w, h);
      if (text !== null) { return text; }
    }
    return null;
  }

  return { read: read, decodeMatrix: decodeMatrix, correct: correct };
})();
"""#
}
