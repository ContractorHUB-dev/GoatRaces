// Checks the relay's own behaviour with a pretend Apple TV:  node relay/test/check.mjs
// Uses the stand-in runtime (test/runtime.mjs), so it needs nothing installed.
//
// To run the same checks against the real Workers runtime, start `npx wrangler dev` with a
// fresh state folder (the checks claim the address with their own key) and point this at it:
//   npx wrangler dev --port 8799 --persist-to "$(mktemp -d)"
//   RELAY_URL=http://127.0.0.1:8799 node relay/test/check.mjs
// Never point RELAY_URL at a deployed relay: the checks would claim that address with their
// own key and lock the venue's Apple TV out until CLAIM_GENERATION is raised.

import assert from "node:assert/strict";
import { start } from "./runtime.mjs";

const outside = process.env.RELAY_URL ? new URL(process.env.RELAY_URL) : null;
const relay = outside ? null : await start({ port: 0, env: { CLAIM_GENERATION: "1" } });
const base = outside ? outside.origin : `http://127.0.0.1:${relay.port}`;
const socketBase = base.replace(/^http/, "ws");
const keyA = "a".repeat(64);
const keyB = "b".repeat(64);
let passed = 0;

async function check(name, body) {
  await body();
  passed += 1;
  console.log(`ok  ${name}`);
}

/** A pretend Apple TV. `onRequest` gets each frame and returns the reply (or nothing, to stay silent). */
function tv(key, onRequest = () => undefined) {
  return new Promise((resolve, reject) => {
    const headers = key ? { Authorization: `Bearer ${key}` } : {};
    const socket = new WebSocket(`${socketBase}/_tv`, { headers });
    const seen = [];
    const state = { socket, seen, closed: null, pongs: 0 };
    socket.onopen = () => resolve(state);
    socket.onerror = () => reject(new Error("refused"));
    socket.onclose = (event) => (state.closed = event.code);
    socket.onmessage = (event) => {
      if (event.data === "pong") {
        state.pongs += 1;
        return;
      }
      const frame = JSON.parse(event.data);
      seen.push(frame);
      const reply = onRequest(frame);
      if (reply) socket.send(JSON.stringify({ id: frame.id, ...reply }));
    };
  });
}

/** The relay has hung up on this TV. The real runtime leaves the close half-finished for a
 * while, so there the check is that the socket is closing; the stand-in also shows the code. */
function hungUp(state, code) {
  assert.ok(state.socket.readyState >= 2, "the relay should have hung up");
  if (relay) assert.equal(state.closed, code);
}

const b64 = (text) => Buffer.from(text).toString("base64");
const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

