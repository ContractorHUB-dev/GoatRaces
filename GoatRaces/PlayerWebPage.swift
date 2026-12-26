/// The page the Ready screen's QR code opens: sign up if the venue asks for it, pick a goat, watch
/// the TV, and if it wins the coupon appears here. One file, no outside resources; it talks to
/// /api/game, /api/signup and /api/pick.
/// Everything that came from staff (goat names, the prize) is put on the page as text, never as HTML.
enum PlayerWebPage {
    static let html = #"""
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Goat Races</title>
<style>
  :root { color-scheme: dark; --bg:#141416; --card:#1f1f23; --line:#34343a; --text:#f3ecdd; --dim:#a8a296; --accent:#ee6a2c; --gold:#f2b53a; }
  * { box-sizing: border-box; }
  body { margin:0; background:var(--bg); color:var(--text); font:17px/1.4 -apple-system, system-ui, "Segoe UI", Roboto, sans-serif; }
  header { padding:16px 18px 10px; text-align:center; }
  header img { width:64px; height:64px; object-fit:contain; background:#fff; border-radius:10px; display:block; margin:0 auto 8px; }
  #entry { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:14px; margin-bottom:14px; }
  #entry label { display:block; font-weight:700; margin-bottom:8px; }
  #entry input { width:100%; font:900 26px/1.2 ui-monospace, Menlo, monospace; letter-spacing:.2em; text-align:center; text-transform:uppercase; color:var(--text); background:#2a2a30; border:1px solid var(--line); border-radius:10px; padding:10px; }
  .count { text-align:center; font-weight:800; color:var(--gold); margin:0 0 12px; font-variant-numeric:tabular-nums; }
  header h1 { margin:0; font-size:30px; font-weight:900; letter-spacing:.06em; text-transform:uppercase; }
  header small { color:var(--dim); font-size:14px; }
  main { max-width:560px; margin:0 auto; padding:6px 14px 50px; }
  .prize { text-align:center; margin:4px 0 14px; }
  .prize small { display:block; color:var(--gold); font-weight:800; letter-spacing:.16em; text-transform:uppercase; font-size:12px; }
  .prize b { font-size:24px; color:var(--accent); text-transform:uppercase; letter-spacing:.02em; }
  h2 { margin:0 0 4px; font-size:21px; font-weight:800; text-align:center; }
  p.note { margin:4px 0 14px; color:var(--dim); font-size:15px; text-align:center; }
  p.warn { color:#ff9c8a; text-align:center; margin:0 0 12px; }
  .grid { display:grid; grid-template-columns:1fr 1fr; gap:10px; }
  .goat { display:flex; flex-direction:column; align-items:center; gap:4px; min-height:132px; padding:12px 8px; border-radius:16px; background:var(--card); border:2px solid var(--line); color:var(--text); font:inherit; text-align:center; }
  .goat.mine { border-color:var(--gold); background:#2c2616; }
  .goat[disabled] { opacity:1; }
  .num { width:48px; height:48px; border-radius:50%; display:flex; align-items:center; justify-content:center; font-weight:900; font-size:24px; color:#fff; text-shadow:0 1px 2px rgba(0,0,0,.5); }
  .goat b { font-size:16px; line-height:1.2; }
  .goat i { font-size:13px; color:var(--gold); }
  .goat small { font-size:12px; color:var(--dim); }
  .tag { font-size:11px; font-weight:800; letter-spacing:.12em; color:var(--gold); }
  .panel { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:18px; text-align:center; margin-bottom:14px; }
  .panel .num { margin:6px auto; width:64px; height:64px; font-size:32px; }
  .coupon { background:#fff7e2; color:#1b1710; border:3px dashed #1b1710; border-radius:16px; padding:18px 14px; text-align:center; margin-bottom:14px; }
  .coupon small { display:block; font-weight:800; letter-spacing:.16em; text-transform:uppercase; font-size:12px; color:#8a5a12; }
  .coupon b { display:block; font-size:26px; line-height:1.15; text-transform:uppercase; margin:4px 0; }
  .coupon code { display:block; font:900 38px/1.1 ui-monospace, Menlo, monospace; letter-spacing:.14em; margin:10px 0 4px; }
  .coupon p { margin:4px 0 0; font-size:14px; color:#5b5140; }
  .coupon img.qr { display:block; width:230px; height:230px; margin:12px auto 8px; padding:12px; background:#fff; border-radius:12px; image-rendering:pixelated; }
  .coupon button.redeem { display:block; width:100%; margin:14px 0 0; padding:13px; border:0; border-radius:12px; background:#1b1710; color:#fff7e2; font:inherit; font-weight:800; font-size:18px; }
  .coupon p.careful { margin:8px 0 0; color:#a3271a; font-weight:700; }
  #redeem { position:fixed; top:0; right:0; bottom:0; left:0; z-index:10; display:flex; align-items:center; justify-content:center; padding:18px; background:rgba(0,0,0,.78); }
  #redeem .box { width:100%; max-width:420px; background:var(--card); border:1px solid var(--line); border-radius:18px; padding:22px 18px; text-align:center; }
  #redeem b { display:block; margin:8px 0 12px; font-size:24px; line-height:1.15; color:var(--gold); text-transform:uppercase; }
  #redeem p { margin:0 0 14px; font-size:16px; }
  #redeem p.lose { color:#ff9c8a; font-weight:700; }
  #redeem button { display:block; width:100%; padding:14px; border-radius:12px; font:inherit; font-weight:800; font-size:18px; }
  #rdNo { border:0; background:var(--accent); color:#fff; }
  #rdYes { margin-top:12px; border:2px solid #ff9c8a; background:none; color:#ff9c8a; }
  #rdYes[disabled] { opacity:.45; }
  .coupon.used { background:#2a2a30; color:var(--dim); border-color:var(--line); }
  .coupon.used small, .coupon.used p { color:var(--dim); }
  .coupon.used code { text-decoration:line-through; font-size:24px; }
  #signup { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:16px 14px; margin-bottom:14px; }
  #signup label.field { display:block; font-weight:700; font-size:15px; margin:12px 0 6px; }
  #signup input[type=text], #signup input[type=email], #signup input[type=tel] { width:100%; font:inherit; color:var(--text); background:#2a2a30; border:1px solid var(--line); border-radius:10px; padding:11px 12px; }
  .agree { display:flex; gap:10px; align-items:flex-start; margin:8px 0 2px; font-size:13px; line-height:1.35; color:var(--dim); }
  .agree input { flex:none; width:24px; height:24px; margin:0; accent-color:var(--accent); }
  #suGo { width:100%; margin-top:14px; padding:14px; border:0; border-radius:12px; background:var(--accent); color:#fff; font-family:inherit; font-size:18px; font-weight:800; line-height:1.2; }
  #suGo[disabled] { opacity:.6; }
  button.link { display:block; width:100%; margin-top:10px; padding:8px; border:0; background:none; color:var(--dim); font:inherit; font-size:15px; text-decoration:underline; }
  button.send { display:block; width:100%; margin:4px 0 0; padding:14px; border:0; border-radius:14px; background:var(--accent); color:#fff; font:inherit; font-weight:800; font-size:18px; }
  .tiers { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:10px 14px; margin:0 0 14px; }
  .tiers p { display:flex; justify-content:space-between; gap:12px; margin:6px 0; }
  .tiers span { color:var(--gold); font-weight:700; text-align:right; }
  .home p { display:flex; align-items:center; gap:12px; margin:10px 0; text-align:left; }
  .home small { width:34px; color:var(--dim); font-weight:800; }
  .home .num { width:40px; height:40px; font-size:20px; margin:0; flex:none; }
  .fine { text-align:center; color:var(--dim); font-size:13px; margin:12px 0 0; }
  .fine a, .fine button { color:var(--dim); font:inherit; background:none; border:0; padding:0; text-decoration:underline; }
  #net { background:#3a2020; color:#ffb3a6; text-align:center; padding:8px; font-size:14px; }
  [hidden] { display:none !important; }
</style>
</head>
<body>
<div id="net" hidden>Can't reach the race. Are you still on the bar's Wi-Fi?</div>
<header><img id="logo" alt="" hidden><h1 id="event">Goat Races</h1><small id="venue"></small></header>
<main>
  <div id="coupons"></div>
  <div id="entry" hidden><label for="entryCode" id="entryLabel">Tonight's code, from your server</label><input id="entryCode" type="text" autocomplete="off" autocapitalize="characters" maxlength="8"></div>
  <form id="signup" hidden novalidate>
    <h2 id="suTitle">Sign up to play</h2>
    <p class="note" id="suNote"></p>
    <label class="field" for="suName">First name</label>
    <input id="suName" type="text" autocomplete="given-name" maxlength="60">
    <label class="field" for="suEmail">Email</label>
    <input id="suEmail" type="email" inputmode="email" autocomplete="email" autocapitalize="none" spellcheck="false" maxlength="120">
    <label class="agree"><input id="suEmailOK" type="checkbox"><span id="suEmailText"></span></label>
    <label class="field" for="suPhone">Mobile number</label>
    <input id="suPhone" type="tel" autocomplete="tel" maxlength="24">
    <label class="agree"><input id="suTextOK" type="checkbox"><span id="suTextText"></span></label>
    <p class="warn" id="suError" hidden></p>
    <button id="suGo" type="submit">Sign up and pick a goat</button>
    <button id="suSkip" type="button" class="link" hidden>Not now, just let me pick</button>
    <p class="fine" id="suPrivacyLine" hidden><a id="suPrivacy" target="_blank" rel="noopener noreferrer">Privacy policy</a></p>
  </form>
  <div id="stage"><p class="note">Rounding up the goats…</p></div>
  <p class="fine" id="mine" hidden><span id="mineText"></span> <button id="forget" type="button">Remove my details</button></p>
</main>
<div id="redeem" role="dialog" aria-modal="true" aria-labelledby="rdTitle" hidden><div class="box">
  <h2 id="rdTitle">Redeem this coupon now?</h2>
  <b id="rdPrize"></b>
  <p>Only do this at the bar, with your bartender watching.</p>
  <p class="lose">Once it's redeemed the coupon is used up. It can't be undone, and it can't be redeemed again.</p>
  <p class="warn" id="rdError" hidden></p>
  <button id="rdNo" type="button">Not yet, keep my coupon</button>
  <button id="rdYes" type="button">Redeem now</button>
</div></div>

<script>
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  // Reached by the public address, the bar's Wi-Fi has nothing to do with it.
  if (location.protocol === 'https:') { $('net').textContent = "Can't reach the race. Check your connection and try again."; }
  function el(tag, props, children) {
    var node = document.createElement(tag);
    Object.keys(props || {}).forEach(function (key) { node[key] = props[key]; });
    (children || []).forEach(function (child) { if (child) { node.append(child); } });
    return node;
  }

  // This phone's id: a random number its browser keeps. No name, no account.
  var player = '';
  try { player = localStorage.getItem('goatPlayer') || ''; } catch (e) {}
  if (!/^[a-f0-9]{32}$/.test(player)) {
    var bytes = new Uint8Array(16);
    crypto.getRandomValues(bytes);
    player = Array.prototype.map.call(bytes, function (b) { return ('0' + b.toString(16)).slice(-2); }).join('');
    try { localStorage.setItem('goatPlayer', player); } catch (e) {}
  }

  var state = null, shown = '', busy = false, problem = '', startsAt = 0, skipped = false;
  try { skipped = localStorage.getItem('goatSkip') === '1'; } catch (e) {}
  try { $('entryCode').value = localStorage.getItem('goatEntry') || ''; } catch (e) {}
  $('entryCode').oninput = function () { try { localStorage.setItem('goatEntry', $('entryCode').value); } catch (e) {} };
  $('logo').onload = function () { $('logo').hidden = false; };

  function call(method, path, body) {
    return fetch(path, {
      method: method,
      headers: { 'X-Player': player, 'Content-Type': 'application/json' },
      body: body ? JSON.stringify(body) : undefined
    }).then(function (response) {
      return response.json().then(function (data) { return { ok: response.ok, data: data }; });
    });
  }
  function refresh() {
    if (busy) { return; }
    call('GET', '/api/game').then(function (result) {
      $('net').hidden = true;
      if (result.ok) { take(result.data); }
    }).catch(function () { $('net').hidden = false; });
  }
  function take(data) {
    // The countdown ticks on its own; it is no reason to redraw the page.
    startsAt = data.startsIn == null ? 0 : Date.now() + data.startsIn * 1000;
    var steady = Object.assign({}, data, { startsIn: data.startsIn == null ? null : true });
    var text = JSON.stringify(steady) + problem;
    state = data;
    if (text === shown) { return; }   // nothing new: leave the page alone
    shown = text;
    render();
  }
  // A race with more than one goat to pick: taps build the order here, and it is sent when it is whole.
  var draft = [], draftFor = '';
  function drafting() {
    var key = state.round + '/' + state.places;
    if (draftFor !== key) { draftFor = key; draft = (state.order || []).slice(0, state.places); }
    return draft;
  }
  function saved() { return (state.order || []).length === state.places ? state.order : null; }
  function ordinal(place) { return ['1st', '2nd', '3rd', '4th'][place] || (place + 1) + 'th'; }
  // What stands between this phone and a pick: tonight's code, or signing up. Says so, and is true if something does.
  function blocked() {
    var code = $('entryCode').value.trim();
    if (state.entry === 'code' && !code) {
      problem = 'Type tonight\'s code first. Your server has it.'; shown = ''; take(state); $('entryCode').focus(); return true;
    }
    if (state.entry === 'either' && !state.signedUp && !code) {
      problem = 'Sign up above to play free, or type a code from the bar, then pick.'; shown = ''; take(state); window.scrollTo(0, 0); return true;
    }
    return false;
  }
  function tap(number) {
    if (busy || blocked()) { return; }
    if (state.places <= 1) { pick([number]); return; }
    var order = drafting(), at = order.indexOf(number);
    if (at >= 0) { order.splice(at, 1); } else if (order.length < state.places) { order.push(number); } else { return; }
    problem = '';
    if (order.length === state.places) { pick(order.slice()); } else { shown = ''; take(state); }
  }
  function startOver() { drafting().length = 0; problem = ''; shown = ''; take(state); }

  function pick(numbers) {
    if (busy) { return; }
    busy = true; problem = '';
    call('POST', '/api/pick', { round: state.round, number: numbers[0], numbers: numbers, code: $('entryCode').value }).then(function (result) {
      busy = false;
      if (result.ok) { draftFor = ''; take(result.data); } else { problem = result.data.error || 'That didn\'t take. Try again.'; refresh(); }
    }).catch(function () { busy = false; $('net').hidden = false; });
  }

  // Signing up: only while the venue asks for it and this phone hasn't yet. The form sits outside
  // the part of the page that is redrawn, so nothing typed is lost when the race state changes.
  function needsSignup() {
    return !!state && state.signup !== 'off' && !state.signedUp && !(state.signup === 'optional' && skipped);
  }
  $('signup').onsubmit = function (event) {
    event.preventDefault();
    if (busy) { return; }
    busy = true; $('suGo').disabled = true; $('suError').hidden = true;
    call('POST', '/api/signup', {
      name: $('suName').value, email: $('suEmail').value, phone: $('suPhone').value,
      emailOK: $('suEmailOK').checked, textOK: $('suTextOK').checked
    }).then(function (result) {
      busy = false; $('suGo').disabled = false;
      if (result.ok) {
        ['suName', 'suEmail', 'suPhone'].forEach(function (id) { $(id).value = ''; });
        $('suEmailOK').checked = false; $('suTextOK').checked = false;
        problem = ''; take(result.data); window.scrollTo(0, 0);
      } else {
        $('suError').textContent = result.data.error || 'That didn\'t take. Try again.'; $('suError').hidden = false;
      }
    }).catch(function () { busy = false; $('suGo').disabled = false; $('net').hidden = false; });
  };
  $('suSkip').onclick = function () {
    skipped = true;
    try { localStorage.setItem('goatSkip', '1'); } catch (e) {}
    shown = ''; take(state);
  };
  $('forget').onclick = function () {
    var button = $('forget');
    if (!button.dataset.armed) { button.dataset.armed = '1'; button.textContent = 'Tap again to remove them'; return; }
    delete button.dataset.armed; button.textContent = 'Remove my details';
    call('POST', '/api/signup/forget').then(function (result) { if (result.ok) { take(result.data); } });
  };

  // Redeeming on this phone: the winner does it at the bar, with the bartender watching. The
  // box that asks "are you sure" sits outside the part of the page that is redrawn.
  var redeeming = '', armed = 0;
  function askRedeem(coupon) {
    redeeming = coupon.code;
    $('rdPrize').textContent = coupon.prize;
    $('rdError').hidden = true;
    // A double tap on the coupon's button must not land on this one.
    $('rdYes').disabled = true;
    clearTimeout(armed); armed = setTimeout(function () { $('rdYes').disabled = false; }, 1200);
    $('redeem').hidden = false;
  }
  function closeRedeem() { redeeming = ''; clearTimeout(armed); $('redeem').hidden = true; }
  $('rdNo').onclick = closeRedeem;
  $('rdYes').onclick = function () {
    if (busy || !redeeming) { return; }
    busy = true; $('rdYes').disabled = true; $('rdError').hidden = true;
    call('POST', '/api/coupon/redeem', { code: redeeming }).then(function (result) {
      busy = false; $('rdYes').disabled = false;
      if (result.ok) { closeRedeem(); take(result.data); window.scrollTo(0, 0); return; }
      $('rdError').textContent = result.data.error || 'That didn\'t take. Try again.'; $('rdError').hidden = false;
      refresh();
    }).catch(function () {
      busy = false; $('rdYes').disabled = false;
      $('rdError').textContent = 'Can\'t reach the race. Check your connection and try again.'; $('rdError').hidden = false;
    });
  };

  function badge(goat, big) {
    return el('div', { className: 'num', style: 'background:' + goat.color, textContent: String(goat.number) });
  }
  function goatByNumber(number) {
    return (state.goats || []).filter(function (goat) { return goat.number === number; })[0];
  }
  function label(goat) { return goat.name ? '#' + goat.number + ' ' + goat.name : 'Goat #' + goat.number; }

  function render() {
    $('event').textContent = state.event;
    $('venue').textContent = state.tagline ? state.venue + ' · ' + state.tagline : state.venue;
    document.title = state.event + ' · ' + state.venue;
    if (/^#[0-9A-Fa-f]{6}$/.test(state.accent)) { document.documentElement.style.setProperty('--accent', state.accent); }
    if (/^#[0-9A-Fa-f]{6}$/.test(state.accentSoft)) { document.documentElement.style.setProperty('--gold', state.accentSoft); }
    var logo = '/logo.png?v=' + state.logoStamp + encodeURIComponent(state.venue);
    if ($('logo').getAttribute('src') !== logo) { $('logo').src = logo; }
    var signing = needsSignup();
    // Two ways in: the sign-up form, and under it a place for a code from the bar. The goats stay on the page.
    var either = state.entry === 'either' && signing;
    $('entry').hidden = !(state.phase === 'open' && (either || (state.entry === 'code' && !signing)));
    $('entryLabel').textContent = either ? 'Or type a code from the bar to play without signing up' : 'Tonight\'s code, from your server';
    if (either) { $('signup').after($('entry')); } else { $('signup').before($('entry')); }
    $('signup').hidden = !signing;
    if (signing) {
      var must = state.signup === 'required';
      $('suTitle').textContent = either ? 'Sign up to play free' : must ? 'Sign up to play' : 'Want to hear from us?';
      $('suNote').textContent = either
        ? 'Give an email, a mobile number, or both, and tick the box under each one you give. Or use a code from the bar, below.'
        : must
        ? state.venue + ' asks for a way to reach you before you pick. Give an email, a mobile number, or both, and tick the box under each one you give.'
        : 'Leave an email, a mobile number, or both, and tick the box under each one you give. Or skip it and pick your goat.';
      $('suEmailText').textContent = state.emailConsent || '';
      $('suTextText').textContent = state.textConsent || '';
      $('suGo').textContent = must ? 'Sign up and pick a goat' : 'Sign up';
      $('suSkip').hidden = must;
      var policy = /^https?:\/\//i.test(state.privacyLink || '') ? state.privacyLink : '';
      $('suPrivacyLine').hidden = !policy;
      if (policy && $('suPrivacy').getAttribute('href') !== policy) { $('suPrivacy').href = policy; }
    }
    $('mine').hidden = !(state.signup !== 'off' && state.signedUp);
    $('mineText').textContent = state.signedUpAs ? 'Signed up as ' + state.signedUpAs + '.' : 'You\'re signed up.';

    // The coupon being asked about was scanned at the bar, or ran out, in the meantime.
    if (redeeming && !(state.coupons || []).some(function (coupon) { return coupon.code === redeeming && !coupon.redeemed && !coupon.expired; })) { closeRedeem(); }
    var coupons = $('coupons'); coupons.replaceChildren();
    (state.coupons || []).forEach(function (coupon) {
      var when = new Date(coupon.issuedAt * 1000).toLocaleString([], { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
      var spent = coupon.redeemed || coupon.expired;
      var usedAt = coupon.redeemedAt ? new Date(coupon.redeemedAt * 1000).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }) : '';
      var until = coupon.expiresAt ? new Date(coupon.expiresAt * 1000).toLocaleString([], { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' }) : '';
      coupons.append(el('div', { className: spent ? 'coupon used' : 'coupon' }, [
        el('small', { textContent: coupon.redeemed ? 'Redeemed' + (usedAt ? ' ' + usedAt : '') : coupon.expired ? 'Ran out' : 'You won' }),
        el('b', { textContent: coupon.prize }),
        el('code', { textContent: coupon.code }),
        el('p', { textContent: (coupon.call ? coupon.call + ' · ' : '') + '#' + coupon.goatNumber + ' ' + coupon.goatName + ' · ' + when }),
        spent ? null : el('img', { className: 'qr', src: '/coupon/' + encodeURIComponent(coupon.code) + '.png', alt: 'QR code for coupon ' + coupon.code }),
        spent ? null : el('p', { textContent: 'Show this screen to your bartender to scan. A screenshot won\'t work.' + (until ? ' Good until ' + until + '.' : '') }),
        spent ? null : el('button', { className: 'redeem', type: 'button', textContent: 'Redeem now', onclick: function () { askRedeem(coupon); } }),
        spent ? null : el('p', { className: 'careful', textContent: 'Don\'t tap Redeem now until your bartender asks you to. Once it\'s redeemed, the coupon is gone.' })
      ]));
    });

    var stage = $('stage'); stage.replaceChildren();
    stage.append(el('div', { className: 'prize' }, [el('small', { textContent: 'The prize' }), el('b', { textContent: state.prize })]));
    var mine = state.pick ? goatByNumber(state.pick) : null;
    var many = state.places > 1;
    var name = (state.pickName || 'pick').toLowerCase();
    function calls(numbers) { return (numbers || []).join('-'); }
    // Past a single pick there is a prize for each level: say them all, best first.
    if (many && state.entry !== 'tickets') {
      stage.append(el('div', { className: 'tiers' }, (state.tiers || []).map(function (tier) {
        return el('p', {}, [el('b', { textContent: tier.right === state.places ? 'All ' + state.places + ' in order' : tier.name }), el('span', { textContent: tier.prize })]);
      })));
    }
    var drawNote = many ? (state.prizesPerRace > 0 ? 'Get them right and you\'re in the draw for the prize.' : 'Get them right and the coupon shows up right here.') : state.prizesPerRace === 1 ? 'If it wins, one phone on it is drawn for the prize.'
      : state.prizesPerRace > 1 ? 'If it wins, ' + state.prizesPerRace + ' phones on it are drawn for the prize.'
      : 'If it wins, the coupon shows up right here.';

    if (state.entry === 'tickets') {
      stage.append(el('div', { className: 'panel' }, [
        el('h2', { textContent: 'Paper tickets here' }),
        el('p', { className: 'note', textContent: 'Ask your server for a goat ticket, then watch the TV.' })
      ]));
    } else if (signing && !(either && state.phase === 'open')) {
      if (state.phase !== 'open') {
        stage.append(el('p', { className: 'note', textContent: state.phase === 'racing'
          ? 'A race is on. Sign up now and pick in the next one.' : 'Sign up now and pick a goat for the next race.' }));
      }
    } else if (state.phase === 'open') {
      if (startsAt) { stage.append(el('p', { className: 'count', id: 'count' })); tick(); }
      var order = many ? drafting() : [], kept = many ? saved() : null;
      var whole = many && order.length === state.places;
      // Whole but not what the TV holds: it was refused (the code, the sign-up), and says why below.
      var unsent = whole && !(kept && calls(kept) === calls(order));
      stage.append(el('h2', { textContent: many
        ? (unsent ? 'Not in yet: ' + calls(order) : whole ? 'Your ' + name + ': ' + calls(order) : order.length ? 'Now pick ' + ordinal(order.length) : 'Pick ' + ordinal(0) + ', then ' + ordinal(1) + (state.places > 2 ? ' and so on' : ''))
        : mine ? 'You\'re on ' + label(mine) : (state.numbersHidden ? 'Pick a number' : 'Pick your goat') }));
      stage.append(el('p', { className: 'note', textContent: many
        ? (unsent ? 'Your pick hasn\'t gone in. See below, then tap Send my pick.' + (kept ? ' Until then it is still ' + calls(kept) + '.' : '')
           : whole ? 'That\'s ' + order.map(function (number, place) { return ordinal(place) + ' ' + label(goatByNumber(number) || { number: number }); }).join(', ') + '. Change it any time before the race starts.'
           : 'This race is ' + name + ' picks: tap the ' + state.places + ' goats you think finish first, in order. ' + (state.numbersHidden ? 'Goats are dealt to the numbers when the race starts. ' : '') + drawNote
             + (kept && order.length ? ' Your pick is still ' + calls(kept) + ' until you finish this one.' : ''))
        : state.numbersHidden
        ? 'Goats are dealt to the numbers when the race starts. ' + drawNote
        : (mine ? 'Change your mind any time before the race starts.' : drawNote) }));
      if (problem) { stage.append(el('p', { className: 'warn', textContent: problem })); }
      if (unsent) { stage.append(el('button', { className: 'send', textContent: 'Send my pick', onclick: function () { if (!busy && !blocked()) { pick(order.slice()); } } })); }
      if (many && order.length) { stage.append(el('button', { className: 'link', textContent: 'Start over', onclick: startOver })); }
      stage.append(el('div', { className: 'grid' }, (state.goats || []).map(function (goat) {
        var place = many ? order.indexOf(goat.number) : -1;
        var isMine = many ? place >= 0 : state.pick === goat.number;
        return el('button', { className: isMine ? 'goat mine' : 'goat', onclick: function () { tap(goat.number); } }, [
          badge(goat),
          goat.name ? el('b', { textContent: goat.name }) : el('b', { textContent: 'Number ' + goat.number }),
          goat.tagline ? el('i', { textContent: goat.tagline }) : null,
          isMine ? el('span', { className: 'tag', textContent: many ? ordinal(place).toUpperCase() : 'YOUR GOAT' })
            : many || goat.backers == null ? null : el('small', { textContent: goat.backers === 1 ? '1 pick' : goat.backers + ' picks' })
        ]);
      })));
    } else if (state.phase === 'idle') {
      stage.append(el('div', { className: 'panel' }, [
        el('h2', { textContent: 'Next race soon' }),
        el('p', { className: 'note', textContent: 'When you hear the call to the post, pick your goat right here.' })
      ]));
    } else if (state.phase === 'racing') {
      stage.append(el('div', { className: 'panel' }, [
        el('h2', { textContent: 'They\'re off!' }),
        el('p', { className: 'note', textContent: 'Watch the TV.' }),
        mine ? badge(mine) : null,
        el('p', { className: 'note', textContent: !mine ? 'You didn\'t pick in time. Catch the next one.'
          : many ? 'Your ' + name + ': ' + calls(state.order) + '.' : 'You\'re on ' + label(mine) + '.' })
      ]));
    } else if (many) {
      // The places that were picked, then how this phone did against them.
      var home = (state.placings || [state.winner]).map(function (number) { return goatByNumber(number) || { number: number, name: '', color: '#666' }; });
      var got = state.right || 0, all = got === state.places;
      var level = (state.tiers || []).filter(function (tier) { return tier.right === got; })[0];
      stage.append(el('div', { className: 'panel' }, [
        el('h2', { textContent: all ? 'You hit the ' + name + '!' : 'The ' + name + ': ' + calls(state.placings) }),
        el('div', { className: 'home' }, home.map(function (goat, place) {
          return el('p', {}, [el('small', { textContent: ordinal(place) }), badge(goat), el('b', { textContent: label(goat) })]);
        })),
        el('p', { className: 'note', textContent: state.drawn ? 'Your coupon is at the top of this page.'
          : !mine ? 'Pick for the next race when it opens.'
          : got && level ? 'You had ' + (all ? 'it' : 'the ' + level.name.toLowerCase()) + ', and so did others: the prize was drawn. Not you this time.'
          : got ? 'You had ' + calls(state.order) + ': ' + (got === 1 ? 'the winner' : 'the first ' + got) + ' right. No prize for that this race.'
          : 'You had ' + calls(state.order) + '. Better luck next race.' })
      ]));
    } else {
      var winner = goatByNumber(state.winner) || { number: state.winner, name: '', color: '#666' };
      var won = state.pick === state.winner;
      var prize = won && state.drawn !== false;
      stage.append(el('div', { className: 'panel' }, [
        el('h2', { textContent: won ? 'Your goat won!' : label(winner) + ' won.' }),
        badge(winner),
        el('p', { className: 'note', textContent: prize ? 'Your coupon is at the top of this page.'
          : won ? state.backers + ' phones had ' + label(winner) + ' and the prize was drawn. Not you this time.'
          : (mine ? 'You had ' + label(mine) + '. Better luck next race.' : 'Pick a goat for the next race when it opens.') })
      ]));
    }
  }

  function tick() {
    var node = $('count');
    if (!node || !startsAt) { return; }
    var left = Math.max(0, Math.ceil((startsAt - Date.now()) / 1000));
    node.textContent = 'Race starts in ' + Math.floor(left / 60) + ':' + ('0' + (left % 60)).slice(-2);
  }
  setInterval(tick, 500);

  refresh();
  setInterval(function () { if (document.visibilityState === 'visible') { refresh(); } }, 2000);
  document.addEventListener('visibilitychange', function () { if (document.visibilityState === 'visible') { refresh(); } });
})();
</script>
</body>
</html>
"""#
}
