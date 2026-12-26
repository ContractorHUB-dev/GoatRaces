/// The staff page served at "/office". One file, no outside resources; it talks to /api/settings.
/// Everything typed by staff is put on the page as text, never as HTML.
enum SettingsWebPage {
    /// The page as served: one file, with the QR code reader put in where the script asks for it.
    static let html = template.replacingOccurrences(of: "/*QR-READER*/", with: QRReaderScript.js)

    private static let template = #"""
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Goat Races · Back Office</title>
<style>
  :root { color-scheme: dark; --bg:#141416; --card:#1f1f23; --line:#34343a; --text:#f3ecdd; --dim:#a8a296; --accent:#ee6a2c; --gold:#f2b53a; }
  * { box-sizing: border-box; }
  body { margin:0; background:var(--bg); color:var(--text); font:17px/1.4 -apple-system, system-ui, "Segoe UI", Roboto, sans-serif; }
  header { position:sticky; top:0; z-index:2; display:flex; align-items:baseline; gap:10px; padding:14px 18px; background:rgba(20,20,22,.94); border-bottom:1px solid var(--line); }
  header h1 { margin:0; font-size:21px; font-weight:900; letter-spacing:.04em; text-transform:uppercase; }
  header small { color:var(--gold); font-weight:700; letter-spacing:.14em; text-transform:uppercase; font-size:12px; }
  #status { margin-left:auto; color:var(--dim); font-size:14px; }
  #status.bad { color:#ff8f7a; }
  main, #login { max-width:640px; margin:0 auto; padding:16px 14px 60px; }
  section { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:16px; margin-bottom:16px; }
  h2 { margin:0 0 4px; font-size:14px; font-weight:800; letter-spacing:.12em; text-transform:uppercase; color:var(--gold); }
  p.note { margin:4px 0 12px; color:var(--dim); font-size:14px; }
  .row { display:flex; align-items:center; justify-content:space-between; gap:12px; min-height:50px; border-top:1px solid var(--line); }
  .row:first-of-type { border-top:0; }
  select, input[type=text], input[type=tel] { font:inherit; color:var(--text); background:#2a2a30; border:1px solid var(--line); border-radius:10px; padding:10px 12px; min-height:44px; }
  select { max-width:58%; }
  input[type=text], input[type=tel] { width:100%; }
  input[type=checkbox] { width:26px; height:26px; accent-color:var(--accent); }
  button { font:inherit; font-weight:700; color:#fff; background:var(--accent); border:0; border-radius:10px; padding:10px 16px; min-height:44px; }
  button.quiet { background:#2a2a30; color:var(--text); border:1px solid var(--line); display:block; width:100%; margin-top:10px; }
  details { border-top:1px solid var(--line); padding:4px 0; }
  details:first-of-type { border-top:0; }
  summary { display:flex; justify-content:space-between; gap:10px; min-height:46px; align-items:center; cursor:pointer; font-weight:600; }
  summary span { color:var(--dim); font-weight:400; font-size:14px; }
  .chips { display:flex; flex-wrap:wrap; gap:8px; margin:8px 0 12px; }
  .chip { font-weight:600; font-size:15px; min-height:38px; padding:6px 12px; border-radius:999px; background:#2f4a34; color:#d9f2dc; border:1px solid #47704e; }
  .chip.off { background:#2a2a30; color:var(--dim); border-color:var(--line); text-decoration:line-through; }
  .chip.mine { background:#4a3620; color:#ffe2b8; border-color:#7a5a30; }
  .add { display:flex; gap:8px; margin-bottom:10px; }
  .add button { white-space:nowrap; }
  button.small { width:auto; flex:none; margin:0; padding:8px 14px; font-size:15px; white-space:nowrap; }
  .label { font-size:13px; color:var(--dim); margin-top:6px; }
  .lines { display:flex; flex-direction:column; gap:6px; margin:8px 0 12px; }
  .line { text-align:left; font-weight:500; font-size:15px; background:#2a2a30; color:var(--text); border:1px solid var(--line); border-radius:10px; padding:8px 12px; }
  .body { padding:4px 0 12px; }
  .body details { margin-left:2px; }
  .body details summary { font-weight:500; min-height:40px; }
  button.danger { background:#3a2020; color:#ffb3a6; border:1px solid #6a3030; display:block; width:100%; margin-top:14px; }
  .code { font:900 22px/1.2 ui-monospace, Menlo, monospace; letter-spacing:.12em; }
  input[type=color] { width:56px; height:44px; padding:2px; border:1px solid var(--line); border-radius:10px; background:#2a2a30; }
  input[type=file] { display:none; }
  .logo { width:84px; height:84px; object-fit:contain; background:#fff; border-radius:10px; }
  .pair { display:flex; gap:10px; align-items:center; }
  button.go { display:block; width:100%; margin-top:14px; min-height:60px; font-size:20px; font-weight:800; }
  button.go:disabled { background:#2a2a30; color:var(--dim); border:1px solid var(--line); }
  /* Signed in with the bartender code: the race, the coupons, and nothing else, on two tabs. */
  body.bartender main > section:not(.night), body.bartender .adminOnly { display:none; }
  body.bartender.tab-winners main > section.settingsTab, body.bartender.tab-settings main > section.winnersTab { display:none; }
  #tabs { display:flex; gap:8px; margin-bottom:16px; }
  #tabs button { flex:1; min-height:52px; font-size:17px; font-weight:800; background:#2a2a30; color:var(--dim); border:1px solid var(--line); border-radius:12px; }
  #tabs button.on { background:var(--accent); color:#fff; border-color:var(--accent); }
  .said { border-radius:12px; padding:14px; margin:14px 0 4px; border:1px solid var(--line); background:#2a2a30; }
  .said b { display:block; font-size:19px; }
  .said.good { background:#1c3a26; border-color:#2f6a3f; color:#c4f3cf; }
  .said.bad { background:#3a2020; border-color:#6a3030; color:#ffb3a6; }
  .said.good .label, .said.bad .label { color:inherit; opacity:.85; }
  .said .pair { margin-top:12px; }
  .said .pair button { flex:1; }
  [hidden] { display:none !important; }
</style>
</head>
<body>
<header><h1 id="title">Goat Races</h1><small id="mode">Back Office</small><span id="status"></span></header>

<div id="login" hidden>
  <section>
    <h2>Access code</h2>
    <p class="note">Ask a manager for your code. It is on the TV: Play/Pause, then "Change settings from a phone". The bartender code runs the races; the admin code opens every setting.</p>
    <div class="add"><input id="code" type="tel" inputmode="numeric" autocomplete="off" maxlength="6" placeholder="6 digits"><button id="enter">Enter</button></div>
    <p class="note" id="loginError"></p>
  </section>
</div>

<main id="app" hidden>
  <nav id="tabs" hidden><button id="tabWinners">Winners</button><button id="tabSettings">Settings</button></nav>
  <section class="night settingsTab">
    <h2>Next race</h2>
    <p class="note" id="raceNow">Checking the TV…</p>
    <div id="raceSetup"></div>
    <div class="row"><span>Jokes and roasts in the call</span><input type="checkbox" id="raceJokes"></div>
    <div class="row"><span>Show the dice rolls</span><input type="checkbox" id="raceDice"></div>
    <div class="row"><span>Tight race: down to the wire</span><input type="checkbox" id="raceTight"></div>
    <div id="raceEntry"></div>
    <div class="row" id="raceCodeRow" hidden><span>Tonight's code to hand out</span><span class="pair"><b class="code" id="raceCode"></b><button class="small" id="raceCodeNew">New</button></span></div>
    <p class="note" id="raceEntryNote"></p>
    <div id="raceKind"></div>
    <p class="note" id="raceKindNote"></p>
    <div id="racePicks"></div>
    <p class="note" id="racePicksNote"></p>
    <p class="note" id="raceCounts"></p>
    <div id="raceFix"></div>
    <p class="note" id="raceFixNote"></p>
    <button class="go" id="raceGo" disabled>Start the race</button>
    <p class="note" id="raceSaid"></p>
  </section>
  <section class="night winnersTab" id="winners">
    <h2>Coupons to redeem</h2>
    <p class="note">Scan the code on the winner's phone, or match their code in the list and redeem it there. Their phone flips to Redeemed, so a screenshot can't be used twice.</p>
    <button class="go" id="scanGo">Scan a winner's code</button>
    <input type="file" id="scanFile" accept="image/*" capture="environment">
    <div id="scanSaid" class="said" hidden></div>
    <div id="coupons" style="margin-top:14px"></div>
  </section>
  <section>
    <h2>Prize</h2>
    <p class="note">What the next race is for. Tap one to switch. A change made during a race counts from the next race.</p>
    <div id="prizeChips" class="chips"></div>
    <div class="label">A different prize</div>
    <div class="add"><input id="prize" type="text" autocomplete="off" placeholder="Type a new prize"><button id="prizeAdd">Use it</button></div>
    <details id="prizeList"><summary>Edit the list<span id="prizeCount"></span></summary><div id="prizeEditor"></div></details>
  </section>
  <section>
    <h2>Guest sign-ups</h2>
    <p class="note">Guests who gave an email or a mobile number and ticked the box agreeing to hear from you. Only what they agreed to is kept, with the wording and the time. The list lives on this Apple TV until you download or delete it.</p>
    <div id="signupRule"></div>
    <div class="row"><span>On the list</span><b id="contactCount">0</b></div>
    <button class="quiet" id="contactsCsv">Download the list (spreadsheet)</button>
    <details id="contactList"><summary>Latest sign-ups<span id="contactShown"></span></summary><div id="contactRows"></div></details>
    <div class="label">Link to your privacy policy (shown on the sign-up form)</div>
    <input id="vPrivacy" type="text" inputmode="url" autocapitalize="none" spellcheck="false" autocomplete="off" placeholder="https://">
    <button class="quiet" id="contactsClear">Delete every sign-up</button>
  </section>
  <section>
    <h2>Venue</h2>
    <p class="note">Whose place this is. The name, logo and colours go on every screen and on the page guests pick from.</p>
    <div class="label">Name</div>
    <input id="vName" type="text" autocomplete="off">
    <div class="label">Line under the name (kind of place, town)</div>
    <input id="vTagline" type="text" autocomplete="off">
    <div class="label">What the game is called</div>
    <input id="vEvent" type="text" autocomplete="off">
    <div id="look"></div>
    <div class="row"><span>Headline and highlight colours</span><span class="pair"><input id="vAccent" type="color"><input id="vSoft" type="color"></span></div>
    <div class="row"><span>Logo now</span><img id="vLogo" class="logo" alt=""></div>
    <input id="vLogoFile" type="file" accept="image/png,image/jpeg">
    <button class="quiet" id="vLogoPick">Upload a logo (PNG or JPEG)</button>
    <p class="note" id="vLogoNote"></p>
  </section>
  <section>
    <h2>House rules</h2>
    <p class="note">How this place runs the game.</p>
    <div id="rules"></div>
    <div id="entryCodeBox" hidden>
      <div class="label">The code servers hand out (guests type it once before they can pick)</div>
      <div class="add"><input id="entryCode" type="text" autocomplete="off" maxlength="8"><button id="newEntryCode">New</button></div>
    </div>
  </section>
  <section>
    <h2>Rig the goats</h2>
    <p class="note">The rig follows the character, not the ticket number. While anything here isn't Fair, numbers are dealt to the goats as the race starts, so every ticket keeps the same one-in-eight chance.</p>
    <div id="odds"></div>
  </section>
  <section>
    <h2>The cast</h2>
    <p class="note">Who the goats are send-ups of. Every character gets a goat in each race and the randoms fill the other lanes (with more characters than goats in a race, they are drawn for each race). Tap anything with a ✕ to delete it.</p>
    <div id="cast"></div>
    <button class="quiet" id="addCharacter">Add a character</button>
  </section>
  <section>
    <h2>Scenery</h2>
    <p class="note">The eight spots the goats run past, from the start to the finish. Open one to choose what kind of building stands there, or leave it empty, and put your own lettering on its sign: a neighbour, a sister restaurant, a sponsor.</p>
    <div id="places"></div>
  </section>
  <section>
    <h2>The show</h2>
    <div class="row"><label for="heckling">Jokes and roasts during the race</label><input id="heckling" type="checkbox"></div>
    <div class="row"><label for="showDice">Show the dice rolls</label><input id="showDice" type="checkbox"></div>
    <p class="note">Every race is decided by a die with a side for each goat: each roll moves that number's goat one furlong. Turn this on to show each roll on the race screen.</p>
    <div id="callerBox"></div>
    <div class="row"><label for="comebackFinish">Comeback finish</label><input id="comebackFinish" type="checkbox"></div>
    <p class="note">The winner comes from behind in the final stretch. This changes the animation only. Odds, placings and prizes stay the same.</p>
    <div class="row"><label for="callSounds">Fanfare, bell, hooves and crowd</label><input id="callSounds" type="checkbox"></div>
    <p class="note" id="callerNote"></p>
  </section>
  <section>
    <h2>Picking goats</h2>
    <p class="note">Guests scan the code on the start screen and pick a goat. Winners get a coupon for the prize on their phone.</p>
    <div class="row"><label for="onePick">One pick per phone</label><input id="onePick" type="checkbox"></div>
    <p class="note">Goes by network address, so nobody can back every goat from one phone. Turn it off if only one guest at a time is able to pick.</p>
    <div class="label">Wi-Fi name to show by the QR code</div>
    <input id="wifi" type="text" autocomplete="off" maxlength="32">
  </section>
  <section>
    <h2>This venue's profile</h2>
    <p class="note">Everything on this page as one file: keep a copy, or load it onto another Apple TV. An uploaded logo is not in the file; upload it again there.</p>
    <button class="quiet" id="download">Download the profile</button>
    <input id="profileFile" type="file" accept="application/json,.json">
    <button class="quiet" id="upload">Load a profile…</button>
  </section>
  <section>
    <h2>Set up for a different venue</h2>
    <p class="note">Replaces everything with a clean slate under the new name: no cast yet (generic goats fill the lanes until you add your own people), generic signs on the course, a sign-style logo made from the name, jokes kept clean. Coupons already won and guest sign-ups are not touched.</p>
    <div class="add"><input id="newVenue" type="text" autocomplete="off" placeholder="The new venue's name"><button id="startVenue">Start</button></div>
  </section>
  <section class="night settingsTab">
    <p class="note">Changes take effect from the next race.</p>
    <p class="note" id="modeNote" hidden>This phone is signed in with the bartender code: it can set up and start races and redeem coupons. Every other setting needs the admin code.</p>
    <button class="quiet adminOnly" id="reset">Reset to the original cast and settings</button>
    <button class="quiet" id="signout">Forget the code on this phone</button>
  </section>
</main>

<script>
/*QR-READER*/
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  var code = '';
  // Opened by scanning a winner's coupon with the phone's own camera: /r/ and the coupon's code.
  var arrived = /^\/r\/([a-z0-9]{6})$/i.exec(location.pathname), waiting = arrived ? arrived[1].toUpperCase() : '';
  if (arrived) { history.replaceState(null, '', '/office' + location.hash); }
  try { code = localStorage.getItem('goatCode') || ''; } catch (e) {}
  if (location.hash.length > 1) {
    code = decodeURIComponent(location.hash.slice(1));
    history.replaceState(null, '', location.pathname);
  }
  var settings = null, catalog = null, timer = null, saving = 0, served = '', open = {}, openNewest = false;
  var role = '', night = null, changeNight = function () {};

  function el(tag, props, children) {
    var node = document.createElement(tag);
    Object.keys(props || {}).forEach(function (key) { node[key] = props[key]; });
    (children || []).forEach(function (child) { node.append(child); });
    return node;
  }
  function status(text, bad) { $('status').textContent = text; $('status').className = bad ? 'bad' : ''; }
  function showLogin(message) {
    $('app').hidden = true; $('login').hidden = false; $('loginError').textContent = message || ''; status('');
  }

  // Through the public address the TV swaps a typed code for a long pass, which this phone
  // sends from then on: a phone that is in stays in, whatever anyone else types.
  function keep(response) {
    var pass = response.headers.get('X-Staff-Pass');
    if (pass && pass !== code) { code = pass; try { localStorage.setItem('goatCode', code); } catch (e) {} }
    return response;
  }
  function call(method, body, path) {
    return fetch(path || '/api/settings', {
      method: method,
      headers: { 'X-Access-Code': code, 'Content-Type': 'application/json' },
      body: body ? JSON.stringify(body) : undefined
    }).then(keep).then(function (response) {
      if (response.status === 401) { showLogin(code ? 'Wrong code. Check the TV.' : ''); throw new Error('code'); }
      if (response.status === 429) {
        return response.json().catch(function () { return {}; }).then(function (data) {
          showLogin(data.error || 'Too many wrong codes. Wait a minute.'); throw new Error('code');
        });
      }
      return response.json().then(function (data) {
        if (!response.ok) { throw new Error(data.error || 'The TV said no.'); }
        return data;
      });
    });
  }
  function take(data) {
    served = JSON.stringify(data.settings);   // as the TV has them, before anything is changed here
    settings = data.settings; catalog = data.catalog;
    if (openNewest && settings.cast.length) { open['c:' + settings.cast[settings.cast.length - 1].id] = true; }
    openNewest = false;
    try { localStorage.setItem('goatCode', code); } catch (e) {}
    $('login').hidden = true; $('app').hidden = false;
    render();
    loadCoupons();
    loadContacts();
  }
  // Which code this phone has says what it is shown: everything, or only the race night.
  function load() {
    status('Loading…');
    call('GET', null, '/api/night').then(function (data) {
      role = data.role;
      document.body.classList.toggle('bartender', role !== 'admin');
      $('tabs').hidden = role === 'admin';
      if (role !== 'admin') {
        var kept = '';
        try { kept = localStorage.getItem('goatTab') || ''; } catch (e) {}
        tabKept = kept !== '';
        selectTab(kept === 'winners' ? 'winners' : 'settings', true);
      }
      $('mode').textContent = role === 'admin' ? 'Back Office' : 'Race night';
      $('modeNote').hidden = role === 'admin';
      if (role !== 'admin') { takeNight(data); status('Connected'); return null; }
      return call('GET').then(function (settings) { take(settings); status('Connected'); });
    }).catch(function (error) { if (error.message !== 'code') { status("Can't reach the TV", true); } });
  }
  // With the bartender code the TV says only what the next race is set to, and takes only that back.
  function takeNight(data) {
    night = data;
    try { localStorage.setItem('goatCode', code); } catch (e) {}
    $('login').hidden = true; $('app').hidden = false;
    $('title').textContent = data.event;
    showNight(data, function (change) {
      status('Saving…');
      call('PATCH', change, '/api/night').then(function (next) { takeNight(next); status('Saved ✓'); })
        .catch(function (error) { if (error.message !== 'code') { status(error.message === 'Failed to fetch' ? "Can't reach the TV" : error.message, true); takeNight(night); } });
    });
    loadCoupons();
  }
  // The Next race card's settings, whoever is looking: `change` is how a new value gets to the TV.
  function showNight(view, change) {
    changeNight = change;
    var prizeNow = view.prizes.filter(function (prize) { return prize.toLowerCase() === view.prize.toLowerCase(); })[0] || view.prize;
    $('raceSetup').replaceChildren(
      choose('Goats', view.fields, view.goats || 8, function (value) { change({ goats: Number(value) }); }),
      choose('Length', view.lengths, view.raceSeconds || 0, function (value) { change({ raceSeconds: Number(value) }); }),
      choose('Time to pick', view.raceEveryMinutes > 0 ? [{ id: view.pickMinutes, name: 'Races run every ' + view.raceEveryMinutes + ' minutes' }] : view.pickTimes,
        view.pickMinutes, function (value) { change({ pickMinutes: Number(value) }); }),
      choose(view.places > 1 ? 'Prize: all ' + view.places + ' right, in order' : 'Prize', view.prizes.map(function (prize) { return { id: prize, name: prize }; }), prizeNow, function (value) { change({ prize: value }); }));
    // What guests pick, and (past a single pick) what getting only the front of it right wins.
    var lesser = (view.lesserPrizes || ['', '', '']).slice();
    var levels = [choose('Guests pick', view.pickKinds, view.pickKind, function (value) { change({ pickKind: value }); })];
    for (var right = view.places - 1; right >= 1; right -= 1) {
      (function (right) {
        var held = view.prizes.filter(function (prize) { return prize.toLowerCase() === String(lesser[right - 1] || '').toLowerCase(); })[0] || '';
        levels.push(choose(right === 1 ? 'Only the winner right' : right === 2 ? 'Only the first two right' : 'Only the first three right',
          [{ id: '', name: 'No prize' }].concat(view.prizes.map(function (prize) { return { id: prize, name: prize }; })), held,
          function (value) { var next = lesser.slice(); next[right - 1] = value; change({ lesserPrizes: next }); }));
      })(right);
    }
    $('raceKind').replaceChildren.apply($('raceKind'), levels);
    $('raceKindNote').textContent = view.places > 1
      ? 'Guests name the first ' + view.places + ' home, in order. A phone wins one prize: the best level it reached. Second place and back are whoever is closest when the winner crosses the line.' : '';
    $('raceDice').checked = view.showDice === true;
    $('raceJokes').checked = view.heckling !== false;
    $('raceTight').checked = view.tightRace === true;
    $('raceEntry').replaceChildren(choose('Who can play', view.entries, view.entry, function (value) { change({ entry: value }); }));
    $('raceCodeRow').hidden = !view.entryCode;
    $('raceCode').textContent = view.entryCode || '';
    $('raceEntryNote').textContent = view.entry === 'code' ? 'Guests type this code before they can pick. Give it out with a purchase; "New" stops the old one working.'
      : view.entry === 'either' ? 'Guests sign up to play free, or type this code and skip the sign-up. "New" stops the old one working.' : '';
    var rule = view.byPicks || 'none';
    $('racePicks').replaceChildren(choose('Winner by the picks', view.pickFixes, rule, function (value) { change({ byPicks: value }); }));
    $('racePicksNote').textContent = rule === 'none' ? ''
      : (rule === 'fewest' ? 'The goat the fewest phones picked wins' : rule === 'most' ? 'The goat the most phones picked wins' : 'The goat in the middle on picks wins')
        + ', counted when the race goes off, among goats somebody picked. A tie is split by chance, and if nobody picked, the dice decide. Guests are not shown the counts. This stays on until you turn it off.';
    raceShown = ''; loadRace();
  }
  function save() {
    status('Saving…');
    clearTimeout(timer);
    saving += 1;
    var mine = saving;
    timer = setTimeout(function () {
      call('PUT', settings).then(function (data) { take(data); status('Saved ✓'); })
        .catch(function (error) { if (error.message !== 'code') { status(error.message === 'Failed to fetch' ? "Can't reach the TV" : error.message, true); } })
        .then(function () { if (saving === mine) { saving = 0; } });
    }, 200);
  }
  // Settings changed on the TV, or on another phone, show up here too. Otherwise this page
  // would show the old ones, and its next save would put them back.
  function refresh() {
    var at = document.activeElement, busy = at && /^(INPUT|SELECT|TEXTAREA)$/.test(at.tagName) && at.type !== 'checkbox';
    if (role !== 'admin') {
      if ($('app').hidden || busy || !night) { return; }
      var seen = JSON.stringify(night);
      call('GET', null, '/api/night').then(function (data) {
        if (JSON.stringify(night) === seen && JSON.stringify(data) !== seen) { takeNight(data); status('Updated from the TV'); }
      }).catch(function () {});
      return;
    }
    if ($('app').hidden || saving || busy || !settings) { return; }
    var had = served;
    call('GET').then(function (data) {
      // Only if the TV's settings are not the ones last seen here, and nothing was saved here meanwhile.
      if (saving || served !== had || JSON.stringify(data.settings) === had) { return; }
      take(data); status('Updated from the TV');
    }).catch(function () {});
  }
  setInterval(refresh, 5000);

  function everyone() { return settings.cast.concat([settings.randoms]); }

  // What a coupon was won with: the goat, or in an exacta and the like the call that hit.
  function wonWith(coupon) {
    return coupon.call ? coupon.call + ' (#' + coupon.goatNumber + ' ' + coupon.goatName + ' won)' : '#' + coupon.goatNumber + ' ' + coupon.goatName;
  }

  function choose(label, choices, value, onChange) {
    var select = el('select', {}, choices.map(function (choice) { return el('option', { value: String(choice.id), textContent: choice.name }); }));
    select.value = String(value);
    select.onchange = function () { onChange(select.value); };
    return el('div', { className: 'row' }, [el('span', { textContent: label }), select]);
  }

  // A list of short texts: type one to add it, tap one to delete it.
  function listEditor(title, items, limit, long, onChange) {
    var input = el('input', { type: 'text', placeholder: 'Add', maxLength: limit, autocomplete: 'off' });
    var add = function () {
      var text = input.value.trim();
      if (text) { onChange(items.concat([text])); }
    };
    input.onkeydown = function (event) { if (event.key === 'Enter') { add(); } };
    return el('div', {}, [
      el('div', { className: 'label', textContent: title }),
      el('div', { className: 'add' }, [input, el('button', { textContent: 'Add', onclick: add })]),
      el('div', { className: long ? 'lines' : 'chips' }, items.map(function (item, index) {
        return el('button', { className: long ? 'line' : 'chip', textContent: item + '  ✕', onclick: function () {
          onChange(items.filter(function (other, at) { return at !== index; }));
        } });
      }))
    ]);
  }

  function card(character, index) {
    var isRandoms = index < 0;
    var key = 'c:' + character.id;
    var box = el('details', { open: !!open[key] }, [
      el('summary', {}, [document.createTextNode(character.name), el('span', { textContent: character.names.length + ' goat names' })])
    ]);
    box.ontoggle = function () { open[key] = box.open; };
    var body = el('div', { className: 'body' });
    box.append(body);

    if (!isRandoms) {
      var who = el('input', { type: 'text', value: character.name, maxLength: catalog.limits.who, autocomplete: 'off' });
      who.onchange = function () { character.name = who.value; save(); };
      body.append(el('div', { className: 'label', textContent: 'Name ({who} in their lines)' }), who);
    }
    body.append(choose('Wears', catalog.costumes, character.costume, function (value) { character.costume = value; save(); }));
    body.append(choose('Runs', catalog.gaits, character.gait, function (value) { character.gait = value; save(); }));
    body.append(choose('Gets picked on', [{ id: 1, name: 'Like anyone else' }, { id: 2, name: 'Twice as much' }, { id: 3, name: 'Three times as much' }],
      Math.min(character.heckle || 1, 3), function (value) { character.heckle = Number(value); save(); }));

    body.append(listEditor('Goat names (one is drawn per race)', character.names, catalog.limits.name, false,
      function (items) { character.names = items; save(); }));
    body.append(listEditor('Taglines (under the name on the Ready screen)', character.taglines, catalog.limits.tagline, false,
      function (items) { character.taglines = items; save(); }));

    body.append(el('div', { className: 'label', textContent: 'Lines. {who} is their name, {name} is the name their goat is running under. A moment with no lines uses the randoms\' lines.' }));
    catalog.moments.forEach(function (moment) {
      var said = (character.lines || {})[moment.id] || [];
      var lineKey = key + ':' + moment.id;
      var sub = el('details', { open: !!open[lineKey] }, [
        el('summary', {}, [document.createTextNode(moment.name), el('span', { textContent: String(said.length) })])
      ]);
      sub.ontoggle = function () { open[lineKey] = sub.open; };
      sub.append(listEditor('', said, catalog.limits.line, true, function (items) {
        character.lines = character.lines || {};
        character.lines[moment.id] = items;
        save();
      }));
      body.append(sub);
    });

    if (!isRandoms) {
      var remove = el('button', { className: 'danger', textContent: 'Delete ' + character.name });
      remove.onclick = function () {
        if (remove.dataset.armed) { settings.cast.splice(index, 1); save(); }
        else { remove.dataset.armed = '1'; remove.textContent = 'Tap again to delete ' + character.name; }
      };
      body.append(remove);
    }
    return box;
  }

  function render() {
    var odds = $('odds'); odds.replaceChildren();
    everyone().forEach(function (character) {
      odds.append(choose(character.name, catalog.odds, character.odds || 'fair', function (value) { character.odds = value; save(); }));
    });

    var cast = $('cast'); cast.replaceChildren();
    settings.cast.forEach(function (character, index) { cast.append(card(character, index)); });
    cast.append(card(settings.randoms, -1));
    $('addCharacter').hidden = settings.cast.length >= catalog.limits.cast;

    var places = $('places'); places.replaceChildren();
    settings.venue.signs = settings.venue.signs || {};
    settings.venue.buildings = settings.venue.buildings || {};
    catalog.spots.forEach(function (place) {
      var mine = settings.venue.signs[place.id] || { title: '', subtitle: '' };
      var key = 'p:' + place.id;
      var options = place.choices.concat([{ id: '', name: 'Nothing (an empty lot)' }]);
      var building = choose('Building', options, place.kind, function (value) {
        var hidden = (settings.hiddenPlaces || []).filter(function (other) { return other !== place.id; });
        if (value) {
          if (value === place.choices[0].id) { delete settings.venue.buildings[place.id]; } else { settings.venue.buildings[place.id] = value; }
        } else { hidden.push(place.id); }
        settings.hiddenPlaces = hidden;
        save();
      });
      var body = [building];
      if (place.hasSign) {
        var title = el('input', { type: 'text', value: mine.title, placeholder: place.title, maxLength: catalog.venueLimits.signTitle, autocomplete: 'off' });
        var subtitle = el('input', { type: 'text', value: mine.subtitle, placeholder: place.subtitle, maxLength: catalog.venueLimits.signSubtitle, autocomplete: 'off' });
        var keep = function () {
          if (title.value.trim() || subtitle.value.trim()) { settings.venue.signs[place.id] = { title: title.value, subtitle: subtitle.value }; }
          else { delete settings.venue.signs[place.id]; }
          save();
        };
        title.onchange = keep; subtitle.onchange = keep;
        body.push(el('div', { className: 'label', textContent: 'Sign' }), title, el('div', { className: 'label', textContent: 'Small print' }), subtitle);
      }
      var card = el('details', { open: !!open[key] }, [
        el('summary', {}, [document.createTextNode(place.name), el('span', { textContent: place.summary })]),
        el('div', { className: 'body' }, body)
      ]);
      card.ontoggle = function () { open[key] = card.open; };
      places.append(card);
    });

    // Venue
    var venue = settings.venue, rules = settings.rules;

    // Next race: the handful of things that change from one race to the next.
    showNight({ goats: rules.goats, raceSeconds: rules.raceSeconds, pickMinutes: rules.pickMinutes, raceEveryMinutes: rules.raceEveryMinutes,
                prize: catalog.prize, prizes: catalog.prizes, heckling: settings.heckling, showDice: settings.showDice,
                fields: catalog.fields, lengths: catalog.lengths, pickTimes: catalog.pickTimes,
                byPicks: settings.byPicks, pickFixes: catalog.pickFixes, tightRace: settings.tightRace,
                pickKind: settings.pickKind, places: Math.max(1, catalog.pickKinds.map(function (kind) { return kind.id; }).indexOf(settings.pickKind) + 1),
                lesserPrizes: settings.lesserPrizes, pickKinds: catalog.pickKinds,
                entry: rules.entry, entryCode: rules.entry === 'code' || rules.entry === 'either' ? rules.entryCode : '', entries: catalog.nightEntries }, function (change) {
      // With the admin code these are ordinary settings, saved with the rest.
      if ('goats' in change) { rules.goats = change.goats; }
      if ('raceSeconds' in change) { rules.raceSeconds = change.raceSeconds; }
      if ('pickMinutes' in change) { rules.pickMinutes = change.pickMinutes; }
      if ('prize' in change) { settings.prize = change.prize.toLowerCase() === catalog.defaultPrize.toLowerCase() ? '' : change.prize; }
      if ('heckling' in change) { settings.heckling = change.heckling; }
      if ('showDice' in change) { settings.showDice = change.showDice; }
      if ('byPicks' in change) { settings.byPicks = change.byPicks; }
      if ('tightRace' in change) { settings.tightRace = change.tightRace; }
      if ('entry' in change) { rules.entry = change.entry; }
      if ('pickKind' in change) { settings.pickKind = change.pickKind; }
      if ('lesserPrizes' in change) { settings.lesserPrizes = change.lesserPrizes; }
      if (change.newEntryCode) { rules.entryCode = ''; }   // blank: the TV makes a new one
      save();
    });
    $('title').textContent = venue.event;
    [['vName', 'name', 'name'], ['vTagline', 'tagline', 'tagline'], ['vEvent', 'event', 'event']].forEach(function (field) {
      var input = $(field[0]);
      input.maxLength = catalog.venueLimits[field[2]];
      if (document.activeElement !== input) { input.value = venue[field[1]] || ''; }
    });
    var look = $('look'); look.replaceChildren();
    var paletteNow = catalog.palettes.filter(function (p) { return p.accent === venue.accent && p.accentSoft === venue.accentSoft; })[0];
    look.append(choose('Colours', catalog.palettes.map(function (p) { return { id: p.accent + p.accentSoft, name: p.name }; })
        .concat(paletteNow ? [] : [{ id: 'custom', name: 'Your own (below)' }]),
      paletteNow ? paletteNow.accent + paletteNow.accentSoft : 'custom', function (value) {
        var chosen = catalog.palettes.filter(function (p) { return p.accent + p.accentSoft === value; })[0];
        if (chosen) { venue.accent = chosen.accent; venue.accentSoft = chosen.accentSoft; save(); }
      }));
    look.append(choose('Jokes', catalog.tones, venue.tone, function (value) { venue.tone = value; save(); }));
    look.append(choose('Logo', catalog.logos, venue.logo, function (value) { venue.logo = value; save(); }));
    $('vAccent').value = venue.accent.toLowerCase(); $('vSoft').value = venue.accentSoft.toLowerCase();
    var logoSrc = '/logo.png?v=' + encodeURIComponent(venue.logo + venue.logoStamp + venue.name);
    if ($('vLogo').getAttribute('src') !== logoSrc) { $('vLogo').src = logoSrc; }

    // House rules
    var box = $('rules'); box.replaceChildren();
    box.append(choose('Who can pick a goat', catalog.entries, rules.entry, function (value) { rules.entry = value; save(); }));
    $('signupRule').replaceChildren(choose('Before picking a goat, guests', catalog.signups, rules.signup, function (value) { rules.signup = value; save(); }));
    $('vPrivacy').maxLength = catalog.venueLimits.link;
    if (document.activeElement !== $('vPrivacy')) { $('vPrivacy').value = venue.privacyLink || ''; }
    box.append(choose('Who gets the prize', catalog.prizeCounts, rules.prizesPerRace, function (value) { rules.prizesPerRace = Number(value); save(); }));
    box.append(choose('Coupons are good for', catalog.couponHours, rules.couponHours, function (value) { rules.couponHours = Number(value); save(); }));
    box.append(choose('Goats in a race', catalog.fields, rules.goats || 8, function (value) { rules.goats = Number(value); save(); }));
    box.append(choose('A race lasts', catalog.lengths, rules.raceSeconds || 0, function (value) { rules.raceSeconds = Number(value); save(); }));
    box.append(choose('Races start', catalog.schedules, rules.raceEveryMinutes, function (value) { rules.raceEveryMinutes = Number(value); save(); }));
    if (!(rules.raceEveryMinutes > 0)) {
      box.append(choose('Once called, guests pick for', catalog.pickTimes, rules.pickMinutes, function (value) { rules.pickMinutes = Number(value); save(); }));
    }
    $('entryCodeBox').hidden = rules.entry !== 'code' && rules.entry !== 'either';
    if (document.activeElement !== $('entryCode')) { $('entryCode').value = rules.entryCode || ''; }

    $('onePick').checked = settings.onePickPerAddress !== false;
    if (document.activeElement !== $('wifi')) { $('wifi').value = settings.wifiName || ''; }
    $('heckling').checked = settings.heckling !== false;
    $('showDice').checked = settings.showDice === true;
    $('comebackFinish').checked = settings.comebackFinish === true;
    var call = settings.call || (settings.call = {});
    $('callerBox').replaceChildren(
      choose('Who calls the race', catalog.callers, call.voice || 'service', function (value) { call.voice = value; save(); }),
      choose('Energy of the call', catalog.energies, call.energy || 'hyped', function (value) { call.energy = value; save(); }),
      choose('Volume', catalog.volumes, call.volume || 100, function (value) { call.volume = Number(value); save(); }));
    $('callSounds').checked = call.sounds !== false;
    $('callerNote').textContent = call.voice === 'service'
      ? (catalog.callerKeySet
        ? 'The caller is voiced by ElevenLabs' + (call.voiceName ? ' (' + call.voiceName + ')' : '') + '. To change the voice or the key, use the Back Office on the TV.'
        : 'The race caller needs an ElevenLabs API key, typed into the Back Office on the TV (The show, Race caller and sound). Until then the call shows as captions only.')
      : 'The caller describes the race as it happens, out loud and in captions.';
    $('callerNote').textContent += ' Energy sets how fast and how worked up the call is; either way it builds from the off to a shouted finish.';
    $('prize').maxLength = catalog.limits.prize;
    $('prizeChips').replaceChildren.apply($('prizeChips'), catalog.prizes.map(function (prize) {
      var on = prize.toLowerCase() === catalog.prize.toLowerCase();
      return el('button', { className: on ? 'chip mine' : 'chip', textContent: (on ? '✓ ' : '') + prize, onclick: function () {
        settings.prize = prize.toLowerCase() === catalog.defaultPrize.toLowerCase() ? '' : prize; save();
      } });
    }));
    $('prizeCount').textContent = settings.prizes.length + ' saved';
    $('prizeEditor').replaceChildren(listEditor('Saved prizes (tap one to take it off)', settings.prizes, catalog.limits.prize, false, function (items) {
      var gone = settings.prizes.filter(function (prize) { return items.indexOf(prize) < 0; });
      if (gone.some(function (prize) { return prize.toLowerCase() === (settings.prize || '').toLowerCase(); })) { settings.prize = ''; }
      settings.prizes = items.slice(-catalog.maxPrizes); save();
    }));
  }

  $('addCharacter').onclick = function () {
    settings.cast.push({ id: '', name: 'New goat', names: [], taglines: [], lines: {}, costume: 'none', gait: 'plain', odds: 'fair', heckle: 1 });
    openNewest = true;
    save();
  };
  $('vPrivacy').onchange = function () { settings.venue.privacyLink = $('vPrivacy').value.trim(); save(); };
  $('vName').onchange = function () { if ($('vName').value.trim()) { settings.venue.name = $('vName').value; save(); } else { render(); } };
  $('vTagline').onchange = function () { settings.venue.tagline = $('vTagline').value; save(); };
  $('vEvent').onchange = function () { if ($('vEvent').value.trim()) { settings.venue.event = $('vEvent').value; save(); } else { render(); } };
  $('vAccent').onchange = function () { settings.venue.accent = $('vAccent').value; save(); };
  $('vSoft').onchange = function () { settings.venue.accentSoft = $('vSoft').value; save(); };
  $('entryCode').onchange = function () { settings.rules.entryCode = $('entryCode').value; save(); };
  $('newEntryCode').onclick = function () { settings.rules.entryCode = ''; save(); };

  // A logo is shrunk in the browser before it is sent, so a photo straight off a phone still fits.
  $('vLogoPick').onclick = function () { $('vLogoFile').click(); };
  $('vLogoFile').onchange = function () {
    var file = $('vLogoFile').files[0];
    $('vLogoFile').value = '';
    if (!file) { return; }
    var note = $('vLogoNote'), image = new Image(), source = URL.createObjectURL(file);
    note.textContent = 'Sending…';
    image.onerror = function () { URL.revokeObjectURL(source); note.textContent = 'That file isn\'t an image this browser can read.'; };
    image.onload = function () {
      var sides = [512, 384, 256, 160], at = 0;
      (function attempt() {
        var fit = Math.min(sides[at] / image.width, sides[at] / image.height, 1);
        var canvas = el('canvas', { width: Math.max(1, Math.round(image.width * fit)), height: Math.max(1, Math.round(image.height * fit)) });
        canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height);
        canvas.toBlob(function (blob) {
          if (!blob) { note.textContent = 'Couldn\'t prepare that image.'; return; }
          if (blob.size > catalog.venueLimits.logoBytes && at < sides.length - 1) { at += 1; attempt(); return; }
          URL.revokeObjectURL(source);
          fetch('/api/logo', { method: 'PUT', headers: { 'X-Access-Code': code, 'Content-Type': 'image/png' }, body: blob })
            .then(keep).then(function (response) { return response.json().then(function (data) { return { ok: response.ok, data: data }; }); })
            .then(function (result) {
              if (result.ok) { take(result.data); note.textContent = 'Logo updated.'; } else { note.textContent = result.data.error || 'The TV said no.'; }
            }).catch(function () { note.textContent = "Can't reach the TV."; });
        }, 'image/png');
      })();
    };
    image.src = source;
  };

  $('download').onclick = function () {
    var link = el('a', { href: URL.createObjectURL(new Blob([JSON.stringify(settings, null, 2)], { type: 'application/json' })),
                         download: (settings.venue.name || 'venue').replace(/[^A-Za-z0-9]+/g, '-') + '.goatraces.json' });
    document.body.append(link); link.click(); link.remove();
  };
  $('upload').onclick = function () { $('profileFile').click(); };
  $('profileFile').onchange = function () {
    var file = $('profileFile').files[0];
    $('profileFile').value = '';
    if (!file) { return; }
    file.text().then(function (text) {
      var profile = JSON.parse(text);
      if (!profile || typeof profile !== 'object' || Array.isArray(profile) || !profile.venue) { throw new Error('not a profile'); }
      settings = profile; save();
    }).catch(function () { status("That file isn't a Goat Races profile", true); });
  };
  $('startVenue').onclick = function () {
    var name = $('newVenue').value.trim(), button = $('startVenue');
    if (!name) { return; }
    if (!button.dataset.armed) { button.dataset.armed = '1'; button.textContent = 'Tap again'; return; }
    delete button.dataset.armed; button.textContent = 'Start';
    staff('POST', '/api/venue/new', { name: name }).then(function (result) {
      if (result.ok) { $('newVenue').value = ''; take(result.data); status('Set up as ' + result.data.settings.venue.name); }
      else { status(result.data.error || 'The TV said no.', true); }
    }).catch(function () { status("Can't reach the TV", true); });
  };

  $('heckling').onchange = function () { settings.heckling = $('heckling').checked; save(); };
  $('showDice').onchange = function () { settings.showDice = $('showDice').checked; save(); };
  $('comebackFinish').onchange = function () { settings.comebackFinish = $('comebackFinish').checked; save(); };
  $('callSounds').onchange = function () { (settings.call || (settings.call = {})).sounds = $('callSounds').checked; save(); };
  // A typed prize becomes the prize and goes on the saved list.
  function usePrize() {
    var text = $('prize').value.trim();
    if (!text) { return; }
    $('prize').value = '';
    if (text.toLowerCase() === catalog.defaultPrize.toLowerCase()) { settings.prize = ''; save(); return; }
    if (!settings.prizes.some(function (prize) { return prize.toLowerCase() === text.toLowerCase(); })) {
      settings.prizes = settings.prizes.concat([text]).slice(-catalog.maxPrizes);
    }
    settings.prize = text; save();
  }
  $('prizeAdd').onclick = usePrize;
  $('prize').onkeydown = function (event) { if (event.key === 'Enter') { usePrize(); } };
  $('onePick').onchange = function () { settings.onePickPerAddress = $('onePick').checked; save(); };
  $('wifi').onchange = function () { settings.wifiName = $('wifi').value; save(); };

  // Coupons guests have won and not used yet.
  function staff(method, path, body) {
    return fetch(path, { method: method, headers: { 'X-Access-Code': code, 'Content-Type': 'application/json' }, body: body ? JSON.stringify(body) : undefined })
      .then(keep).then(function (response) { return response.json().then(function (data) { return { ok: response.ok, data: data }; }); });
  }
  // The race on the TV: what it is doing, who is in it, and the buttons that drive it.
  var raceShown = '', race = null, pressed = 0, pressedIn = '';
  function tellRace(action, goat) {
    var body = { action: action };
    if (action === 'fix') { body.goat = goat; }
    $('raceSaid').textContent = '';
    return staff('POST', '/api/race', body).then(function (result) {
      if (!result.ok) { $('raceSaid').textContent = result.data.error || 'The TV said no.'; pressed = 0; }
      else if (result.data.phase !== 'racing') { $('raceSaid').textContent = ''; }
      raceShown = ''; loadRace();
    }).catch(function () { $('raceSaid').textContent = "Can't reach the TV."; pressed = 0; });
  }
  function showRace(data) {
    race = data;
    var picks = data.picks === 1 ? '1 pick in' : data.picks + ' picks in';
    var go = $('raceGo');
    go.onclick = null;
    var press = function () { pressed = Date.now(); pressedIn = data.phase; tellRace('start'); };
    // Pressed a while ago and the TV is where it was: it is not listening.
    if (pressed && pressedIn === data.phase && !data.asked && Date.now() - pressed > 7000) {
      $('raceSaid').textContent = "The TV didn't do it. If the Back Office is open on the TV, close it and press again.";
      pressed = 0;
    } else if (pressed && pressedIn !== data.phase) { pressed = 0; }
    if (data.phase === 'idle') {
      $('raceNow').textContent = 'The TV is showing the logo. Call the race to the post to put the code up and open the picking.';
      go.textContent = data.asked === 'start' ? 'Calling…' : 'Call to the post';
      go.disabled = data.asked === 'start';
      go.onclick = press;
    } else if (data.phase === 'open') {
      var left = data.startsIn == null ? '' : ' The race starts in ' + Math.floor(data.startsIn / 60) + ':' + ('0' + (data.startsIn % 60)).slice(-2) + '.';
      $('raceNow').textContent = 'Guests are picking, ' + picks + '.' + (left || ' It starts when you say.');
      go.textContent = data.asked === 'start' ? 'Starting…' : (data.startsIn == null ? 'Start the race' : 'Start the race now');
      go.disabled = data.asked === 'start';
      go.onclick = press;
    } else if (data.phase === 'racing') {
      $('raceNow').textContent = 'They are running, ' + picks + '.';
      $('raceSaid').textContent = '';
      go.textContent = 'Race in progress'; go.disabled = true;
    } else {
      $('raceNow').textContent = 'Winner: ' + (data.winner || 'on the TV') + '.';
      go.textContent = data.asked ? 'Calling…' : 'Call the next race to the post';
      go.disabled = !!data.asked;
      go.onclick = press;
    }
    // How the picks stand, for staff only, once there are some and the numbers are showing.
    var counted = data.phase === 'open' && data.picks > 0 && data.goats.every(function (goat) { return goat.number != null && goat.picks != null; });
    $('raceCounts').textContent = !counted ? '' : 'Picks so far: ' + data.goats.map(function (goat) { return '#' + goat.number + ' ' + goat.picks; }).join(' · ');
    var fix = $('raceFix'); fix.replaceChildren();
    var note = '';
    if (data.phase === 'open' || data.phase === 'idle') {
      var nobody = data.byPicks ? 'Nobody: ' + data.byPicks.toLowerCase()
        : !data.standingRig ? 'Nobody: leave it to the dice' : role === 'admin' ? 'Nobody: the odds under "Rig the goats" apply' : 'Nobody: the house odds apply';
      var options = [{ id: '', name: nobody }].concat(data.goats.map(function (goat) {
        return { id: goat.name, name: goat.name + (goat.who && goat.who !== goat.name ? ' (' + goat.who + ')' : '') };
      }));
      fix.append(choose('Fix this race for', options, data.fixed || '', function (value) { tellRace('fix', value || null); }));
      note = data.fixed
        ? data.fixed + ' wins this race, and only this race. Numbers are covered on the TV and on phones until the off, so nobody can pick the fixed goat on purpose.'
        : 'For this race only.' + (role === 'admin' ? ' Odds that stand from race to race are under "Rig the goats" below.' : '');
    }
    $('raceFixNote').textContent = note;
  }
  function loadRace() {
    if ($('app').hidden) { return; }
    staff('GET', '/api/race').then(function (result) {
      if (!result.ok) { return; }
      var text = JSON.stringify(result.data) + (pressed ? Date.now() : '');
      if (text === raceShown) { return; }
      // Leave the list alone while a thumb is on it.
      if (document.activeElement && $('raceFix').contains(document.activeElement) && race && race.phase === result.data.phase) { return; }
      raceShown = text;
      showRace(result.data);
    }).catch(function () {});
  }
  setInterval(loadRace, 2000);
  $('raceDice').onchange = function () { changeNight({ showDice: $('raceDice').checked }); };
  $('raceJokes').onchange = function () { changeNight({ heckling: $('raceJokes').checked }); };
  $('raceTight').onchange = function () { changeNight({ tightRace: $('raceTight').checked }); };
  $('raceCodeNew').onclick = function () { changeNight({ newEntryCode: true }); };

  // The bartender's two tabs: the winners to pay out, and the next race.
  var tabKept = true;
  function selectTab(name, quietly) {
    document.body.classList.toggle('tab-winners', name === 'winners');
    document.body.classList.toggle('tab-settings', name !== 'winners');
    $('tabWinners').className = name === 'winners' ? 'on' : '';
    $('tabSettings').className = name === 'winners' ? '' : 'on';
    if (!quietly) { tabKept = true; try { localStorage.setItem('goatTab', name); } catch (e) {} }
  }
  $('tabWinners').onclick = function () { selectTab('winners'); };
  $('tabSettings').onclick = function () { selectTab('settings'); };

  // What a scan or a redemption came to, said large where the bartender is looking.
  function say(kind, title, detail, buttons) {
    var box = $('scanSaid');
    box.hidden = false;
    box.className = 'said ' + kind;
    box.replaceChildren(el('b', { textContent: title }));
    if (detail) { box.append(el('div', { className: 'label', textContent: detail })); }
    if (buttons) { box.append(el('div', { className: 'pair' }, buttons)); }
  }
  function redeemCoupon(coupon) {
    return staff('POST', '/api/coupons/redeem', { code: coupon }).then(function (result) {
      if (result.ok) {
        var done = result.data.redeemed;
        say('good', 'Redeemed ✓ ' + done.prize, done.code + ' · ' + wonWith(done));
      } else { say('bad', result.data.error || 'The TV said no.', 'Coupon ' + coupon); }
      couponsShown = ''; loadCoupons();
    }).catch(function () { say('bad', "Can't reach the TV", 'Check the Wi-Fi and try again.'); });
  }
  // The coupon a QR code is for: its text is this page's /R/ address ending in the code, or the code alone.
  function couponIn(text) {
    var found = /(?:^|\/R\/)([A-Z0-9]{6})$/i.exec((text || '').trim());
    return found ? found[1].toUpperCase() : '';
  }
  // A photo as greys, no more than `most` pixels on its long side: plenty for a code, and quick to search.
  function greys(file, most) {
    return new Promise(function (resolve, reject) {
      var image = new Image(), address = URL.createObjectURL(file);
      image.onerror = function () { URL.revokeObjectURL(address); reject(new Error('photo')); };
      image.onload = function () {
        var scale = Math.min(1, most / Math.max(image.naturalWidth, image.naturalHeight));
        var w = Math.max(1, Math.round(image.naturalWidth * scale)), h = Math.max(1, Math.round(image.naturalHeight * scale));
        // Shrunk by halves first: one big step skips pixels and leaves ripples across a photo of a screen.
        var source = image, sw = image.naturalWidth, sh = image.naturalHeight;
        while (sw / 2 >= w * 1.2) {
          var half = document.createElement('canvas');
          half.width = sw = Math.round(sw / 2); half.height = sh = Math.round(sh / 2);
          half.getContext('2d').drawImage(source, 0, 0, sw, sh);
          source = half;
        }
        var canvas = document.createElement('canvas');
        canvas.width = w; canvas.height = h;
        var context = canvas.getContext('2d');
        context.drawImage(source, 0, 0, w, h);
        URL.revokeObjectURL(address);
        var rgba = context.getImageData(0, 0, w, h).data, grey = new Uint8ClampedArray(w * h);
        for (var i = 0; i < w * h; i++) { grey[i] = 0.299 * rgba[i * 4] + 0.587 * rgba[i * 4 + 1] + 0.114 * rgba[i * 4 + 2]; }
        resolve({ grey: grey, w: w, h: h });
      };
      image.src = address;
    });
  }
  // A page on plain HTTP is given no live camera, so the phone takes a photo and the code is read out of it.
  $('scanGo').onclick = function () { $('scanFile').value = ''; $('scanFile').click(); };
  $('scanFile').onchange = function () {
    var file = $('scanFile').files[0];
    if (!file) { return; }
    say('', 'Reading the photo…');
    // At two sizes: a code that is small in the photo reads better large, a soft one better small.
    greys(file, 1000).then(function (photo) {
      var text = GoatQR.read(photo.grey, photo.w, photo.h);
      return text !== null ? text : greys(file, 1600).then(function (larger) { return GoatQR.read(larger.grey, larger.w, larger.h); });
    }).then(function (text) {
      var coupon = couponIn(text);
      if (text === null) {
        say('bad', "Couldn't find a code in that photo", "Fill most of the picture with the code on the winner's phone, hold still, and try again. Or match their code in the list below.");
      } else if (!coupon) { say('bad', "That isn't a coupon", 'The code in the photo is for something else.'); }
      else { return redeemCoupon(coupon); }
    }).catch(function () { say('bad', "Couldn't open that photo", 'Try again.'); });
  };
  // Arrived by scanning a coupon with the phone's own camera: show it, and redeem on a tap.
  function offer(coupons) {
    if (!waiting) { return; }
    var wanted = waiting, match = coupons.filter(function (coupon) { return coupon.code === wanted; })[0];
    waiting = '';
    selectTab('winners', true);
    if (!match) {
      say('bad', 'Coupon ' + wanted + ' is not waiting to be redeemed', 'It was redeemed already, it has run out, or it is not one of ours.');
    } else {
      var yes = el('button', { textContent: 'Redeem' }), no = el('button', { className: 'quiet', textContent: 'Not now' });
      yes.onclick = function () { redeemCoupon(wanted); };
      no.onclick = function () { $('scanSaid').hidden = true; };
      no.style.marginTop = '0';
      say('', match.prize, 'Coupon ' + match.code + ' · ' + wonWith(match), [yes, no]);
    }
    $('winners').scrollIntoView();
  }

  var couponsShown = '';
  function loadCoupons() {
    if ($('app').hidden) { return; }
    staff('GET', '/api/coupons').then(function (result) {
      if (!result.ok) { return; }
      var count = result.data.coupons.length;
      $('tabWinners').textContent = 'Winners' + (count ? ' (' + count + ')' : '');
      // First time on this phone: start on whichever tab has something to do.
      if (!tabKept) { tabKept = true; selectTab(count ? 'winners' : 'settings', true); }
      offer(result.data.coupons);
      var text = JSON.stringify(result.data);
      if (text === couponsShown) { return; }
      couponsShown = text;
      var box = $('coupons'); box.replaceChildren();
      if (!result.data.coupons.length) { box.append(el('p', { className: 'note', textContent: 'Nothing to redeem.' })); }
      result.data.coupons.forEach(function (coupon) {
        var when = new Date(coupon.issuedAt * 1000).toLocaleString([], { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
        var button = el('button', { textContent: 'Redeem' });
        button.onclick = function () {
          if (!button.dataset.armed) { button.dataset.armed = '1'; button.textContent = 'Tap again'; return; }
          staff('POST', '/api/coupons/redeem', { code: coupon.code }).then(function () { couponsShown = ''; loadCoupons(); });
        };
        box.append(el('div', { className: 'row' }, [
          el('div', {}, [el('b', { className: 'code', textContent: coupon.code }),
                         el('div', { className: 'label', textContent: coupon.prize + ' · ' + wonWith(coupon) + ' · ' + when })]),
          button
        ]));
      });
    }).catch(function () {});
  }
  setInterval(loadCoupons, 4000);

  // Guest sign-ups: how many, the latest few, the spreadsheet, and taking people off.
  var contactsShown = '';
  function showContacts(result) {
    if (!result.ok) { return; }
    var text = JSON.stringify(result.data);
    if (text === contactsShown) { return; }
    contactsShown = text;
    var list = result.data;
    $('contactCount').textContent = list.count === 1 ? '1 guest' : list.count + ' guests';
    $('contactShown').textContent = list.count ? list.emails + ' email · ' + list.phones + ' mobile' : '';
    $('contactsCsv').disabled = !list.count; $('contactsClear').hidden = !list.count;
    var rows = $('contactRows'); rows.replaceChildren();
    if (!list.latest.length) { rows.append(el('p', { className: 'note', textContent: 'Nobody has signed up yet.' })); }
    list.latest.forEach(function (contact) {
      var when = new Date(contact.signedUpAt * 1000).toLocaleString([], { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
      var button = el('button', { className: 'quiet small', textContent: 'Remove' });
      button.onclick = function () {
        if (!button.dataset.armed) { button.dataset.armed = '1'; button.textContent = 'Tap again'; return; }
        staff('POST', '/api/contacts/remove', { id: contact.id }).then(showContacts);
      };
      rows.append(el('div', { className: 'row' }, [
        el('div', {}, [el('b', { textContent: contact.name || 'No name given' }),
                       el('div', { className: 'label', textContent: [contact.email, contact.phone, when].filter(Boolean).join(' · ') })]),
        button
      ]));
    });
    if (list.count > list.latest.length) { rows.append(el('p', { className: 'note', textContent: 'The spreadsheet has all ' + list.count + '.' })); }
  }
  function loadContacts() {
    if ($('app').hidden || role !== 'admin') { return; }
    staff('GET', '/api/contacts').then(showContacts).catch(function () {});
  }
  setInterval(loadContacts, 8000);
  $('contactsCsv').onclick = function () {
    fetch('/api/contacts.csv', { headers: { 'X-Access-Code': code } }).then(function (response) {
      if (!response.ok) { throw new Error('no'); }
      return response.blob();
    }).then(function (blob) {
      var link = el('a', { href: URL.createObjectURL(blob),
                           download: (settings.venue.name || 'venue').replace(/[^A-Za-z0-9]+/g, '-') + '-sign-ups-' + new Date().toISOString().slice(0, 10) + '.csv' });
      document.body.append(link); link.click(); link.remove();
    }).catch(function () { status("Couldn't download the list", true); });
  };
  $('contactsClear').onclick = function () {
    var button = $('contactsClear');
    if (!button.dataset.armed) { button.dataset.armed = '1'; button.textContent = 'Tap again to delete them all for good'; return; }
    delete button.dataset.armed; button.textContent = 'Delete every sign-up';
    staff('POST', '/api/contacts/clear').then(showContacts);
  };
  $('reset').onclick = function () {
    if ($('reset').dataset.armed) { delete $('reset').dataset.armed; $('reset').textContent = 'Reset to the original cast and settings'; settings = {}; save(); }
    else { $('reset').dataset.armed = '1'; $('reset').textContent = 'Tap again to reset everything'; }
  };
  // Starts the page afresh, so nothing the last code was shown is left behind for the next one.
  $('signout').onclick = function () { code = ''; try { localStorage.removeItem('goatCode'); } catch (e) {} location.reload(); };
  $('enter').onclick = function () { code = $('code').value.trim(); load(); };
  $('code').onkeydown = function (event) { if (event.key === 'Enter') { $('enter').onclick(); } };

  load();
})();
</script>
</body>
</html>
"""#
}