await check("with no TV connected, a page says so and reloads itself, and the API says so in JSON", async () => {
  const page = await fetch(`${base}/`);
  assert.equal(page.status, 503);
  assert.match(page.headers.get("content-type"), /text\/html/);
  const html = await page.text();
  assert.match(html, /isn&#39;t connected right now/);
  assert.match(html, /http-equiv="refresh"/);
  const api = await fetch(`${base}/api/game`);
  assert.equal(api.status, 503);
  assert.deepEqual(Object.keys(await api.json()), ["error"]);
  assert.equal(api.headers.get("retry-after"), "5");
});

await check("a TV has to send a key, and only by WebSocket", async () => {
  await assert.rejects(tv(null));
  await assert.rejects(tv("short"));
  const plain = await fetch(`${base}/_tv`, { headers: { Authorization: `Bearer ${keyA}` } });
  assert.equal(plain.status, 426);
});

let first;
await check("the first TV to connect owns the address, and its keep-alive is answered", async () => {
  first = await tv(keyA, (frame) => {
    if (frame.path === "/silent") return undefined;
    if (frame.path === "/hangup") {
      first.socket.close();
      return undefined;
    }
    return {
      status: frame.path === "/api/missing" ? 404 : 200,
      contentType: "application/json; charset=utf-8",
      headers: [
        ["Content-Security-Policy", "default-src 'none'"],
        ["X-Staff-Pass", "P123"],
        ["Set-Cookie", "tracking=1"],
        ["Location", "https://elsewhere.example"],
      ],
      body: b64(JSON.stringify({ saw: frame })),
    };
  });
  first.socket.send("ping");
  await pause(100);
  assert.equal(first.pongs, 1);
  assert.equal(first.seen.length, 0, "a ping is not passed to the object as a message");
});

await check("a phone's request reaches the TV whole, and the TV's answer reaches the phone", async () => {
  const response = await fetch(`${base}/api/pick?ignored=1`, {
    method: "POST",
    headers: {
      "X-Player": "phone-1",
      "X-Access-Code": "000000",
      "Content-Type": "application/json",
      Cookie: "private=1",
      "X-Test-Client": "203.0.113.9",
    },
    body: '{"round":3,"number":2}',
  });
  assert.equal(response.status, 200);
  const { saw } = await response.json();
  assert.equal(saw.method, "POST");
  assert.equal(saw.path, "/api/pick", "the query string is dropped");
  // Only the stand-in lets a test choose the address the phone seems to come from.
  if (relay) assert.equal(saw.client, "203.0.113.9");
  else assert.match(saw.client, /^[0-9a-f.:]+$/);
  assert.equal(Buffer.from(saw.body, "base64").toString(), '{"round":3,"number":2}');
  assert.deepEqual(saw.headers, {
    host: new URL(base).host,
    "x-player": "phone-1",
    "x-access-code": "000000",
    "content-type": "application/json",
  });
  // Back up: only the headers the pages need, plus the relay's own.
  assert.equal(response.headers.get("content-security-policy"), "default-src 'none'");
  assert.equal(response.headers.get("x-staff-pass"), "P123");
  assert.equal(response.headers.get("set-cookie"), null);
  assert.equal(response.headers.get("location"), null);
  assert.equal(response.headers.get("cache-control"), "no-store");
  assert.equal(response.headers.get("x-content-type-options"), "nosniff");
  assert.match(response.headers.get("strict-transport-security"), /max-age/);
});

await check("the TV's own refusals pass through with their status", async () => {
  const response = await fetch(`${base}/api/missing`);
  assert.equal(response.status, 404);
});

await check("big bodies up to the TV's limit get through; more is refused here", async () => {
  const fits = await fetch(`${base}/api/logo`, { method: "PUT", body: Buffer.alloc(512 * 1024, 7) });
  assert.equal(fits.status, 200);
  const { saw } = await fits.json();
  assert.equal(Buffer.from(saw.body, "base64").length, 512 * 1024);
  const before = first.seen.length;
  const tooBig = await fetch(`${base}/api/logo`, { method: "PUT", body: Buffer.alloc(512 * 1024 + 1, 7) });
  assert.equal(tooBig.status, 413);
  assert.equal(first.seen.length, before, "the TV never saw it");
});

await check("the relay's own paths and odd methods never reach the TV", async () => {
  const before = first.seen.length;
  assert.equal((await fetch(`${base}/_anything`)).status, 404);
  assert.equal((await fetch(`${base}/api/settings`, { method: "DELETE" })).status, 405);
  // Certificate questions are Cloudflare's to answer on a venue's own domain; here, nobody's.
  assert.equal((await fetch(`${base}/.well-known/acme-challenge/token`)).status, 404);
  assert.equal((await fetch(`${base}/.well-known/pki-validation/file.txt`)).status, 404);
  assert.equal(first.seen.length, before);
});

await check("another TV's key is turned away, and the first TV stays connected", async () => {
  await assert.rejects(tv(keyB));
  assert.equal((await fetch(`${base}/api/game`)).status, 200);
});

await check("a TV that hangs up mid-request is reported at once, not after the timeout", async () => {
  const began = Date.now();
  const response = await fetch(`${base}/hangup`);
  assert.equal(response.status, 503);
  assert.ok(Date.now() - began < 3000);
  await pause(100);
  assert.equal((await fetch(`${base}/api/game`)).status, 503);
});

let second;
await check("the same TV reconnecting replaces its old connection", async () => {
  const stale = await tv(keyA, () => ({ status: 200, contentType: "text/plain", headers: [], body: b64("stale") }));
  second = await tv(keyA, (frame) =>
    frame.path === "/silent" ? undefined : { status: 200, contentType: "text/plain", headers: [], body: b64("fresh") },
  );
  await pause(150);
  hungUp(stale, 4000);
  assert.equal(await (await fetch(`${base}/`)).text(), "fresh");
});

await check("a TV that never answers costs the phone a short wait, then a clear refusal", async () => {
  const began = Date.now();
  const response = await fetch(`${base}/silent`);
  assert.equal(response.status, 504);
  const took = Date.now() - began;
  assert.ok(took > 7000 && took < 10000, `took ${took} ms`);
});

let third;
await check("after that the relay hangs up on the silent TV, so the next phone is told at once", async () => {
  await pause(150);
  hungUp(second, 4001);
  const began = Date.now();
  assert.equal((await fetch(`${base}/api/game`)).status, 503);
  assert.ok(Date.now() - began < 1000);
  // The TV, if it is still there, simply connects again.
  third = await tv(keyA, () => ({ status: 200, contentType: "text/plain", headers: [], body: b64("back") }));
  assert.equal(await (await fetch(`${base}/`)).text(), "back");
});

if (relay) await check("raising CLAIM_GENERATION releases the address to a replacement TV", async () => {
  relay.env.CLAIM_GENERATION = "2";
  const replacement = await tv(keyB, () => ({ status: 200, contentType: "text/plain", headers: [], body: b64("new tv") }));
  await pause(150);
  hungUp(third, 4000);
  assert.equal(await (await fetch(`${base}/`)).text(), "new tv");
  await assert.rejects(tv(keyA), "the old TV's key no longer opens it");
  replacement.socket.close();
});

if (relay) await relay.close();
else third.socket.close();
console.log(`\n${passed} checks passed${outside ? ` against ${base}` : ""}`);
process.exit(0);
